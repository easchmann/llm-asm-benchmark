# jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64: tsteps -> %rdi, n -> %rsi, A -> %rdx, B -> %rcx
#
# Each of the 2*tsteps half-steps reads from %rdx (src) and writes to
# %rcx (dst), interior elements 1 .. n-2, then the two pointers are
# swapped, so the first half-step goes A->B, the second B->A, etc.
# After an even number of half-steps the pointers are back to A/B.
#
# Vector part (AVX): indices i = 1, 5, 9, ... < %r8 where
#   r8 = 1 + ((n - 2) & -4)
# Scalar part handles the remainder up to i < %r9 = n - 1.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    leaq    (%rdi,%rdi), %rdi       # rdi = 2 * tsteps (half-steps)
    leaq    -1(%rsi), %r9           # r9  = n - 1 (exclusive end of interior)
    leaq    -2(%rsi), %r8
    andq    $-4, %r8
    leaq    1(%r8), %r8             # r8  = 1 + ((n - 2) & -4)
    leaq    .Lthree(%rip), %r10
    vmovapd (%r10), %ymm2           # ymm2 = 3.0 in all four lanes

.Lhalf:
    movq    $1, %rax                # i = 1 (first interior element)

.Lvec:                              # ---- vector part: 4 elements per iter ----
    cmpq    %r8, %rax
    jae     .Lscal
    vmovupd -8(%rdx,%rax,8), %ymm0  # src[i-1 .. i+2]
    vmovupd (%rdx,%rax,8), %ymm1    # src[i   .. i+3]
    vmovupd 8(%rdx,%rax,8), %ymm3   # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)    # dst[i .. i+3]
    addq    $4, %rax
    jmp     .Lvec

.Lscal:                             # ---- scalar part: remaining tail ----
    cmpq    %r9, %rax
    jae     .Lswap
    vmovsd  -8(%rdx,%rax,8), %xmm0  # src[i-1]
    vmovsd  (%rdx,%rax,8), %xmm1    # src[i]
    vmovsd  8(%rdx,%rax,8), %xmm3   # src[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0     # xmm2 low lane is 3.0
    vmovsd  %xmm0, (%rcx,%rax,8)    # dst[i]
    incq    %rax
    jmp     .Lscal

.Lswap:
    xchgq   %rdx, %rcx              # src <-> dst for next half-step
    decq    %rdi
    jnz     .Lhalf

    vzeroupper
    ret
    .size   jacobi1d, . - jacobi1d

    .section .rodata
    .align  32
.Lthree:
    .double 3.0, 3.0, 3.0, 3.0
