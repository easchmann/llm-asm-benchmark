        .section .rodata
        .p2align 3
.LC_three:
        .double 3.0

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        # Defensive guards; valid inputs have tsteps >= 1 and n >= 3.
        testq   %rdi, %rdi
        jle     .Lreturn
        cmpq    $3, %rsi
        jl      .Lreturn

        # r9 = V = 8 + 32 * floor((n - 2) / 4)
        movq    %rsi, %rax
        subq    $2, %rax
        shrq    $2, %rax
        shlq    $5, %rax
        addq    $8, %rax
        movq    %rax, %r9

        # r10 = E = 8 * (n - 1), the offset of the boundary element.
        leaq    -1(%rsi), %r10
        shlq    $3, %r10

        vbroadcastsd .LC_three(%rip), %ymm3

.Ltime_loop:
        # First sweep: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
        movq    $8, %r8
        cmpq    %r9, %r8
        je      .Lb_tail_test

        .p2align 4
.Lb_vector:
        vmovupd -8(%rdx,%r8), %ymm0
        vmovupd (%rdx,%r8), %ymm1
        vmovupd 8(%rdx,%r8), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx,%r8)
        addq    $32, %r8
        cmpq    %r9, %r8
        jne     .Lb_vector

.Lb_tail_test:
        cmpq    %r10, %r8
        je      .La_setup

        .p2align 4
.Lb_scalar:
        vmovsd  -8(%rdx,%r8), %xmm0
        vmovsd  (%rdx,%r8), %xmm1
        vmovsd  8(%rdx,%r8), %xmm2
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx,%r8)
        addq    $8, %r8
        cmpq    %r10, %r8
        jne     .Lb_scalar

.La_setup:
        # Second sweep: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
        movq    $8, %r8
        cmpq    %r9, %r8
        je      .La_tail_test

        .p2align 4
.La_vector:
        vmovupd -8(%rcx,%r8), %ymm0
        vmovupd (%rcx,%r8), %ymm1
        vmovupd 8(%rcx,%r8), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx,%r8)
        addq    $32, %r8
        cmpq    %r9, %r8
        jne     .La_vector

.La_tail_test:
        cmpq    %r10, %r8
        je      .Lstep_done

        .p2align 4
.La_scalar:
        vmovsd  -8(%rcx,%r8), %xmm0
        vmovsd  (%rcx,%r8), %xmm1
        vmovsd  8(%rcx,%r8), %xmm2
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx,%r8)
        addq    $8, %r8
        cmpq    %r10, %r8
        jne     .La_scalar

.Lstep_done:
        decq    %rdi
        jne     .Ltime_loop

.Lreturn:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
