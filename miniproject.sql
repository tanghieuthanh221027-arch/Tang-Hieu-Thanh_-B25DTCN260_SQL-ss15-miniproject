CREATE DATABASE mini_social_network;
USE mini_social_network;

CREATE TABLE users (
    user_id INT PRIMARY KEY AUTO_INCREMENT,
    username VARCHAR(50) UNIQUE NOT NULL,
    password VARCHAR(255) NOT NULL,
    email VARCHAR(100) UNIQUE NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE posts (
    post_id INT PRIMARY KEY AUTO_INCREMENT,
    user_id INT NOT NULL,
    content TEXT NOT NULL,
    like_count INT DEFAULT 0,
    comment_count INT DEFAULT 0,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(user_id) 
    ON DELETE CASCADE
);

CREATE TABLE comments (
    comment_id INT PRIMARY KEY AUTO_INCREMENT,
    post_id INT NOT NULL,
    user_id INT NOT NULL,
    content TEXT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (post_id) REFERENCES posts(post_id) 
    ON DELETE CASCADE,
    FOREIGN KEY (user_id) REFERENCES users(user_id) 
    ON DELETE CASCADE
);

CREATE TABLE likes (
    like_id INT PRIMARY KEY AUTO_INCREMENT,
    user_id INT NOT NULL,
    post_id INT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY unique_like (user_id, post_id),
    FOREIGN KEY (user_id) REFERENCES users(user_id) 
    ON DELETE CASCADE,
    FOREIGN KEY (post_id) REFERENCES posts(post_id) 
    ON DELETE CASCADE
);

CREATE TABLE friends (
    friendship_id INT PRIMARY KEY AUTO_INCREMENT,
    user_id INT NOT NULL,
    friend_id INT NOT NULL,
    status VARCHAR(20) CHECK (status IN ('pending', 'accepted')),
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(user_id) 
    ON DELETE CASCADE,
    FOREIGN KEY (friend_id) REFERENCES users(user_id) 
    ON DELETE CASCADE,
    CHECK (user_id != friend_id)
);

-- Functional Unique Index để tránh duplicate bạn bè hai chiều
CREATE UNIQUE INDEX idx_friends_unique ON friends (LEAST((user_id, friend_id), GREATEST(user_id, friend_id));

DELIMITER //
CREATE TRIGGER trg_after_like_insert
AFTER INSERT ON likes
FOR EACH ROW
BEGIN
    UPDATE posts 
    SET like_count = like_count + 1 
    WHERE post_id = NEW.post_id;
END//
DELIMITER ;

DELIMITER //
CREATE TRIGGER trg_after_like_delete
AFTER DELETE ON likes
FOR EACH ROW
BEGIN
    UPDATE posts 
    SET like_count = like_count - 1 
    WHERE post_id = OLD.post_id;
END//
DELIMITER ;

DELIMITER //
CREATE TRIGGER trg_after_comment_insert
AFTER INSERT ON comments
FOR EACH ROW
BEGIN
    UPDATE posts 
    SET comment_count = comment_count + 1 
    WHERE post_id = NEW.post_id;
END//
DELIMITER ;

DELIMITER //
CREATE TRIGGER trg_after_comment_delete
AFTER DELETE ON comments
FOR EACH ROW
BEGIN
    UPDATE posts 
    SET comment_count = comment_count - 1 
    WHERE post_id = OLD.post_id;
END//
DELIMITER ;

-- F01: Đăng ký thành viên
DELIMITER //
CREATE PROCEDURE sp_register(
    IN p_username VARCHAR(50),
    IN p_password VARCHAR(255),
    IN p_email VARCHAR(100)
)
BEGIN
    INSERT INTO users (username, password, email)
    VALUES (p_username, p_password, p_email);
END//
DELIMITER ;

-- F02: Đăng bài viết
DELIMITER //
CREATE PROCEDURE sp_create_post(
    IN p_user_id INT,
    IN p_content TEXT
)
BEGIN
    INSERT INTO posts (user_id, content)
    VALUES (p_user_id, p_content);
END//
DELIMITER ;

-- F03: Thích bài viết (Stored Procedure gọi Trigger tự động xử lý)
DELIMITER //
CREATE PROCEDURE sp_like_post(
    IN p_user_id INT,
    IN p_post_id INT
)
BEGIN
    INSERT IGNORE INTO likes (user_id, post_id)
    VALUES (p_user_id, p_post_id);
END//
DELIMITER ;

-- Hủy thích
DELIMITER //
CREATE PROCEDURE sp_unlike_post(
    IN p_user_id INT,
    IN p_post_id INT
)
BEGIN
    DELETE FROM likes 
    WHERE user_id = p_user_id AND post_id = p_post_id;
END//
DELIMITER ;

-- F04: Gửi lời mời kết bạn
DELIMITER //
CREATE PROCEDURE sp_send_friend_request(
    IN p_user_id INT,
    IN p_friend_id INT
)
BEGIN
    IF p_user_id != p_friend_id THEN
        INSERT INTO friends (user_id, friend_id, status)
        VALUES (p_user_id, p_friend_id, 'pending')
        ON DUPLICATE KEY UPDATE status = status;
    END IF;
END//
DELIMITER ;

-- F05: Chấp nhận / Hủy lời mời kết bạn
DELIMITER //
CREATE PROCEDURE sp_accept_friend(
    IN p_user_id INT,
    IN p_friend_id INT
)
BEGIN
    UPDATE friends 
    SET status = 'accepted'
    WHERE (user_id = p_friend_id AND friend_id = p_user_id) 
       OR (user_id = p_user_id AND friend_id = p_friend_id);
END//
DELIMITER ;

DELIMITER //
CREATE PROCEDURE sp_remove_friend(
    IN p_user_id INT,
    IN p_friend_id INT
)
BEGIN
    DELETE FROM friends 
    WHERE (user_id = p_user_id AND friend_id = p_friend_id)
       OR (user_id = p_friend_id AND friend_id = p_user_id);
END//
DELIMITER ;

-- F06: View xem thông tin người dùng
CREATE VIEW vw_user_profile AS
SELECT user_id,username,email,created_at,
    (SELECT COUNT(*) FROM posts 
    WHERE user_id = u.user_id) AS total_posts,
    (SELECT COUNT(*) FROM friends 
    WHERE (user_id = u.user_id OR friend_id = u.user_id)
    AND status = 'accepted') AS total_friends
FROM users u;

-- F08: Báo cáo hoạt động của user
DELIMITER //
CREATE PROCEDURE sp_user_activity_report(IN p_user_id INT)
BEGIN
    SELECT 
        u.username,
        COUNT(DISTINCT p.post_id) AS total_posts,
        SUM(p.like_count) AS total_likes_received,
        SUM(p.comment_count) AS total_comments_received,
        (SELECT COUNT(*) FROM likes WHERE user_id = p_user_id) AS likes_given,
        (SELECT COUNT(*) FROM comments WHERE user_id = p_user_id) AS comments_given
    FROM users u
    LEFT JOIN posts p ON p.user_id = u.user_id
    WHERE u.user_id = p_user_id
    GROUP BY u.user_id, u.username;
END//
DELIMITER ;

-- F09: Gợi ý kết bạn (Bạn của bạn)
DELIMITER //
CREATE PROCEDURE sp_suggest_friends(IN p_user_id INT)
BEGIN
    WITH mutual AS (
        SELECT DISTINCT f2.friend_id AS suggested_id
        FROM friends f1
        JOIN friends f2 ON f1.friend_id = f2.user_id
        WHERE f1.user_id = p_user_id 
          AND f1.status = 'accepted'
          AND f2.status = 'accepted'
          AND f2.friend_id != p_user_id
          AND NOT EXISTS (
              SELECT 1 FROM friends 
              WHERE user_id = p_user_id AND friend_id = f2.friend_id
          )
    )
    SELECT u.user_id,u.username,u.email
    FROM mutual m
    JOIN users u ON u.user_id = m.suggested_id
    LIMIT 10;
END//
DELIMITER ;

-- F10: Xóa bài viết
DELIMITER //
CREATE PROCEDURE sp_delete_post(
    IN p_user_id INT,
    IN p_post_id INT
)
BEGIN
    DECLARE post_owner INT;
    START TRANSACTION;
    SELECT user_id INTO post_owner FROM posts WHERE post_id = p_post_id;
    IF post_owner = p_user_id THEN
        DELETE FROM posts WHERE post_id = p_post_id;
        COMMIT;
    ELSE
        ROLLBACK;
        SIGNAL SQLSTATE '45000' 
        SET MESSAGE_TEXT = 'Không có quyền xóa bài viết này';
    END IF;
END//
DELIMITER ;

-- F11: Xóa tài khoản
DELIMITER //
CREATE PROCEDURE sp_delete_account(IN p_user_id INT)
BEGIN
    START TRANSACTION;
    -- Xóa likes
    DELETE FROM likes WHERE user_id = p_user_id;
    -- Xóa comments
    DELETE FROM comments WHERE user_id = p_user_id;
    -- Xóa posts (sẽ cascade likes và comments còn lại)
    DELETE FROM posts WHERE user_id = p_user_id;
    -- Xóa friends
    DELETE FROM friends 
    WHERE user_id = p_user_id OR friend_id = p_user_id;
    -- Cuối cùng xóa user
    DELETE FROM users WHERE user_id = p_user_id;
    COMMIT;
END//
DELIMITER ;

-- Index cho tìm kiếm bài viết
CREATE FULLTEXT INDEX idx_post_content ON posts(content);

-- Index cho performance
CREATE INDEX idx_posts_user ON posts(user_id);
CREATE INDEX idx_comments_post ON comments(post_id);
CREATE INDEX idx_friends_status ON friends(status);

CALL sp_register('nguyenvana', '123456', 'vana@gmail.com');
CALL sp_register('tranthib', '123456', 'thib@gmail.com');
CALL sp_register('levanc', '123456', 'vanc@gmail.com');
CALL sp_register('phamthid', '123456', 'thid@gmail.com');

SELECT * FROM users;

CALL sp_create_post(1, 'Hôm nay trời đẹp quá!');
CALL sp_create_post(1, 'Mình vừa học xong Trigger trong MySQL');
CALL sp_create_post(2, 'Ai thích ăn bánh mì không?');
CALL sp_create_post(3, 'Chào mọi người, mình mới tham gia nhóm!');

SELECT * FROM posts;

CALL sp_like_post(2, 1);
CALL sp_like_post(3, 1);
CALL sp_like_post(4, 2);     

SELECT post_id, content, like_count FROM posts;

CALL sp_unlike_post(2, 1);
SELECT post_id, like_count FROM posts;

INSERT INTO comments (post_id, user_id, content) 
VALUES (1, 2, 'Đúng rồi, trời đẹp thật!');

INSERT INTO comments (post_id, user_id, content) 
VALUES (1, 3, 'Mình cũng thích!');

SELECT post_id, content, like_count, comment_count FROM posts;

CALL sp_send_friend_request(1, 2);
CALL sp_send_friend_request(1, 3);   
CALL sp_send_friend_request(2, 4);

CALL sp_accept_friend(2, 1);
CALL sp_accept_friend(3, 1);

SELECT * FROM friends;

SELECT * FROM vw_user_profile;

CALL sp_user_activity_report(1);
CALL sp_user_activity_report(2);

CALL sp_suggest_friends(1);

CALL sp_delete_post(1, 1);
SELECT * FROM posts;

SELECT COUNT(*) FROM posts WHERE user_id = 2;
SELECT COUNT(*) FROM comments WHERE user_id = 2;

CALL sp_delete_account(2);

SELECT * FROM users WHERE user_id = 2;
SELECT * FROM posts WHERE user_id = 2;
SELECT * FROM friends WHERE user_id = 2 OR friend_id = 2;