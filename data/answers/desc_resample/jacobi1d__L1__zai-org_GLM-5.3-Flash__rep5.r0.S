# jacobi1d - 1D Jacobi stencil kernel, AVX2 vectorized
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64: %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
#
# Each time step:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i = 1 .. n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i = 1 .. n-2
# Boundary elements A[0], A[n-1], B[0], B[n-1] are never written.
#
# The inner update is vectorized 4 doubles at a time with AVX2.
# Full vectors are emitted while they fit entirely inside 1..n-2;
# the remainder (fewer than 4 elements) is handled by a scalar loop,
# so no masked stores/loads are ever needed. True IEEE division
# (vdivpd/vdivsd) is used to match the C semantics of "/ 3".

    .text
    .globl  jacobi1d
    .type   jacobi1d,@function

jacobi1d:
    # %ymm15 = {3.0, 3.0, 3.0, 3.0}  (kept alive for the whole function;
    # no calls are made, so callee-saved rules for vector regs don't apply)
    vmovapd .LCthree(%rip), %ymm15

.Ltime_loop:
    # ==================== sweep 1: B <- f(A) ====================
    # src = %rdx (A), dst = %rcx (B)
    movq    %rsi, %rax
    subq    $2, %rax            # %rax = m = n-2 (number of updates)
    movq    %rax, %r9
    shrq    $2, %r9             # %r9  = number of full 4-lane vectors
    movq    %rdx, %r10          # %r10 -> src[i-1] (starts at A+0)
    leaq    8(%rcx), %r11       # %r11 -> dst[i]   (starts at B+1)

    movq    %r9, %r8
    testq   %r8, %r8
    jz      1f
0:
    vmovupd (%r10), %ymm0       # A[i-1 .. i+2]
    vmovupd 8(%r10), %ymm1      # A[i   .. i+3]
    vmovupd 16(%r10), %ymm2     # A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)       # B[i .. i+3]  (full vector, i+3 <= n-2)
    addq    $32, %r10
    addq    $32, %r11
    decq    %r8
    jnz     0b
1:
    # scalar tail: remaining (m & 3) elements, indices i = 4v+1 .. n-2
    movq    %rax, %r8
    andq    $3, %r8
    testq   %r8, %r8
    jz      2f
0:
    vmovsd  (%r10), %xmm0       # A[i-1]
    vmovsd  8(%r10), %xmm1      # A[i]
    vmovsd  16(%r10), %xmm2     # A[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)       # B[i]
    addq    $8, %r10
    addq    $8, %r11
    decq    %r8
    jnz     0b
2:
    xchgq   %rdx, %rcx          # now src = B, dst = A

    # ==================== sweep 2: A <- f(B) ====================
    movq    %rsi, %rax
    subq    $2, %rax            # %rax = m = n-2
    movq    %rax, %r9
    shrq    $2, %r9
    movq    %rdx, %r10          # %r10 -> src[i-1] (starts at B+0)
    leaq    8(%rcx), %r11       # %r11 -> dst[i]   (starts at A+1)

    movq    %r9, %r8
    testq   %r8, %r8
    jz      1f
0:
    vmovupd (%r10), %ymm0       # B[i-1 .. i+2]
    vmovupd 8(%r10), %ymm1      # B[i   .. i+3]
    vmovupd 16(%r10), %ymm2     # B[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)       # A[i .. i+3]
    addq    $32, %r10
    addq    $32, %r11
    decq    %r8
    jnz     0b
1:
    movq    %rax, %r8
    andq    $3, %r8
    testq   %r8, %r8
    jz      2f
0:
    vmovsd  (%r10), %xmm0       # B[i-1]
    vmovsd  8(%r10), %xmm1      # B[i]
    vmovsd  16(%r10), %xmm2     # B[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)       # A[i]
    addq    $8, %r10
    addq    $8, %r11
    decq    %r8
    jnz     0b
2:
    xchgq   %rdx, %rcx          # restore %rdx = A, %rcx = B

    decq    %rdi
    jnz     .Ltime_loop

    vzeroupper
    ret

.LCthree:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0

    .size   jacobi1d, .-jacobi1d
