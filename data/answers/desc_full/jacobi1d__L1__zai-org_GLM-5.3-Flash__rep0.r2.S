# jacobi1d - 1D Jacobi stencil, two sweeps per timestep.
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64: tsteps -> rdi, n -> rsi, A -> rdx, B -> rcx
#
# Per timestep:
#   for i in [1, n-2]: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
#   for i in [1, n-2]: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
#
# Each sweep's source array is not modified while it is being read, so the
# overlapping stencil loads can be vectorized. One vector iteration handles
# 8 interior elements as two independent 4-lane stencils (a YMM register
# holds 4 doubles). vdivpd by 3.0 keeps IEEE division semantics identical
# to the scalar reference; the remainder is done scalar. Boundary elements
# (A[0], A[n-1], B[0], B[n-1]) are never written.
#
# Offset bookkeeping: with the read pointer at &src[i-1] and the write
# pointer at &dst[i], the three stencils for outputs j..j+3 need
# src[j-1..j+2] (offset 0), src[j..j+3] (offset 8), src[j+1..j+4]
# (offset 16); the second group for outputs j+4..j+7 needs
# src[j+3..j+6] (offset 32), src[j+4..j+7] (offset 40), src[j+5..j+8]
# (offset 48), stored at write offset 32.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
    .align  16
jacobi1d:
    lea     -2(%rsi), %rsi          # rsi = m  = n - 2 (interior count)
    mov     %rsi, %r11
    shr     $3, %r11                # r11 = v  = number of full 8-element blocks
    vmovapd .Lvec3(%rip), %ymm3     # ymm3 = { 3.0, 3.0, 3.0, 3.0 }

.Ltimestep:
    # ---------------- pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 -------
    mov     %rdx, %r8               # r8 = read pointer, starts at A[0] (== &A[i-1], i=1)
    lea     8(%rcx), %r9            # r9 = write pointer, starts at &B[1]
    mov     %r11, %r10              # block counter
.Lvec1:
    test    %r10, %r10
    je      .Ltail1
    # first 4 outputs: B[i .. i+3] from A[i-1 .. i+4]
    vmovupd (%r8), %ymm0            # A[i-1 .. i+2]
    vmovupd 8(%r8), %ymm1           # A[i   .. i+3]
    vmovupd 16(%r8), %ymm2          # A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)            # B[i .. i+3]
    # second 4 outputs: B[i+4 .. i+7] from A[i+3 .. i+8]
    vmovupd 32(%r8), %ymm0          # A[i+3 .. i+6]
    vmovupd 40(%r8), %ymm1          # A[i+4 .. i+7]
    vmovupd 48(%r8), %ymm2          # A[i+5 .. i+8]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 32(%r9)          # B[i+4 .. i+7]
    add     $64, %r8
    add     $64, %r9
    dec     %r10
    jne     .Lvec1
.Ltail1:
    mov     %rsi, %r10
    and     $7, %r10                # leftover interior elements
    jz      .Lpass2
    mov     %r11, %rax
    shl     $3, %rax                # rax = 8*v ; next interior index i = 8*v + 1
    lea     (%rdx,%rax,8), %r8      # &A[8*v] = &A[i-1]
    lea     8(%rcx,%rax,8), %r9     # &B[8*v+1] = &B[i]
.Lsc1:
    vmovsd  (%r8), %xmm0            # A[i-1]
    vmovsd  8(%r8), %xmm1           # A[i]
    vmovsd  16(%r8), %xmm2          # A[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0     # divide by 3 (low lane of ymm3)
    vmovsd  %xmm0, (%r9)
    add     $8, %r8
    add     $8, %r9
    dec     %r10
    jne     .Lsc1

.Lpass2:
    # ---------------- pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 -------
    mov     %rcx, %r8               # r8 = read pointer, starts at B[0] (== &B[i-1], i=1)
    lea     8(%rdx), %r9            # r9 = write pointer, starts at &A[1]
    mov     %r11, %r10
.Lvec2:
    test    %r10, %r10
    je      .Ltail2
    vmovupd (%r8), %ymm0
    vmovupd 8(%r8), %ymm1
    vmovupd 16(%r8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    vmovupd 32(%r8), %ymm0
    vmovupd 40(%r8), %ymm1
    vmovupd 48(%r8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 32(%r9)
    add     $64, %r8
    add     $64, %r9
    dec     %r10
    jne     .Lvec2
.Ltail2:
    mov     %rsi, %r10
    and     $7, %r10
    jz      .Lnext
    mov     %r11, %rax
    shl     $3, %rax
    lea     (%rcx,%rax,8), %r8      # &B[8*v] = &B[i-1], i = 8*v + 1
    lea     8(%rdx,%rax,8), %r9     # &A[8*v+1] = &A[i]
.Lsc2:
    vmovsd  (%r8), %xmm0            # B[i-1]
    vmovsd  8(%r8), %xmm1           # B[i]
    vmovsd  16(%r8), %xmm2          # B[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    add     $8, %r8
    add     $8, %r9
    dec     %r10
    jne     .Lsc2

.Lnext:
    dec     %rdi
    jne     .Ltimestep
    vzeroupper
    ret
.Lfn_end:
    .size   jacobi1d, .Lfn_end - jacobi1d

    .section .rodata
    .align  32
.Lvec3:
    .double 3.0, 3.0, 3.0, 3.0
