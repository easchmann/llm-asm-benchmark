.section .text
.global lu
.type lu, @function
.align 16
lu:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Register assignment:
       r12 = n
       r13 = A (double*)
       r14 = ipiv (long*)
       r15 = info (return value)
       rbx = k (loop index)
       r9  = k_n = k * n
       r10 = stride = n * 8 (bytes per row)
       r8  = p (pivot row index)
       rcx = i (inner loop index)
       rax = temporary
       rdx = temporary
       rsi = temporary
       rdi = temporary
    */
    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* A */
    movq    %rdx, %r14          /* ipiv */
    xorq    %r15, %r15          /* info = 0 */
    xorq    %rbx, %rbx          /* k = 0 */
    xorq    %r9, %r9            /* k_n = 0 */
    movq    %r12, %r10
    shlq    $3, %r10            /* stride = n * 8 */

    /* Prepare absolute value mask in xmm14 (sign bit clear) */
    movabsq $0x7fffffffffffffff, %rax
    vmovq   %rax, %xmm14        /* zero-extends to 128 bits */

.loop_k:
    cmpq    %rbx, %r12
    jge     .end_k

    /* ---------- Pivot search in column k ---------- */
    /* Address of A[k*n + k] */
    leaq    (%r9, %rbx), %r11           /* k_n + k */
    leaq    (%r13, %r11, 8), %r11       /* &A[k*n + k] */
    movq    %rbx, %r8                   /* p = k */
    movsd   (%r11), %xmm0               /* max_val = A[k*n+k] */
    vandpd  %xmm14, %xmm0, %xmm0        /* max_abs = |max_val| */

    leaq    1(%rbx), %rcx               /* i = k+1 */
    leaq    (%r11, %r10), %r11          /* &A[(k+1)*n + k] */
    cmpq    %rcx, %r12
    jle     .pivot_done                 /* no more rows */

.pivot_loop:
    movsd   (%r11), %xmm1
    vandpd  %xmm14, %xmm1, %xmm1        /* |A[i*n+k]| */
    ucomisd %xmm0, %xmm1                /* compare max_abs with current abs */
    jbe     .pivot_next                 /* if max_abs >= current, keep */
    movsd   %xmm1, %xmm0                /* new max_abs */
    movq    %rcx, %r8                   /* p = i */
.pivot_next:
    addq    %r10, %r11                  /* next row */
    incq    %rcx
    cmpq    %rcx, %r12
    jg      .pivot_loop

.pivot_done:
    /* Store pivot index (0-based) */
    movq    %r8, (%r14, %rbx, 8)

    /* Check if pivot is zero (max_abs == 0) */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .pivot_zero

    /* ---------- Pivot non-zero ---------- */
    /* Swap rows k and p if p != k */
    cmpq    %r8, %rbx
    je      .no_swap

    /* Row k base: A + k_n*8 */
    leaq    (%r13, %r9, 8), %r11
    /* Row p base: A + p*n*8 */
    movq    %r8, %rax
    imulq   %r12, %rax                  /* p * n */
    leaq    (%r13, %rax, 8), %rdx

    /* Vectorized swap (4 doubles per iteration) */
    movq    %r12, %rcx
    shrq    $2, %rcx                    /* n/4 */
    testq   %rcx, %rcx
    jz      .swap_remainder
.swap_vec_loop:
    vmovupd (%r11), %ymm0
    vmovupd (%rdx), %ymm1
    vmovupd %ymm1, (%r11)
    vmovupd %ymm0, (%rdx)
    addq    $32, %r11
    addq    $32, %rdx
    decq    %rcx
    jnz     .swap_vec_loop

.swap_remainder:
    movq    %r12, %rcx
    andq    $3, %rcx                    /* n%4 */
    jz      .no_swap
.swap_scalar_loop:
    movsd   (%r11), %xmm0
    movsd   (%rdx), %xmm1
    movsd   %xmm1, (%r11)
    movsd   %xmm0, (%rdx)
    addq    $8, %r11
    addq    $8, %rdx
    decq    %rcx
    jnz     .swap_scalar_loop

.no_swap:
    /* ---------- Divide column k (rows k+1..n-1) by pivot ---------- */
    /* Pivot is now at A[k*n + k] */
    leaq    (%r9, %rbx), %r11
    movsd   (%r13, %r11, 8), %xmm0      /* pivot value */

    /* First element to divide: A[(k+1)*n + k] */
    leaq    (%r9, %r12, 1), %r11        /* k_n + n */
    addq    %rbx, %r11                  /* (k+1)*n + k */
    leaq    (%r13, %r11, 8), %r11
    leaq    1(%rbx), %rcx               /* i = k+1 */
    cmpq    %rcx, %r12
    jle     .div_done
.div_loop:
    movsd   (%r11), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%r11)
    addq    %r10, %r11
    incq    %rcx
    cmpq    %rcx, %r12
    jg      .div_loop
.div_done:

    /* ---------- Rank-1 update ---------- */
    jmp     .rank1_update

.pivot_zero:
    /* Set info = k+1 if not already set */
    testq   %r15, %r15
    jnz     .rank1_update
    leaq    1(%rbx), %rax
    movq    %rax, %r15

.rank1_update:
    /* update_len = n - k - 1 */
    movq    %r12, %rax
    subq    %rbx, %rax
    decq    %rax
    jle     .next_k                     /* skip if no update needed */

    /* Row k update start: &A[k*n + k+1] */
    leaq    1(%r9, %rbx), %r11
    leaq    (%r13, %r11, 8), %r11

    /* Outer loop over i = k+1 .. n-1 */
    movq    %r9, %r8                    /* i_n = k_n initially */
    addq    %r12, %r8                   /* i_n = (k+1)*n */
    leaq    1(%rbx), %rcx               /* i = k+1 */
.outer_i_loop:
    /* factor = A[i*n + k] */
    leaq    (%r8, %rbx), %rdx
    movsd   (%r13, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm0           /* broadcast factor to ymm0 */

    /* Row i update start: &A[i*n + k+1] */
    leaq    1(%r8, %rbx), %rdx
    leaq    (%r13, %rdx, 8), %rdi

    /* Vectorized inner loop over j */
    movq    %rax, %rdx                  /* update_len */
    shrq    $2, %rdx                    /* update_len/4 */
    movq    %r11, %rsi                  /* row k pointer */
    testq   %rdx, %rdx
    jz      .rank1_remainder
.rank1_vec_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdi), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rdx
    jnz     .rank1_vec_loop

.rank1_remainder:
    movq    %rax, %rdx
    andq    $3, %rdx                    /* update_len%4 */
    jz      .rank1_next_i
.rank1_scalar_loop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rdi), %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rdx
    jnz     .rank1_scalar_loop

.rank1_next_i:
    addq    %r12, %r8                   /* i_n += n */
    incq    %rcx
    cmpq    %rcx, %r12
    jg      .outer_i_loop

.next_k:
    incq    %rbx
    addq    %r12, %r9                   /* k_n += n */
    jmp     .loop_k

.end_k:
    /* Return info in rax */
    movq    %r15, %rax
    vzeroupper
    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lu, .-lu
