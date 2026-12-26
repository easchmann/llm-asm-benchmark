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
    /* A_curr = A + row_stride, B_curr = B + row_stride */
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
    leaq    -%r10(%rax), %rdx /* A_prev = A_curr - row_stride */
    leaq    %r10(%rax), %rcx  /* A_next = A_curr + row_stride */

    /* Process interior rows (i = 1 to n-2) */
    movq    %r11, %rbp        /* row counter = n-2 */
.Lrow_loop:
    /* Process interior columns (j = 1 to n-2) in chunks of 4 */
    movq    %r11, %r15        /* col counter = n-2 */
    xorl    %eax, %eax        /* column offset index */

.Lcol_loop:
    /* Load 4 elements from A_curr[j..j+3] */
    vmovupd (%rax,%rax,1), %ymm2       /* center: A_curr + 8*%rax? Wait, %rax is pointer */
    /* Actually, %rax is pointer to A_curr row start. We need to index by column. */
    /* Let's use %r8 as row base, and index with %rax as byte offset. */
    /* Better: use base + index addressing. */
    /* We have row base in %r8 (A_curr), %rdx (A_prev), %rcx (A_next), %rdi (A_left = A_curr - 8), %rsi (A_right = A_curr + 8) */
    /* Column offset in %rax (bytes). */

    /* Load center 4 doubles from A_curr */
    vmovupd (%r8,%rax), %ymm2
    /* Load left 4 doubles from A_curr (j-1) */
    vmovupd (%rdi,%rax), %ymm3
    /* Load right 4 doubles from A_curr (j+1) */
    vmovupd (%rsi,%rax), %ymm4
    /* Load up 4 doubles from A_prev (i-1) */
    vmovupd (%rdx,%rax), %ymm5
    /* Load down 4 doubles from A_next (i+1) */
    vmovupd (%rcx,%rax), %ymm6

    /* Sum: center + left + right + up + down */
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm2, %ymm2
    vaddpd  %ymm6, %ymm2, %ymm2

    /* Multiply by 0.2 */
    vmulpd  %ymm0, %ymm2, %ymm2

    /* Store to B_curr */
    vmovupd %ymm2, (%rbx,%rax)

    /* Advance column offset by 32 bytes (4 doubles) */
    addq    $32, %rax
    subq    $4, %r15
    jg      .Lcol_loop

    /* Row done, advance to next row */
    addq    %r10, %r8     /* A_curr += row_stride */
    addq    %r10, %r9     /* B_curr += row_stride */
    addq    %r10, %rdi    /* A_left += row_stride */
    addq    %r10, %rsi    /* A_right += row_stride */
    addq    %r10, %rdx    /* A_prev += row_stride */
    addq    %r10, %rcx    /* A_next += row_stride */
    addq    %r10, %rbx    /* B_curr += row_stride (already in %rbx) */

    decq    %rbp
    jg      .Lrow_loop

    /* First half done. Now second half: update A from B. */
    /* Swap roles: now B is source, A is dest. */
    /* We need to iterate again over interior. */
    /* Reset pointers to first interior row. */
    /* A_curr = A + row_stride (original %r12 + %r10) */
    /* B_curr = B + row_stride (original %r13 + %r10) */
    /* But we have advanced %r8, %r9, etc. Let's recompute from bases. */
    leaq    (%r12,%r10), %r8  /* A_curr */
    leaq    (%r13,%r10), %r9  /* B_curr */

    /* For second half: source is B, dest is A. */
    /* B_curr = %r9, B_prev = %r9 - row_stride, B_next = %r9 + row_stride */
    /* B_left = B_curr - 8, B_right = B_curr + 8 */
    /* Dest A_curr = %r8 */
    movq    %r9, %rbx         /* B_curr */
    leaq    -8(%rbx), %rdi    /* B_left */
    leaq    8(%rbx), %rsi     /* B_right */
    leaq    -%r10(%rbx), %rdx /* B_prev */
    leaq    %r10(%rbx), %rcx  /* B_next */

    movq    %r11, %rbp        /* row counter = n-2 */
.Lrow_loop2:
    movq    %r11, %r15        /* col counter = n-2 */
    xorl    %eax, %eax        /* column offset */

.Lcol_loop2:
    /* Load from B_curr (center) */
    vmovupd (%rbx,%rax), %ymm2
    /* Load from B_left */
    vmovupd (%rdi,%rax), %ymm3
    /* Load from B_right */
    vmovupd (%rsi,%rax), %ymm4
    /* Load from B_prev */
    vmovupd (%rdx,%rax), %ymm5
    /* Load from B_next */
    vmovupd (%rcx,%rax), %ymm6

    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm2, %ymm2
    vaddpd  %ymm6, %ymm2, %ymm2

    vmulpd  %ymm1, %ymm2, %ymm2

    /* Store to A_curr */
    vmovupd %ymm2, (%r8,%rax)

    addq    $32, %rax
    subq    $4, %r15
    jg      .Lcol_loop2

    /* Next row */
    addq    %r10, %r8     /* A_curr += row_stride */
    addq    %r10, %rbx    /* B_curr += row_stride */
    addq    %r10, %rdi    /* B_left += row_stride */
    addq    %r10, %rsi    /* B_right += row_stride */
    addq    %r10, %rdx    /* B_prev += row_stride */
    addq    %r10, %rcx    /* B_next += row_stride */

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
LC0:
    .double 0.2
.size jacobi2d, .-jacobi2d
