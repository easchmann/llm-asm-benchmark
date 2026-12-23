# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64: %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
#
# Implementation of:
#   for (t = 0; t < tsteps; t++) {
#       for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
#       for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
#   }
#
# The two statements per time step are identical except for the source and
# destination arrays, so they are expressed as 2*tsteps "half-steps" that
# read from %rdx and write to %rcx, swapping the two pointers after each
# half-step.  After an even number of half-steps the pointers are back to
# their original roles (A stays A, B stays B), and both arrays have been
# updated for every completed time step.
#
# Each half-step: a 4-wide AVX vector loop followed by a scalar remainder.
# Input: %ymm2 = {3.0, 3.0, 3.0, 3.0} (low lane doubles as the scalar 3.0).
# %rax = index i, %r8 = vector end = 1 + ((n-2) & -4), %r9 = n - 1.
#
# Only caller-saved registers are used; no callee-saved state is touched.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    addq    %rdi, %rdi                      # number of half-steps = 2 * tsteps
    vbroadcastsd .Lthree(%rip), %ymm2       # ymm2 = broadcast 3.0

.Lhalf_loop:
    # ---- vector part: i = 1 .. 1+((n-2)&-4), step 4 ------------------
    movq    %rsi, %r8
    subq    $2, %r8                         # r8 = n - 2
    andq    $-4, %r8                        # round down to multiple of 4
    addq    $1, %r8                         # r8 = vector range end
    leaq    -1(%rsi), %r9                   # r9 = n - 1 (end of interior)
    movq    $1, %rax                        # i = 1
    cmpq    %r8, %rax
    jge     .Lscalar                        # no full vector of 4 elements

.Lvec_loop:
    vmovupd -8(%rdx,%rax,8), %ymm0          # src[i-1 .. i+2]
    vmovupd 0(%rdx,%rax,8), %ymm1           # src[i   .. i+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0    # + src[i+1 .. i+4]
    vdivpd  %ymm2, %ymm0, %ymm0             # / 3.0
    vmovupd %ymm0, 0(%rcx,%rax,8)           # dst[i .. i+3]
    addq    $4, %rax
    cmpq    %r8, %rax
    jb      .Lvec_loop

    # ---- scalar remainder: i = r8 .. n-2 ------------------------------
.Lscalar:
    cmpq    %r9, %rax
    jge     .Lswap
.Lsca_loop:
    vmovsd  -8(%rdx,%rax,8), %xmm0          # src[i-1]
    vaddsd  0(%rdx,%rax,8), %xmm0, %xmm0    # + src[i]
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0    # + src[i+1]
    vdivsd  %xmm2, %xmm0, %xmm0             # / 3.0
    vmovsd  %xmm0, 0(%rcx,%rax,8)           # dst[i]
    incq    %rax
    cmpq    %r9, %rax
    jb      .Lsca_loop

    # ---- swap source and destination, next half-step ------------------
.Lswap:
    movq    %rdx, %rax                      # swap rdx <-> rcx
    movq    %rcx, %rdx
    movq    %rax, %rcx
    decq    %rdi
    jnz     .Lhalf_loop

    vzeroupper
    ret
.Lfe_jacobi1d:
    .size jacobi1d, .Lfe_jacobi1d - jacobi1d

    .section .rodata
    .align 8
.Lthree:
    .double 3.0
