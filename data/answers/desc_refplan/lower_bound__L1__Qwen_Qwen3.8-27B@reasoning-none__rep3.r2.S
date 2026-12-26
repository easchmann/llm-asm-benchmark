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
     * We need to preserve all callee-saved registers we use: rbx, rbp, r12, r13, r14, r15
     * We'll save r12, r13, r14, r15 and rbx, then restore them before returning.
     * 
     * Registers we'll use:
     * r12 = n (preserve across outer loop)
     * r13 = sorted pointer (keep constant)
     * r14 = current key
     * r15 = lo
     * rbx = hi
     * rax = mid / temp
     * r9  = temp for mid
     */
    
    /* Save callee-saved registers we plan to use */
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    
    /* Set up: r12 = n, r13 = sorted */
    movq    %rdi, %r12    /* r12 = n */
    movq    %rsi, %r13    /* r13 = sorted */
    
    /* outer loop: for each key, rdx = remaining count */
.outer_loop:
    testq   %rdx, %rdx
    jle     .done
    
    /* load current key into r14 */
    movq    (%rcx), %r14
    
    /* lo = 0, hi = n */
    xorl    %r15d, %r15d  /* r15 = lo = 0 */
    movq    %r12, %rbx    /* rbx = hi = n */
    
    .binary_search:
    /* while lo < hi */
    cmpq    %rbx, %r15
    jge     .search_done
    
    /* mid = (lo + hi) / 2, using unsigned shift since both are non-negative */
    movq    %r15, %rax    /* rax = lo */
    addq    %rbx, %rax    /* rax = lo + hi */
    shrq    $1, %rax       /* mid = (lo + hi) >> 1, logical shift */
    movq    %rax, %r9      /* save mid in r9 */
    
    /* compare sorted[mid] with key */
    leaq    (%r13, %r9, 8), %rax   /* rax = &sorted[mid] */
    movq    (%rax), %rax           /* rax = sorted[mid] */
    
    /* if sorted[mid] < key, then lo = mid + 1; else hi = mid */
    cmpq    %r14, %rax
    jl      .go_left
    
    /* sorted[mid] >= key, so hi = mid */
    movq    %r9, %rbx
    jmp     .binary_search
    
    .go_left:
    /* sorted[mid] < key, so lo = mid + 1 */
    movq    %r9, %r15
    addq    $1, %r15
    jmp     .binary_search
    
    .search_done:
    /* store lo (r15) to idx */
    movq    %r15, (%r8)
    
    /* advance pointers and decrement count */
    addq    $8, %rcx        /* next key */
    addq    $8, %r8         /* next idx */
    decq    %rdx            /* one fewer key */
    jmp     .outer_loop
    
    .done:
    /* Restore callee-saved registers */
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
    
    .size lower_bound, .-lower_bound
