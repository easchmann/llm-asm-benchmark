# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
# System V AMD64, GNU as, AT&T syntax. Uses AVX (256-bit) + scalar SSE2.

    .text
    .p2align 4
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    testq   %rdi, %rdi
    jle     .Lret                    # nothing to do if tsteps <= 0

    vbroadcastsd .LC3(%rip), %ymm7   # 3.0 in every lane (divisor)
    leaq    -5(%rsi), %r10           # max start index for a full 4-wide vector step
    leaq    -1(%rsi), %r11           # first index past the interior (i < n-1)
    xorl    %r8d, %r8d               # t = 0

.Ltstep:
    # ---- Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i = 1 .. n-2 ----
    movl    $1, %r9d                 # i = 1
.Lbvec:
    cmpq    %r10, %r9                # i <= n-5 -> full vector fits in bounds
    jg      .Lbscalar
    vmovupd -8(%rdx,%r9,8), %ymm0    # A[i-1 .. i+2]
    vmovupd  0(%rdx,%r9,8), %ymm1    # A[i   .. i+3]
    vmovupd  8(%rdx,%r9,8), %ymm2    # A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm3      # (A[i-1] + A[i])
    vaddpd  %ymm2, %ymm3, %ymm3      #          + A[i+1]
    vdivpd  %ymm7, %ymm3, %ymm3      # / 3.0
    vmovupd %ymm3, 0(%rcx,%r9,8)     # B[i .. i+3]
    addq    $4, %r9
    jmp     .Lbvec
.Lbscalar:
    cmpq    %r11, %r9                # i < n-1
    jge     .Lbdone
    vmovsd  -8(%rdx,%r9,8), %xmm0
    vaddsd   0(%rdx,%r9,8), %xmm0, %xmm0
    vaddsd   8(%rdx,%r9,8), %xmm0, %xmm0
    vdivsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rcx,%r9,8)
    incq    %r9
    jmp     .Lbscalar
.Lbdone:

    # ---- Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i = 1 .. n-2 ----
    movl    $1, %r9d                 # i = 1
.Lavec:
    cmpq    %r10, %r9
    jg      .Lascalar
    vmovupd -8(%rcx,%r9,8), %ymm0    # B[i-1 .. i+2]
    vmovupd  0(%rcx,%r9,8), %ymm1    # B[i   .. i+3]
    vmovupd  8(%rcx,%r9,8), %ymm2    # B[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vdivpd  %ymm7, %ymm3, %ymm3
    vmovupd %ymm3, 0(%rdx,%r9,8)     # A[i .. i+3]
    addq    $4, %r9
    jmp     .Lavec
.Lascalar:
    cmpq    %r11, %r9
    jge     .Ladone
    vmovsd  -8(%rcx,%r9,8), %xmm0
    vaddsd   0(%rcx,%r9,8), %xmm0, %xmm0
    vaddsd   8(%rcx,%r9,8), %xmm0, %xmm0
    vdivsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rdx,%r9,8)
    incq    %r9
    jmp     .Lascalar
.Ladone:

    incq    %r8                      # t++
    cmpq    %rdi, %r8
    jl      .Ltstep

    vzeroupper
.Lret:
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
