        .section .rodata
        .p2align 3
.LC_three:
        .double 3.0

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        # rdi = tsteps, rsi = n, rdx = A, rcx = B
        vbroadcastsd .LC_three(%rip), %ymm1

.Ltime_step:
        # Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3.
        leaq    8(%rdx), %r8            # &A[1]
        leaq    8(%rcx), %r9            # &B[1]
        movq    %rsi, %r10
        subq    $2, %r10                # Number of interior elements

        cmpq    $4, %r10
        jb      .Lb_tail_test

.Lb_vector:
        vmovupd -8(%r8), %ymm0
        vaddpd  (%r8), %ymm0, %ymm0
        vaddpd  8(%r8), %ymm0, %ymm0
        vdivpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r9)

        addq    $32, %r8
        addq    $32, %r9
        subq    $4, %r10
        cmpq    $4, %r10
        jae     .Lb_vector

.Lb_tail_test:
        testq   %r10, %r10
        je      .La_setup

.Lb_scalar:
        vmovsd  -8(%r8), %xmm0
        vaddsd  (%r8), %xmm0, %xmm0
        vaddsd  8(%r8), %xmm0, %xmm0
        vdivsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)

        addq    $8, %r8
        addq    $8, %r9
        decq    %r10
        jne     .Lb_scalar

.La_setup:
        # Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3.
        leaq    8(%rcx), %r8            # &B[1]
        leaq    8(%rdx), %r9            # &A[1]
        movq    %rsi, %r10
        subq    $2, %r10

        cmpq    $4, %r10
        jb      .La_tail_test

.La_vector:
        vmovupd -8(%r8), %ymm0
        vaddpd  (%r8), %ymm0, %ymm0
        vaddpd  8(%r8), %ymm0, %ymm0
        vdivpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r9)

        addq    $32, %r8
        addq    $32, %r9
        subq    $4, %r10
        cmpq    $4, %r10
        jae     .La_vector

.La_tail_test:
        testq   %r10, %r10
        je      .Lstep_done

.La_scalar:
        vmovsd  -8(%r8), %xmm0
        vaddsd  (%r8), %xmm0, %xmm0
        vaddsd  8(%r8), %xmm0, %xmm0
        vdivsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)

        addq    $8, %r8
        addq    $8, %r9
        decq    %r10
        jne     .La_scalar

.Lstep_done:
        decq    %rdi
        jne     .Ltime_step

        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
