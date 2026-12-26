# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V ABI: rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# for (long t = 0; t < tsteps; t++) {
#     for (long i = 1; i < n - 1; i++)
#         B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;
#     for (long i = 1; i < n - 1; i++)
#         A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
# }
#
# AVX (256-bit) vectorized: 4 doubles per iteration, scalar tail.
# Uses actual division by 3.0 to preserve round-to-nearest semantics
# of the original C code.
#
# Assemble with e.g.: gcc -c -mavx jacobi1d.S

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    # %r10 -> pointer to the 3.0 constants (vector + scalar)
    leaq    .Lc3(%rip), %r10
    vmovapd (%r10), %ymm4          # ymm4 = {3.0, 3.0, 3.0, 3.0}
    movq    %rdi, %r11             # r11 = time step counter

.Ltime:
    # ================= Phase 1: B[i] from A =================
    # Vector part: i = 1, 5, 9, ... while i <= n - 5
    leaq    -5(%rsi), %r9          # r9 = n - 5 (last vector start index)
    movq    $1, %r8                # r8 = i
    cmpq    %r9, %r8
    jg      .Ltail1
.Lvec1:
    vmovupd -8(%rdx,%r8,8), %ymm0  # A[i-1 .. i+2]
    vmovupd  (%rdx,%r8,8), %ymm1   # A[i   .. i+3]
    vmovupd  8(%rdx,%r8,8), %ymm2  # A[i+1 .. i+4]
    vaddpd  %ymm0, %ymm1, %ymm1    # A[i-1]+A[i]  (elementwise)
    vaddpd  %ymm2, %ymm1, %ymm1    # + A[i+1]
    vdivpd  %ymm4, %ymm1, %ymm1    # / 3.0
    vmovupd %ymm1, (%rcx,%r8,8)    # store B[i .. i+3]
    addq    $4, %r8
    cmpq    %r9, %r8
    jle     .Lvec1
.Ltail1:
    # Scalar tail: i from r8 while i <= n - 2
    leaq    -2(%rsi), %r9          # r9 = n - 2
    cmpq    %r9, %r8
    jg      .Lphase2
.Lscal1:
    vmovsd  -8(%rdx,%r8,8), %xmm0  # A[i-1]
    vaddsd  (%rdx,%r8,8), %xmm0, %xmm0   # + A[i]
    vaddsd  8(%rdx,%r8,8), %xmm0, %xmm0  # + A[i+1]
    vdivsd  (%r10), %xmm0, %xmm0   # / 3.0
    vmovsd  %xmm0, (%rcx,%r8,8)    # B[i]
    incq    %r8
    cmpq    %r9, %r8
    jle     .Lscal1

.Lphase2:
    # ================= Phase 2: A[i] from B =================
    leaq    -5(%rsi), %r9
    movq    $1, %r8
    cmpq    %r9, %r8
    jg      .Ltail2
.Lvec2:
    vmovupd -8(%rcx,%r8,8), %ymm0  # B[i-1 .. i+2]
    vmovupd  (%rcx,%r8,8), %ymm1   # B[i   .. i+3]
    vmovupd  8(%rcx,%r8,8), %ymm2  # B[i+1 .. i+4]
    vaddpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vdivpd  %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r8,8)    # store A[i .. i+3]
    addq    $4, %r8
    cmpq    %r9, %r8
    jle     .Lvec2
.Ltail2:
    leaq    -2(%rsi), %r9
    cmpq    %r9, %r8
    jg      .Lnextt
.Lscal2:
    vmovsd  -8(%rcx,%r8,8), %xmm0  # B[i-1]
    vaddsd  (%rcx,%r8,8), %xmm0, %xmm0
    vaddsd  8(%rcx,%r8,8), %xmm0, %xmm0
    vdivsd  (%r10), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r8,8)    # A[i]
    incq    %r8
    cmpq    %r9, %r8
    jle     .Lscal2

.Lnextt:
    decq    %r11
    jnz     .Ltime

    vzeroupper
    ret

    .section .rodata
    .align 32
.Lc3:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0

    .size jacobi1d, .-jacobi1d
