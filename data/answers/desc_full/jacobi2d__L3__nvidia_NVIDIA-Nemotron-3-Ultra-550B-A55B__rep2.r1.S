.section .rodata
.align 16
c0_2:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    movq    %rdi, %rbx            /* tsteps */
    movq    %rsi, %rbp            /* n */
    movq    %rdx, %r12            /* A base */
    movq    %rcx, %r13            /* B base */

    /* stride = n * 8 (bytes per row) */
    movq    %rbp, %r14
    salq    $3, %r14              /* r14 = n*8 */

    /* n_minus_2 = n - 2 */
    movq    %rbp, %r10
    subq    $2, %r10              /* r10 = n-2 */

    /* Load constant 0.2 into xmm0 and broadcast to ymm0 */
    vmovsd  c0_2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

.L_tloop:
    /* Two updates per time step: first B from A, then A from B */
    movq    %r12, %r8             /* src = A */
    movq    %r13, %r9             /* dst = B */
    movl    $2, %ecx              /* two updates */

.L_update_loop:
    /* Outer loop over interior rows i = 1 .. n-2 */
    movq    $1, %r15              /* i = 1 */

.L_i_loop:
    /* Compute row pointers for current i */
    movq    %r15, %rax
    imulq   %r14, %rax            /* rax = i * stride */
    leaq    (%r8, %rax), %rsi     /* rsi = src_curr */
    leaq    (%r9, %rax), %rdi     /* rdi = dst_curr */
    /* src_up = src_curr - stride */
    movq    %rsi, %rdx
    subq    %r14, %rdx
    /* src_down = src_curr + stride */
    movq    %rsi, %rcx
    addq    %r14, %rcx

    /* Prepare for vectorized inner loop over j */
    movq    $1, %r11              /* j = 1 */
    movq    %r10, %rax
    subq    $3, %rax              /* rax = n-5 (last j for a full vector) */
    cmpq    $1, %rax
    jl      .L_scalar_loop        /* if n-5 < 1, skip vector loop */

.L_vec_loop:
    /* Load five vectors: center, up, down, left, right */
    vmovupd (%rsi,%r11,8), %ymm1          /* center */
    vmovupd (%rdx,%r11,8), %ymm2          /* up */
    vmovupd (%rcx,%r11,8), %ymm3          /* down */
    vmovupd -8(%rsi,%r11,8), %ymm4        /* left */
    vmovupd 8(%rsi,%r11,8), %ymm5         /* right */

    /* Sum = center + up + down + left + right */
    vaddpd  %ymm2, %ymm1, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6

    /* Multiply by 0.2 */
    vmulpd  %ymm0, %ymm6, %ymm6

    /* Store result */
    vmovupd %ymm6, (%rdi,%r11,8)

    /* Next vector */
    addq    $4, %r11
    cmpq    %rax, %r11
    jle     .L_vec_loop

.L_scalar_loop:
    /* Scalar remainder loop for j from r11 to n-2 */
    cmpq    %r10, %r11
    jg      .L_i_next

.L_scalar_body:
    vmovsd  (%rsi,%r11,8), %xmm1          /* center */
    vmovsd  (%rdx,%r11,8), %xmm2          /* up */
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%rcx,%r11,8), %xmm2          /* down */
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  -8(%rsi,%r11,8), %xmm2        /* left */
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  8(%rsi,%r11,8), %xmm2         /* right */
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1           /* *0.2 */
    vmovsd  %xmm1, (%rdi,%r11,8)

    addq    $1, %r11
    cmpq    %r10, %r11
    jle     .L_scalar_body

.L_i_next:
    addq    $1, %r15
    cmpq    %r10, %r15
    jle     .L_i_loop

    /* Swap src and dst for the next update */
    xchgq   %r8, %r9
    decl    %ecx
    jnz     .L_update_loop

    /* Next time step */
    decq    %rbx
    jnz     .L_tloop

    /* Clean up AVX state */
    vzeroupper

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
