# jacobi1d: 1D Jacobi stencil with two array updates per time step.
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
#   repeat tsteps times:
#       for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
#       for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
#
# Elements 0 and n-1 of both arrays are left untouched (fixed boundaries).
# Neither array is modified while it is being read in a pass, so each pass
# is freely vectorizable (no loop-carried dependencies within a pass).
#
# Strategy per pass:
#   - vector body: 4 doubles per iteration for indices i where the whole
#     4-lane block dst[i..i+3] lies inside [1, n-2]  (i.e. i <= n-5)
#   - scalar tail: up to 3 remaining indices up to n-2 (also covers small n)
#
# Requires AVX (256-bit integer-free FP ops only), AT&T syntax, SysV ABI.

    .text

# PASS src, dst
#   for i = 1 .. n-2: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3
#
#  Preserved across the macro: %rdi (tsteps counter), %rsi (n),
#   %ymm3 / %xmm4 (constant 3.0).
#  Clobbered: %rax, %r9, %r10, %r11, %xmm0-%xmm2.
.macro PASS src, dst
    # r10 = &dst[i] with i = 1 ; r11 = &src[i-1] = src base
    lea     8(\dst), %r10
    mov     \src, %r11
    # r9 = dst + 8*n - 32 = &dst[n-4] : loop while (&dst[i]) < r9  <=>  i <= n-5
    lea     (\dst,%rsi,8), %r9
    sub     $32, %r9
.Lvec\@:
    cmp     %r9, %r10
    jae     .Ltail\@            # no full 4-lane block left
    vmovupd (%r11), %ymm0       # src[i-1 .. i+2]
    vmovupd 8(%r11), %ymm1      # src[i   .. i+3]
    vmovupd 16(%r11), %ymm2     # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0 # (src[i-1] + src[i])
    vaddpd  %ymm2, %ymm0, %ymm0 # (+ src[i+1])
    vdivpd  %ymm3, %ymm0, %ymm0 # / 3   (correctly rounded, like scalar division)
    vmovupd %ymm0, (%r10)       # dst[i .. i+3]
    add     $32, %r10
    add     $32, %r11
    jmp     .Lvec\@
.Ltail\@:
    # recover scalar index i from the destination pointer
    mov     %r10, %rax
    sub     \dst, %rax
    sar     $3, %rax            # rax = i (>= 1)
    lea     -1(%rsi), %r9       # r9 = n-1 (exclusive upper bound)
.Lscal\@:
    cmp     %r9, %rax
    jge     .Ldone\@            # i > n-2 -> pass finished
    vmovsd  (%r11), %xmm0       # src[i-1]
    vaddsd  8(%r11), %xmm0, %xmm0   # + src[i]
    vaddsd  16(%r11), %xmm0, %xmm0  # + src[i+1]
    vdivsd  %xmm4, %xmm0, %xmm0     # / 3
    vmovsd  %xmm0, (%r10)       # dst[i]
    add     $8, %r10
    add     $8, %r11
    inc     %rax
    jmp     .Lscal\@
.Ldone\@:
.endm

    .globl  jacobi1d
    .type   jacobi1d, @function
    .p2align 4
jacobi1d:
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    # build the constant 3.0 on the stack and broadcast it
    mov     $0x4008000000000000, %r8    # 3.0 (double)
    pushq   %r8
    pushq   %r8
    vbroadcastsd (%rsp), %ymm3          # ymm3 = {3.0 x4}  (memory form: AVX1)
    vmovsd  (%rsp), %xmm4               # xmm4 = 3.0 (upper bits zeroed)
    add     $16, %rsp

.Ltime:
    PASS    %rdx, %rcx                  # B[1 .. n-2] <- stencil of A
    PASS    %rcx, %rdx                  # A[1 .. n-2] <- stencil of B
    dec     %rdi
    jnz     .Ltime

    vzeroupper
    ret

    .size   jacobi1d, .-jacobi1d
