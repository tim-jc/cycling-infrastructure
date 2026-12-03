-- The shared bootstrap expects a consumer account; DB.2 does not retain it.
DROP USER IF EXISTS 'db2_unused'@'%';
