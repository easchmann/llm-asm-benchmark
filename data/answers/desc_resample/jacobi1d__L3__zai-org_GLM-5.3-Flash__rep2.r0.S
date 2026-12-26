# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# Performs tsteps Jacobi relaxation sweeps over the interior elements
# [1 .. n-2] of a 1-D double array with fixed boundary values.
# Each timestep:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2
#
# GNU assembler, AT&T syntax, System V AMD64 ABI, Linux.
# Uses AVX (256-bit) instructions only - no AVX-512.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

# ---------------------------------------------------------------------------
# MACRO: DO_PASS src, dst
#   One full pass: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3
#   for all interior i in [1 .. n-2].
#
#   Register inputs (set up by caller):
#     %rsi = n
#     \src = pointer to source array
#     \dst = pointer to destination array
#     %ymm15 broadcasts the constant 1/3
#
#   Clobbers: %rax, %r8, %r9, %ymm0..%ymm5
#   Strategy:
#     - 8-wide unrolled vector loop (2 x 256-bit vectors) while i+7 <= n-2
#     - 4-wide vector loop while i+3 <= n-2
#     - scalar loop for the remaining 0..3 elements
# ---------------------------------------------------------------------------
.macro DO_PASS src, dst
    mov     $1, %r8                     # i = 1 (first interior element)
    lea     -2(%rsi), %r9               # r9 = n-2 (last interior element)

    # ---- 8-wide block loop: handles i .. i+7, need i+7 <= n-2 ----
    lea     -9(%rsi), %rax              # limit: i <= n-9
.Lblk8_\@:
    cmp     %rax, %r8
    jg      .Lchk4_\@
    # first group of 4 outputs: i .. i+3
    #   lane k of ymm0/ymm1/ymm2 = src[i-1+k] / src[i+k] / src[i+1+k]
    vmovupd -8(\src,%r8,8), %ymm0
    vmovupd (\src,%r8,8), %ymm1
    vmovupd 8(\src,%r8,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (\dst,%r8,8)
    # second group of 4 outputs: i+4 .. i+7
    vmovupd 32(\src,%r8,8), %ymm3
    vmovupd 40(\src,%r8,8), %ymm4
    vmovupd 48(\src,%r8,8), %ymm5
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm5, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, 32(\dst,%r8,8)
    add     $8, %r8
    jmp     .Lblk8_\@

    # ---- 4-wide vector loop: handles i .. i+3, need i+3 <= n-2 ----
.Lchk4_\@:
    lea     -5(%rsi), %rax              # limit: i <= n-5
.Lblk4_\@:
    cmp     %rax, %r8
    jg      .Ltail_\@
    vmovupd -8(\src,%r8,8), %ymm0
    vmovupd (\src,%r8,8), %ymm1
    vmovupd 8(\src,%r8,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (\dst,%r8,8)
    add     $4, %r8
    jmp     .Lblk4_\@

    # ---- scalar tail: remaining elements (at most 3) ----
.Ltail_\@:
    cmp     %r9, %r8
    jg      .Ldone_\@
    vmovsd  -8(\src,%r8,8), %xmm0
    vaddsd  (\src,%r8,8), %xmm0, %xmm0
    vaddsd  8(\src,%r8,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (\dst,%r8,8)
    inc     %r8
    jmp     .Ltail_\@
.Ldone_\@:
.endm

# ---------------------------------------------------------------------------
# ENTRY POINT
#   %rdi = tsteps  (>= 1)
#   %rsi = n       (>= 3)
#   %rdx = A       (double[n])
#   %rcx = B       (double[n])
# ---------------------------------------------------------------------------
jacobi1d:
    # xmm15 <- 1/3 (IEEE-754 double 0x3FD5555555555555), broadcast to ymm15
    movabs  $0x3FD5555555555555, %rax
    vmovq   %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15

    mov     %rdi, %r10                  # timestep counter

.Ltime_loop:
    DO_PASS %rdx, %rcx                  # B[i] = (A[i-1]+A[i]+A[i+1]) / 3
    DO_PASS %rcx, %rdx                  # A[i] = (B[i-1]+B[i]+B[i+1]) / 3
    dec     %r10
    jne     .Ltime_loop

    ret
    .size   jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
