# jacobi1d.S
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64 arguments:
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each time step performs two ordered sweeps:
#   sweep 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i = 1 .. n-2
#   sweep 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i = 1 .. n-2
# Boundary elements [0] and [n-1] of both arrays are never written.
#
# Register use:
#   rdx = A (fixed)          rcx = B (fixed)          rsi = n (fixed)
#   rdi = 32*floor((n-2)/4), byte length of the 4-wide vector region
#   r8  = time-step countdown
#   r9  = source walking pointer (starts at src+8)
#   r10 = destination walking pointer (starts at dst+8)
#   rax = vector-region end pointer (exclusive), rebuilt per sweep
#   r11 = scalar-tail end pointer (exclusive) = &src[n-1]
#   ymm3 = broadcast 3.0 (xmm3 low lane = 3.0 for the scalar tail)
#
# No callee-saved register is touched, no stack frame is used, and the
# function is a leaf.  A true divide by the exactly representable 3.0 is
# used, and the additions keep the C left-to-right association, so the
# results are bit-identical to the reference code.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

# One full interior sweep: read from \src, write to \dst.
.macro SWEEP src, dst
    leaq    8(\src), %r9              # r9  = &src[1]
    leaq    8(\dst), %r10             # r10 = &dst[1]
    leaq    8(\src,%rdi), %rax        # rax = one past last vector block start
    leaq    -8(\src,%rsi,8), %r11     # r11 = &src[n-1] (scalar end, exclusive)

    cmpq    %rax, %r9
    jae     .Ltail\@                  # zero full vector blocks remain
.Lvec\@:                              # each iteration handles 4 consecutive i
    vmovupd -8(%r9), %ymm0            # left   = src[i-1 .. i+2]
    vmovupd (%r9), %ymm1              # center = src[i   .. i+3]
    vmovupd 8(%r9), %ymm2             # right  = src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0       # left + center          (C order)
    vaddpd  %ymm2, %ymm0, %ymm0       # (left + center) + right
    vdivpd  %ymm3, %ymm0, %ymm0       # sum / 3.0
    vmovupd %ymm0, (%r10)             # dst[i .. i+3]
    addq    $32, %r9
    addq    $32, %r10
    cmpq    %rax, %r9
    jb      .Lvec\@

.Ltail\@:                             # remaining (n-2) mod 4 elements
    cmpq    %r11, %r9
    jae     .Ldone\@
.Lscalar\@:
    vmovsd  -8(%r9), %xmm0            # src[i-1]
    vaddsd  (%r9), %xmm0, %xmm0       # + src[i]
    vaddsd  8(%r9), %xmm0, %xmm0      # + src[i+1]
    vdivsd  %xmm3, %xmm0, %xmm0       # / 3.0
    vmovsd  %xmm0, (%r10)             # dst[i]
    addq    $8, %r9
    addq    $8, %r10
    cmpq    %r11, %r9
    jb      .Lscalar\@
.Ldone\@:
.endm

jacobi1d:
    movq    %rdi, %r8                 # r8 = tsteps (>= 1)
    leaq    -2(%rsi), %rdi
    shrq    $2, %rdi                  # q = (n-2) >> 2
    shlq    $5, %rdi                  # rdi = 32*q
    vbroadcastsd .LC3(%rip), %ymm3    # all four lanes = 3.0

.Ltime:                               # bottom-tested: tsteps >= 1
    SWEEP   %rdx, %rcx                # B <- stencil(A)
    SWEEP   %rcx, %rdx                # A <- stencil(B)
    decq    %r8
    jnz     .Ltime

    vzeroupper
    ret

    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
