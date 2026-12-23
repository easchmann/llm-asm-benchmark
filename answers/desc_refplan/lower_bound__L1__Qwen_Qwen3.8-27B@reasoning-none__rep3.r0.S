/*
 * lower_bound: for each query key, find the smallest index i in [0, n]
 * such that i == n or sorted[i] >= key.
 *
 * System V calling convention:
 *   rdi = n
 *   rsi = sorted
 *   rdx = q
 *   rcx = keys
 *   r8  = idx
 */

    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    /* 
     * n = rdi
     * sorted = rsi
     * q = rdx
     * keys = rcx
     * idx = r8
     *
     * We'll use:
     * r10 = current key
     * r11 = lo
     * rax = hi
     * r9  = mid
     * rdx = remaining count (decremented each iteration)
     */
    
    /* r12 = n (we need to preserve n across the outer loop) */
    movq    %rdi, %r12
    
    /* outer loop: for each key */
.outer_loop:
    testq   %rdx, %rdx
    jle     .done
    
    /* load current key */
    movq    (%rcx), %r10
    
    /* lo = 0, hi = n */
    xorl    %r11d, %r11d    /* lo = 0 */
    movq    %r12, %rax      /* hi = n */
    
    .binary_search:
    /* while lo < hi */
    cmpq    %rax, %r11
    jge     .search_done
    
    /* mid = (lo + hi) / 2 */
    addq    %rax, %r11      /* r11 = lo + hi */
    sarq    $1, %r11        /* mid = (lo + hi) >> 1, arithmetic shift for non-negative */
    movq    %r11, %r9       /* save mid in r9 */
    
    /* compare sorted[mid] with key */
    leaq    (%rsi, %r9, 8), %rax   /* rax = &sorted[mid] */
    movq    (%rax), %rax           /* rax = sorted[mid] */
    
    /* if sorted[mid] < key, then lo = mid + 1 */
    cmpq    %r10, %rax
    jl      .go_left
    
    /* sorted[mid] >= key, so hi = mid */
    movq    %r9, %rax
    jmp     .binary_search
    
    .go_left:
    /* sorted[mid] < key, so lo = mid + 1 */
    addq    $1, %r9         /* r9 = mid + 1 */
    movq    %r9, %r11       /* lo = mid + 1 */
    jmp     .binary_search
    
    .search_done:
    /* store lo (r11) to idx */
    movq    %r11, (%r8)
    
    /* advance pointers and decrement count */
    addq    $8, %rcx        /* next key */
    addq    $8, %r8         /* next idx */
    decq    %rdx            /* one fewer key */
    jmp     .outer_loop
    
    .done:
    ret
    
    .size lower_bound, .-lower_bound
