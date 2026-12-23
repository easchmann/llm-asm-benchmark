/*
 * jacobi2d - 2D Jacobi iteration
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 */

    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 8
L_02:
    .quad 0.2
    .section .text

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    
    /* r12 = 2 * tsteps (half-step counter) */
    leaq    (%rdi,%rdi), %r12

    /* rax = 8 * n (row stride in bytes) */
    movq    %rsi, %rax
    salq    $3, %rax
    movq    %rax, %r13          /* save row stride in r13 */

    /* r14 = n - 1 (row loop exclusive bound) */
    leaq    -1(%rsi), %r14

    /* r15 = vec_end = 1 + ((n-2) & ~3) */
    leaq    -2(%rsi), %r15
    andq    $-4, %r15
    leaq    1(%r15), %r15

    /* Broadcast 0.2 into ymm15 */
    vmovsd  L_02(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm15

L_halfstep:
    /* Source = rdx, Destination = rcx */
    /* Set up row pointers for i = 1 */
    movq    %rdx, %rbx              /* src_row_i_minus_1 = row 0 */
    leaq    (%rdx,%r13), %r11       /* src_row_i = row 1 */
    leaq    (%rdx,%r13,2), %r10     /* src_row_i_plus_1 = row 2 */
    leaq    (%rcx,%r13), %r12       /* dst_row_i = row 1 */

    /* Row loop: i = 1 to n-2 */
    movq    $1, %r8

L_row_loop:
    /* Vector part: j = 1, 5, 9, ... while j < r15 (vec_end) */
    /* Byte offset = 8 * j, starting at 8 */
    movq    $8, %rax                /* rax = byte offset, starts at col 1 */
    /* End offset: 8 * (vec_end - 4 + 1) ... actually we loop while 8*j < 8*vec_end */
    /* i.e., while rax < 8 * r15 */
    movq    %r15, %rcx              /* Wait, can't use rcx! It's the dest base! */
    
    /* I need to be more careful. Let me use r9 for the comparison value */
    /* 8 * vec_end */
    movq    %r15, %rax
    salq    $3, %rax
    movq    %rax, %r9               /* r9 = 8 * vec_end */

    movq    $8, %rax                /* rax = current byte offset (8 * j) */

L_vec_loop:
    /* Center: src_row_i + rax */
    vloadu256  (%r11,%rax), %ymm0
    /* Left: src_row_i + rax - 8 */
    vloadu256  -8(%r11,%rax), %ymm1
    vadd256    %ymm1, %ymm0, %ymm0
    /* Right: src_row_i + rax + 8 */
    vloadu256  8(%r11,%rax), %ymm1
    vadd256    %ymm1, %ymm0, %ymm0
    /* Up: src_row_i_minus_1 + rax */
    vloadu256  (%rbx,%rax), %ymm1
    vadd256    %ymm1, %ymm0, %ymm0
    /* Down: src_row_i_plus_1 + rax */
    vloadu256  (%r10,%rax), %ymm1
    vadd256    %ymm1, %ymm0, %ymm0
    /* Multiply by 0.2 */
    vmul256    %ymm15, %ymm0, %ymm0
    /* Store to dst_row_i + rax */
    vstoreu256 %ymm0, (%r12,%rax)

    addq    $32, %rax
    cmpq    %r9, %rax
    jb      L_vec_loop

    /* Scalar part: j from vec_end to n-2 */
    /* Byte offset starts at 8 * vec_end */
    movq    %r15, %rax
    salq    $3, %rax                /* rax = 8 * vec_end */
    /* End: 8 * (n-1) */
    movq    %rsi, %rcx              /* NO! rcx is dest base */
    
    /* Use r9 for end again */
    leaq    -1(%rsi), %r9
    salq    $3, %r9                 /* r9 = 8 * (n-1) */

L_scalar_loop:
    /* Center: A[i,j] */
    vmovsd    0(%r11,%rax), %xmm0
    /* Left: A[i,j-1] */
    vmovsd    -8(%r11,%rax), %xmm1
    vaddsd    %xmm1, %xmm0, %xmm0
    /* Right: A[i,j+1] */
    vmovsd    8(%r11,%rax), %xmm1
    vaddsd    %xmm1, %xmm0, %xmm0
    /* Up: A[i-1,j] */
    vmovsd    0(%rbx,%rax), %xmm1
    vaddsd    %xmm1, %xmm0, %xmm0
    /* Down: A[i+1,j] */
    vmovsd    0(%r10,%rax), %xmm1
    vaddsd    %xmm1, %xmm0, %xmm0
    /* Multiply by 0.2 */
    vmulsd    %xmm15, %xmm0, %xmm0
    /* Store */
    vstoresd  %xmm0, (%r12,%rax)

    addq    $8, %rax
    cmpq    %r9, %rax
    jb      L_scalar_loop

    /* Advance to next row */
    addq    %r13, %rbx
    addq    %r13, %r11
    addq    %r13, %r10
    addq    %r13, %r12
    addq    $1, %r8
    cmpq    %r14, %r8
    jb      L_row_loop

    /* Swap A and B */
    xchgq   %rdx, %rcx

    /* Decrement half-step counter */
    decq    %r12
    jnz     L_halfstep

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
