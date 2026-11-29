<?php
/**
 * FMKALA Market theme bootstrap.
 * Brand label is temporary and can be changed without touching store data.
 */
if (!defined('ABSPATH')) { exit; }

function fmkala_market_setup() {
    load_theme_textdomain('fmkala-market', get_template_directory() . '/languages');
    add_theme_support('title-tag');
    add_theme_support('post-thumbnails');
    add_theme_support('custom-logo', array('height' => 80, 'width' => 240, 'flex-height' => true, 'flex-width' => true));
    add_theme_support('html5', array('search-form', 'comment-form', 'comment-list', 'gallery', 'caption', 'style', 'script'));
    add_theme_support('woocommerce');
    add_theme_support('wc-product-gallery-zoom');
    add_theme_support('wc-product-gallery-lightbox');
    add_theme_support('wc-product-gallery-slider');
    register_nav_menus(array('primary' => __('منوی اصلی', 'fmkala-market')));
}
add_action('after_setup_theme', 'fmkala_market_setup');

function fmkala_market_assets() {
    wp_enqueue_style('fmkala-market-style', get_stylesheet_uri(), array(), '0.1.0');
}
add_action('wp_enqueue_scripts', 'fmkala_market_assets');

function fmkala_market_currency_label($symbol, $currency) {
    return $currency === 'IRR' ? 'تومان' : $symbol;
}
add_filter('woocommerce_currency_symbol', 'fmkala_market_currency_label', 10, 2);

/* Display only: actual gateway currency conversion must be verified per provider. */
function fmkala_market_body_classes($classes) {
    $classes[] = 'rtl-storefront';
    return $classes;
}
add_filter('body_class', 'fmkala_market_body_classes');
