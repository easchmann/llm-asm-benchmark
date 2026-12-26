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

    /* Allocate 32 bytes for locals: rem_vec, unroll_count, rem_unroll, sweep_counter */
    subq    $32, %rsp

    /* Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    movq    %rdi, %rbx            /* tsteps */
    movq    %rsi, %r15            /* n */
    movq    %rdx, %r12            /* A base */
    movq    %rcx, %r13            /* B base */

    /* stride = n * 8 */
    movq    %r15, %r14
    salq    $3, %r14              /* r14 = stride */

    /* n_minus_2 = n - 2 */
    subq    $2, %r15              /* r15 = n_minus_2 */

    /* vec_count = n_minus_2 / 4, rem_vec = n_minus_2 % 4 */
    movq    %r15, %rax
    xorq    %rdx, %rdx
    movq    $4, %rcx
    divq    %rcx                  /* rax = vec_count, rdx = rem_vec */
    movq    %rax, %rbp            /* rbp = vec_count (callee-saved) */
    movq    %rdx, (%rsp)          /* store rem_vec */

    /* unroll_count = vec_count / 4, rem_unroll = vec_count % 4 */
    movq    %rax, %rax
    xorq    %rdx, %rdx
    movq    $4, %rcx
    divq    %rcx                  /* rax = unroll_count, rdx = rem_unroll */
    movq    %rax, 8(%rsp)         /* store unroll_count */
    movq    %rdx, 16(%rsp)        /* store rem_unroll */

    /* Load constant 0.2 into ymm0 */
    vmovsd  c0_2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Initialize sweep pointers: first sweep src=A, dst=B */
    movq    %r12, %r8             /* src_base */
    movq    %r13, %r9             /* dst_base */

.L_tloop:
    /* Two sweeps per time step */
    movl    $2, 24(%rsp)          /* sweep counter */

.L_sweep_loop:
    /* Set up row base pointers for i=1 */
    movq    %r8, %rsi             /* src_up (row 0) */
    leaq    (%r8,%r14), %rdi      /* src_curr (row 1) */
    leaq    (%rdi,%r14), %rdx     /* src_down (row 2) */
    leaq    (%r9,%r14), %rcx      /* dst_curr (row 1) */

    /* Row counter */
    movq    %r15, %rax            /* rax = n_minus_2 */

.L_row_loop:
    /* Vector index starts at 8 (j=1) */
    movq    $8, %r10

    /* Unrolled vector loop (4 vectors = 16 elements per iteration) */
    movq    8(%rsp), %r11         /* unroll_count */
    testq   %r11, %r11
    jz      .L_vec_remainder_unroll

.L_vec_unroll_loop:
    /* Vector 1 */
    vmovupd (%rsi,%r10), %ymm1
    vmovupd (%rdi,%r10), %ymm2
    vmovupd (%rdx,%r10), %ymm3
    vmovupd -8(%rdi,%r10), %ymm4
    vmovupd 8(%rdi,%r10), %ymm5
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%r10)

    /* Vector 2 */
    leaq    32(%r10), %r10
    vmovupd (%rsi,%r10), %ymm1
    vmovupd (%rdi,%r10), %ymm2
    vmovupd (%rdx,%r10), %ymm3
    vmovupd -8(%rdi,%r10), %ymm4
    vmovupd 8(%rdi,%r10), %ymm5
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%r10)

    /* Vector 3 */
    leaq    32(%r10), %r10
    vmovupd (%rsi,%r10), %ymm1
    vmovupd (%rdi,%r10), %ymm2
    vmovupd (%rdx,%r10), %ymm3
    vmovupd -8(%rdi,%r10), %ymm4
    vmovupd 8(%rdi,%r10), %ymm5
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%r10)

    /* Vector 4 */
    leaq    32(%r10), %r10
    vmovupd (%rsi,%r10), %ymm1
    vmovupd (%rdi,%r10), %ymm2
    vmovupd (%rdx,%r10), %ymm3
    vmovupd -8(%rdi,%r10), %ymm4
    vmovupd 8(%rdi,%r10), %ymm5
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%r10)

    /* Advance index by 32 for next unroll (total 128 bytes = 16 elements) */
    leaq    32(%r10), %r10

    decq    %r11
    jnz     .L_vec_unroll_loop

.L_vec_remainder_unroll:
    /* Remainder vectors (0..3) */
    movq    16(%rsp), %r11        /* rem_unroll */
    testq   %r11, %r11
    jz      .L_scalar_loop

.L_vec_remainder_loop:
    vmovupd (%rsi,%r10), %ymm1
    vmovupd (%rdi,%r10), %ymm2
    vmovupd (%rdx,%r10), %ymm3
    vmovupd -8(%rdi,%r10), %ymm4
    vmovupd 8(%rdi,%r10), %ymm5
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%r10)

    addq    $32, %r10
    decq    %r11
    jnz     .L_vec_remainder_loop

.L_scalar_loop:
    /* Scalar remainder for last rem_vec elements (0..3) */
    movq    (%rsp), %r11          /* rem_vec */
    testq   %r11, %r11
    jz      .L_row_done

.L_scalar_body:
    vmovsd  (%rdi,%r10), %xmm1    /* center */
    vmovsd  (%rsi,%r10), %xmm2    /* up */
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%rdx,%r10), %xmm2    /* down */
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  -8(%rdi,%r10), %xmm2  /* left */
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  8(%rdi,%r10), %xmm2   /* right */
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%r10)

    addq    $8, %r10
    decq    %r11
    jnz     .L_scalar_body

.L_row_done:
    /* Advance row pointers by stride */
    addq    %r14, %rsi
    addq    %r14, %rdi
    addq    %r14, %rdx
    addq    %r14, %rcx

    decq    %rax
    jnz     .L_row_loop

    /* Swap src and dst for next sweep */
    xchgq   %r8, %r9

    /* Next sweep */
    decl    24(%rsp)
    jnz     .L_sweep_loop

    /* Next time step */
    decq    %rbx
    jnz     .L_tloop

    /* Clean up */
    vzeroupper
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
