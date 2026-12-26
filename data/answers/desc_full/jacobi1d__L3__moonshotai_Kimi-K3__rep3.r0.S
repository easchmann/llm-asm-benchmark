# jacobi1d.S
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64 calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B
#
# Each time step:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i = 1 .. n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i = 1 .. n-2
# Elements 0 and n-1 of both arrays are never written.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
    .p2align 4
jacobi1d:
    vbroadcastsd .LCthree(%rip), %ymm4  # ymm4 = {3.0,3.0,3.0,3.0}; xmm4 low = 3.0
    leaq    -1(%rsi), %r9               # r9  = n-1 : scalar loop runs while i < n-1
    leaq    -5(%rsi), %r10              # r10 = n-5 : largest valid vector block start
    testq   %rdi, %rdi
    jle     .Lret                       # nothing to do if tsteps <= 0

    .p2align 4
.Ltstep:
# ------------------------------------------------------------------
# Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0, i = 1 .. n-2
# ------------------------------------------------------------------
    movl    $1, %r8d                    # i = 1
.LvecB:
    cmpq    %r10, %r8                   # vector block valid while i <= n-5
    jg      .LtailB
    vmovupd -8(%rdx,%r8,8), %ymm0       # A[i-1 .. i+2]
    vaddpd  (%rdx,%r8,8), %ymm0, %ymm0  # + A[i   .. i+3]
    vaddpd  8(%rdx,%r8,8), %ymm0, %ymm0 # + A[i+1 .. i+4]
    vdivpd  %ymm4, %ymm0, %ymm0         # / 3.0
    vmovupd %ymm0, (%rcx,%r8,8)         # -> B[i .. i+3]
    addq    $4, %r8
    jmp     .LvecB
.LtailB:
    cmpq    %r9, %r8                    # scalar loop while i < n-1
    jge     .LpassA
    vmovsd  -8(%rdx,%r8,8), %xmm0       # A[i-1]
    vaddsd  (%rdx,%r8,8), %xmm0, %xmm0  # + A[i]
    vaddsd  8(%rdx,%r8,8), %xmm0, %xmm0 # + A[i+1]
    vdivsd  %xmm4, %xmm0, %xmm0         # / 3.0
    vmovsd  %xmm0, (%rcx,%r8,8)         # -> B[i]
    incq    %r8
    jmp     .LtailB

# ------------------------------------------------------------------
# Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0, i = 1 .. n-2
# ------------------------------------------------------------------
    .p2align 4
.LpassA:
    movl    $1, %r8d                    # i = 1
.LvecA:
    cmpq    %r10, %r8                   # vector block valid while i <= n-5
    jg      .LtailA
    vmovupd -8(%rcx,%r8,8), %ymm1       # B[i-1 .. i+2]
    vaddpd  (%rcx,%r8,8), %ymm1, %ymm1  # + B[i   .. i+3]
    vaddpd  8(%rcx,%r8,8), %ymm1, %ymm1 # + B[i+1 .. i+4]
    vdivpd  %ymm4, %ymm1, %ymm1         # / 3.0
    vmovupd %ymm1, (%rdx,%r8,8)         # -> A[i .. i+3]
    addq    $4, %r8
    jmp     .LvecA
.LtailA:
    cmpq    %r9, %r8                    # scalar loop while i < n-1
    jge     .Lnext
    vmovsd  -8(%rcx,%r8,8), %xmm1       # B[i-1]
    vaddsd  (%rcx,%r8,8), %xmm1, %xmm1  # + B[i]
    vaddsd  8(%rcx,%r8,8), %xmm1, %xmm1 # + B[i+1]
    vdivsd  %xmm4, %xmm1, %xmm1         # / 3.0
    vmovsd  %xmm1, (%rdx,%r8,8)         # -> A[i]
    incq    %r8
    jmp     .LtailA

.Lnext:
    decq    %rdi
    jnz     .Ltstep

.Lret:
    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata.cst8, "aM", @progbits, 8
    .p2align 3
.LCthree:
    .double 3.0

    .section .note.GNU-stack, "", @progbits
