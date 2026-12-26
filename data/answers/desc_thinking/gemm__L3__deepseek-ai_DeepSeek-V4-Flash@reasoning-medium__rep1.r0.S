/*
 * x86-64 AT&T assembly implementation of:
 *   C = alpha * A * B + beta * C
 * where A: ni x nk, B: nk x nj, C: ni x nj, all row-major.
 * Uses AVX/AVX2 for vectorized inner loops.
 */
        .text
        .globl  gemm

gemm:
        /* Preserve callee-saved registers */
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Save arguments in callee-saved registers */
        movq    %rdi, %r12          /* ni */
        movq    %rsi, %r13          /* nj */
        movq    %rdx, %r14          /* nk */
        movq    %rcx, %r15          /* C */
        movq    %r8, %rbx           /* A */
        movq    %r9, %rbp           /* B */

        /* Keep alpha and beta in volatile XMM registers */
        vmovsd  %xmm0, %xmm12       /* alpha */
        vmovsd  %xmm1, %xmm13       /* beta */

        /* Loop over i (rows of C) */
        xorq    %r11, %r11          /* i = 0 */
.L_loop_i:
        cmpq    %r12, %r11
        jge     .L_end_loop_i

        /* rdi = &C[i][0] */
        imulq   %r13, %r11, %rax    /* i * nj */
        leaq    (%r15,%rax,8), %rdi

        /* rsi = &A[i][0] */
        imulq   %r14, %r11, %rax    /* i * nk */
        leaq    (%rbx,%rax,8), %rsi

        /* ---- Scale C row by beta ---- */
        xorq    %r8, %r8            /* j = 0 */
        cmpq    $4, %r13
        jl      .L_scalar_scale

        /* Vector scaling: process 4 doubles at a time */
        movq    %r13, %rax
        shrq    $2, %rax            /* vector count = nj / 4 */
        xorq    %r9, %r9
.L_vec_scale:
        vmovupd (%rdi,%r9,8), %ymm0
        vbroadcastsd %xmm13, %ymm1  /* beta in all lanes */
        vmulpd  %ymm1, %ymm0, %ymm0 /* C *= beta */
        vmovupd %ymm0, (%rdi,%r9,8)
        addq    $4, %r9
        cmpq    %rax, %r9
        jl      .L_vec_scale

        /* Remaining tail (nj % 4) */
        movq    %r9, %rax
        shlq    $2, %rax
        movq    %rax, %r8
        jmp     .L_scale_tail

.L_scalar_scale:
        xorq    %r8, %r8            /* j = 0 */
.L_scale_tail:
        cmpq    %r13, %r8
        jge     .L_after_scale
        vmovsd  (%rdi,%r8,8), %xmm0
        vmulsd  %xmm13, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%r8,8)
        incq    %r8
        jmp     .L_scale_tail
.L_after_scale:

        /* ---- Multiply A row by B columns and accumulate ---- */
        xorq    %r10, %r10          /* k = 0 */
.L_loop_k:
        cmpq    %r14, %r10
        jge     .L_end_loop_k

        /* Load a = alpha * A[i][k] and broadcast to YMM */
        vmovsd  (%rsi,%r10,8), %xmm0
        vmulsd  %xmm12, %xmm0, %xmm0
        vbroadcastsd %xmm0, %ymm0

        /* rdx = &B[k][0] */
        imulq   %r13, %r10, %rax    /* k * nj */
        leaq    (%rbp,%rax,8), %rdx

        /* Inner loop over j, vectorised by 4 */
        xorq    %r8, %r8
        cmpq    $4, %r13
        jl      .L_scalar_mul

        movq    %r13, %rax
        shrq    $2, %rax            /* vector count = nj / 4 */
        xorq    %r9, %r9
.L_vec_mul:
        vmovupd (%rdx,%r9,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1 /* a * B */
        vmovupd (%rdi,%r9,8), %ymm2 /* C */
        vaddpd  %ymm2, %ymm1, %ymm2 /* C += a*B */
        vmovupd %ymm2, (%rdi,%r9,8)
        addq    $4, %r9
        cmpq    %rax, %r9
        jl      .L_vec_mul

        /* Scalar tail */
        movq    %r9, %rax
        shlq    $2, %rax
        movq    %rax, %r8
        jmp     .L_scalar_mul_tail

.L_scalar_mul:
        xorq    %r8, %r8
.L_scalar_mul_tail:
        cmpq    %r13, %r8
        jge     .L_end_inner_mul
        vmovsd  (%rdx,%r8,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1 /* a * B */
        vmovsd  (%rdi,%r8,8), %xmm2
        vaddsd  %xmm2, %xmm1, %xmm2 /* C += a*B */
        vmovsd  %xmm2, (%rdi,%r8,8)
        incq    %r8
        jmp     .L_scalar_mul_tail
.L_end_inner_mul:

        /* Next k */
        incq    %r10
        jmp     .L_loop_k
.L_end_loop_k:

        /* Next i */
        incq    %r11
        jmp     .L_loop_i
.L_end_loop_i:

        /* Clean up YMM state and restore callee-saved registers */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
