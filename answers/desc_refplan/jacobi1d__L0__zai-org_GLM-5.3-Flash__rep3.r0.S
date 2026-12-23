# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Implementation of:
#   for (t = 0; t < tsteps; t++) {
#       for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
#       for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
#   }
#
# The two statements per time step are identical except for the source and
# destination arrays, so they are expressed as 2*tsteps "half-steps" that
# read from rdx and write to rcx, swapping the two pointers after each
# half-step.  After an even number of half-steps the pointers are back to
# their original roles (A stays A, B stays B), and both arrays have been
# updated for every completed time step.
#
# Each half-step: a 4-wide AVX vector loop followed by a scalar remainder.
# Input: ymm2 = {3.0, 3.0, 3.0, 3.0} (low lane doubles as the scalar 3.0).
# rax = index i, r8 = vector end = 1 + ((n-2) & -4), r9 = n-1.
#
# Only caller-saved registers are used; no callee-saved state is touched.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    add     rdi, rdi                       # number of half-steps = 2 * tsteps
    vbroadcastsd ymm2, [rip + .Lthree]     # ymm2 = broadcast 3.0

.Lhalf_loop:
    # ---- vector part: i = 1 .. 1+((n-2)&-4), step 4 ------------------
    mov     r8, rsi
    sub     r8, 2                          # r8 = n - 2
    and     r8, -4                         # round down to multiple of 4
    add     r8, 1                          # r8 = one-past vector range start-1
    lea     r9, [rsi - 1]                  # r9 = n - 1 (end of interior)
    mov     rax, 1                         # i = 1
    cmp     rax, r8
    jge     .Lscalar                       # no full vector of 4 elements

.Lvec_loop:
    vmovupd ymm0, [rdx + 8*rax - 8]        # src[i-1 .. i+2]
    vmovupd ymm1, [rdx + 8*rax]            # src[i   .. i+3]
    vaddpd  ymm0, ymm0, ymm1
    vmovupd ymm1, [rdx + 8*rax + 8]        # src[i+1 .. i+4]
    vaddpd  ymm0, ymm0, ymm1
    vdivpd  ymm0, ymm0, ymm2               # / 3.0
    vmovupd [rcx + 8*rax], ymm0            # dst[i .. i+3]
    add     rax, 4
    cmp     rax, r8
    jb      .Lvec_loop

    # ---- scalar remainder: i = r8 .. n-2 ------------------------------
.Lscalar:
    cmp     rax, r9
    jge     .Lswap
.Lsca_loop:
    vmovsd  xmm0, [rdx + 8*rax - 8]        # src[i-1]
    vaddsd  xmm0, xmm0, [rdx + 8*rax]      # + src[i]
    vaddsd  xmm0, xmm0, [rdx + 8*rax + 8]  # + src[i+1]
    vdivsd  xmm0, xmm0, xmm2               # / 3.0
    vmovsd  [rcx + 8*rax], xmm0            # dst[i]
    inc     rax
    cmp     rax, r9
    jb      .Lsca_loop

    # ---- swap source and destination, next half-step ------------------
.Lswap:
    mov     rax, rdx                       # swap rdx <-> rcx
    mov     rdx, rcx
    mov     rcx, rax
    dec     rdi
    jnz     .Lhalf_loop

    vzeroupper
    ret
.Lfe_jacobi1d:
    .size jacobi1d, .Lfe_jacobi1d - jacobi1d

    .section .rodata
    .align 8
.Lthree:
    .double 3.0
