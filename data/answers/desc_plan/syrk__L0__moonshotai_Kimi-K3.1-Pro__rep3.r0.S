        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Save arguments and form byte strides. */
        movq    %rdi, %r12              /* n */
        movq    %rsi, %r13              /* m */
        movq    %rcx, %r15              /* original A base */
        vmovapd %xmm0, %xmm14           /* alpha */
        vmovapd %xmm1, %xmm15           /* beta */
        vbroadcastsd %xmm15, %ymm4

        movq    %r12, %r8
        shlq    $3, %r8                 /* 8*n: C row stride */
        movq    %r13, %r9
        shlq    $3, %r9                 /* 8*m: A row stride */

        movq    %rdx, %r10              /* C_i = C */
        movq    %rcx, %r11              /* A_i = A */
        xorl    %ebx, %ebx              /* i = 0 */

.Lrow_loop:
        leaq    1(%rbx), %rdi           /* L = i + 1 */
        movq    %rdi, %rbp
        andq    $-4, %rbp               /* V = L rounded down to a multiple of 4 */

        /* Scale C[i,0:L] by beta. */
        movq    %r10, %rdx
        movq    %rbp, %rax
        testq   %rax, %rax
        jz      .Lscale_tail_setup

.Lscale_vector_loop:
        vmovupd (%rdx), %ymm0
        vmulpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx)
        addq    $32, %rdx
        subq    $4, %rax
        jnz     .Lscale_vector_loop

.Lscale_tail_setup:
        movq    %rdi, %rax
        subq    %rbp, %rax              /* L - V */
        testq   %rax, %rax
        jz      .Lupdate_start

.Lscale_scalar_loop:
        vmovsd  (%rdx), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)
        addq    $8, %rdx
        decq    %rax
        jnz     .Lscale_scalar_loop

.Lupdate_start:
        xorl    %esi, %esi              /* k = 0 */

.Lk_loop:
        /* t = alpha * A[i,k], retained in scalar and vector forms. */
        vmulsd  (%r11,%rsi,8), %xmm14, %xmm5
        vbroadcastsd %xmm5, %ymm1

        leaq    (%r15,%rsi,8), %rdx     /* p = &A[0,k] */
        movq    %r10, %rcx              /* q = &C[i,0] */
        movq    %rbp, %rax
        testq   %rax, %rax
        jz      .Lupdate_tail_setup

.Lupdate_vector_loop:
        /*
         * Pack A[j,k], A[j+1,k], A[j+2,k], A[j+3,k].
         * Each load is an individual, in-bounds eight-byte load.
         */
        leaq    (%rdx,%r9,2), %r14      /* p + 2*A_row_stride */
        vmovsd  (%rdx), %xmm2
        vmovhpd (%rdx,%r9), %xmm2, %xmm2
        vmovsd  (%r14), %xmm3
        vmovhpd (%r14,%r9), %xmm3, %xmm3
        vinsertf128 $1, %xmm3, %ymm2, %ymm2

        vmovupd (%rcx), %ymm0
        vmulpd  %ymm2, %ymm1, %ymm2     /* t * packed A values */
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx)

        leaq    (%r14,%r9,2), %rdx      /* p += 4*A_row_stride */
        addq    $32, %rcx
        subq    $4, %rax
        jnz     .Lupdate_vector_loop

.Lupdate_tail_setup:
        movq    %rdi, %rax
        subq    %rbp, %rax              /* L - V */
        testq   %rax, %rax
        jz      .Lnext_k

.Lupdate_scalar_loop:
        vmulsd  (%rdx), %xmm5, %xmm2    /* t * A[j,k] */
        vmovsd  (%rcx), %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)
        addq    %r9, %rdx
        addq    $8, %rcx
        decq    %rax
        jnz     .Lupdate_scalar_loop

.Lnext_k:
        incq    %rsi
        cmpq    %r13, %rsi
        jne     .Lk_loop

        incq    %rbx
        addq    %r8, %r10               /* advance C_i by one row */
        addq    %r9, %r11               /* advance A_i by one row */
        cmpq    %r12, %rbx
        jne     .Lrow_loop

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
