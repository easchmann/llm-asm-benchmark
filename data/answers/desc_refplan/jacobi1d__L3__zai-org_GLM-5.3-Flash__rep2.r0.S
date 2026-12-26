# jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64: tsteps -> rdi, n -> rsi, A -> rdx, B -> rcx
#
# Each of the 2*tsteps half-steps reads from rdx and writes to rcx
# (interior elements 1 .. n-2), then the two pointers are swapped so
# the first half-step goes A->B, the second B->A, etc.  After an even
# number of half-steps rdx/rcx are back to A/B, so boundaries in both
# arrays are never written and the result ends up in the caller's A and B.
#
# Vector part (AVX, 256-bit): indices i = 1, 5, 9, ... < r8 where
#   r8 = 1 + ((n-2) & -4)
# Scalar part handles the remainder up to n-2 (i < r9 = n-1).

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    lea     rdi, [rdi + rdi]        # rdi = 2 * tsteps  (half-steps)
    lea     r9,  [rsi - 1]          # r9  = n - 1 (exclusive end of interior)
    lea     r8,  [rsi - 2]
    and     r8,  -4
    lea     r8,  [r8 + 1]           # r8  = 1 + ((n - 2) & -4)
    lea     r10, [rip + .Lthree]
    vmovapd ymm2, [r10]             # ymm2 / xmm2 = 3.0 broadcast

.Lhalf:
    mov     rax, 1                  # i = 1 (first interior element)

.Lvec:                              # ---- vector part: 4 elements per iter ----
    cmp     rax, r8
    jae     .Lscal
    vmovupd ymm0, [rdx + rax*8 - 8] # src[i-1 .. i+2]
    vmovupd ymm1, [rdx + rax*8]     # src[i   .. i+3]
    vmovupd ymm3, [rdx + rax*8 + 8] # src[i+1 .. i+4]  (i+4 <= r8 <= n-1)
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm3
    vdivpd  ymm0, ymm0, ymm2
    vmovupd [rcx + rax*8], ymm0     # dst[i .. i+3]
    add     rax, 4
    jmp     .Lvec

.Lscal:                             # ---- scalar part: remaining tail ----
    cmp     rax, r9
    jae     .Lswap
    vmovsd  xmm0, [rdx + rax*8 - 8] # src[i-1]
    vmovsd  xmm1, [rdx + rax*8]     # src[i]
    vmovsd  xmm3, [rdx + rax*8 + 8] # src[i+1]
    vaddsd  xmm0, xmm0, xmm1
    vaddsd  xmm0, xmm0, xmm3
    vdivsd  xmm0, xmm0, xmm2        # xmm2 low lane is 3.0
    vmovsd  [rcx + rax*8], xmm0     # dst[i]
    inc     rax
    jmp     .Lscal

.Lswap:
    xchg    rdx, rcx                # src <-> dst for next half-step
    dec     rdi
    jnz     .Lhalf

    vzeroupper
    ret
    .size   jacobi1d, . - jacobi1d

    .section .rodata
    .align  32
.Lthree:
    .double 3.0, 3.0, 3.0, 3.0
