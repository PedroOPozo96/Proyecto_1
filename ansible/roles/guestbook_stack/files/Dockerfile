FROM php:8.3-apache

RUN docker-php-ext-install pdo_mysql \
    && a2enmod rewrite

COPY src/ /var/www/html/
COPY apache-guestbook.conf /etc/apache2/conf-available/guestbook.conf

RUN a2enconf guestbook
