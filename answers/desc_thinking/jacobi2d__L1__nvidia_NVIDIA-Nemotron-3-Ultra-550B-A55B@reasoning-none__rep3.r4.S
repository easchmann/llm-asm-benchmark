.text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments */
    movq    %rdi, %r15        /* tsteps */
    movq    %rsi, %r14        /* n */
    movq    %rdx, %r12        /* A base */
    movq    %rcx, %r13        /* B base */

    /* Check if n < 3 or tsteps < 1 */
    cmpq    $3, %r14
    jl      .Lexit
    cmpq    $1, %r15
    jl      .Lexit

    /* Pre-compute constants */
    vmovsd  .LC0(%rip), %xmm0 /* 0.2 */
    vbroadcastsd %xmm0, %ymm0 /* broadcast 0.2 to all 4 lanes */
    vbroadcastsd %xmm0, %ymm1 /* another copy */

    /* Row stride in bytes (n * 8) */
    imulq   $8, %r14, %r10    /* row_stride = n * 8 */
    /* Interior count = n - 2 */
    movq    %r14, %r11
    subq    $2, %r11          /* r11 = n - 2 */

    /* Pointers to first interior row (i=1) */
    leaq    (%r12,%r10), %r8  /* A_curr */
    leaq    (%r13,%r10), %r9  /* B_curr */

.Ltsteps_loop:
    /* Outer loop over tsteps */
    /* Save tsteps counter */
    pushq   %r15

    /* Pointers for A_curr, A_prev, A_next, B_curr */
    movq    %r8, %rax         /* A_curr */
    movq    %r9, %rbx         /* B_curr */
    leaq    -8(%rax), %rdi    /* A_curr - 1 element = left neighbor start */
    leaq    8(%rax), %rsi     /* A_curr + 1 element = right neighbor start */
    leaq    (%rax,%r10), %rdx     /* A_next = A_curr + row_stride */
    leaq    (%rax,%r10), %rcx     /* temp = A_curr + row_stride */
    subq    %r10, %rcx             /* A_prev = A_curr - row_stride */

    /* Process interior rows (i = 1 to n-2) */
    movq    %r11, %rbp        /* row counter = n-2 */
.Lrow_loop:
    /* Process interior columns (j = 1 to n-2) in chunks of 4 */
    movq    %r11, %r15        /* col counter = n-2 */
    xorl    %eax, %eax        /* column offset index */

.Lcol_loop:
    /* Load 4 elements from A_curr[j..j+3] */
    vmovupd (%rax), %ymm2       /* center */
    /* Load left 4 doubles from A_curr (j-1) */
    vmovupd (%rdi), %ymm3
    /* Load right 4 doubles from A_curr (j+1) */
    vmovupd (%rsi), %ymm4
    /* Load up 4 doubles from A_prev (i-1) */
    vmovupd (%rcx), %ymm5
    /* Load down 4 doubles from A_next (i+1) */
    vmovupd (%rdx), %ymm6

    /* Sum: center + left + right + up + down */
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm2, %ymm2
    vaddpd  %ymm6, %ymm2, %ymm2

    /* Multiply by 0.2 */
    vmulpd  %ymm0, %ymm2, %ymm2

    /* Store to B_curr */
    vmovupd %ymm2, (%rbx)

    /* Advance column offset by 32 bytes (4 doubles) */
    addq    $32, %rax
    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %rcx
    addq    $32, %rdx
    addq    $32, %rbx
    subq    $4, %r15
    jg      .Lcol_loop

    /* Row done, advance to next row */
    addq    %r10, %r8     /* A_curr += row_stride */
    addq    %r10, %r9     /* B_curr += row_stride */

    /* Update row base pointers for next row */
    movq    %r8, %rax         /* A_curr */
    movq    %r9, %rbx         /* B_curr */
    leaq    -8(%rax), %rdi    /* A_left */
    leaq    8(%rax), %rsi     /* A_right */
    leaq    (%rax,%r10), %rdx     /* A_next */
    leaq    (%rax,%r10), %rcx     /* temp */
    subq    %r10, %rcx             /* A_prev */

    decq    %rbp
    jg      .Lrow_loop

    /* First half done. Now second half: update A from B. */
    /* Reset pointers to first interior row. */
    leaq    (%r12,%r10), %r8  /* A_curr */
    leaq    (%r13,%r10), %r9  /* B_curr */

    /* For second half: source is B, dest is A. */
    movq    %r9, %rbx         /* B_curr */
    leaq    -8(%rbx), %rdi    /* B_left */
    leaq    8(%rbx), %rsi     /* B_right */
    leaq    (%rbx,%r10), %rdx     /* B_next */
    leaq    (%rbx,%r10), %rcx     /* temp */
    subq    %r10, %rcx             /* B_prev */

    movq    %r11, %rbp        /* row counter = n-2 */
.Lrow_loop2:
    movq    %r11, %r15        /* col counter = n-2 */
    xorl    %eax, %eax        /* column offset (unused, kept for symmetry) */

.Lcol_loop2:
    /* Load from B_curr (center) */
    vmovupd (%rbx), %ymm2
    /* Load from B_left */
    vmovupd (%rdi), %ymm3
    /* Load from B_right */
    vmovupd (%rsi), %ymm4
    /* Load from B_prev */
    vmovupd (%rcx), %ymm5
    /* Load from B_next */
    vmovupd (%rdx), %ymm6

    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm2, %ymm2
    vaddpd  %ymm6, %ymm2, %ymm2

    vmulpd  %ymm1, %ymm2, %ymm2

    /* Store to A_curr */
    vmovupd %ymm2, (%r8)

    addq    $32, %r8
    addq    $32, %rbx
    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %rcx
    addq    $32, %rdx
    subq    $4, %r15
    jg      .Lcol_loop2

    /* Next row */
    addq    %r10, %r8     /* A_curr += row_stride */
    addq    %r10, %r9     /* B_curr += row_stride */

    /* Update row base pointers for next row */
    movq    %r9, %rbx         /* B_curr */
    leaq    -8(%rbx), %rdi    /* B_left */
    leaq    8(%rbx), %rsi     /* B_right */
    leaq    (%rbx,%r10), %rdx     /* B_next */
    leaq    (%rbx,%r10), %rcx     /* temp */
    subq    %r10, %rcx             /* B_prev */

    decq    %rbp
    jg      .Lrow_loop2

    /* One tstep done */
    popq    %r15
    decq    %r15
    jg      .Ltsteps_loop

.Lexit:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 8
.LC0:
    .double 0.2
.size jacobi2d, .-jacobi2d

