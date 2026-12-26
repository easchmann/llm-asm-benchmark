    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
#   %rdi = tsteps        (outer-loop countdown)
#   %rsi = n             (prologue only)
#   %rdx = A             (never modified)
#   %rcx = B             (never modified)
#   %rax = i (element index)
#   %r10 = vec_last = n - 5   (signed; greatest start index of a 4-wide step)
#   %r11 = int_last = n - 2   (last interior index)
#   %ymm5 = 3.0 broadcast (ymm5 / xmm5 used for vector and scalar divides)
#
# One stencil sweep: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3, i = 1..n-2.
# The summation order matches C left-to-right evaluation, and a true
# division by 3.0 is used so results are bit-identical to strict C code.
# All addressing is unaligned; all index arithmetic is 64-bit; all
# comparisons against the (possibly negative) limits are signed.

.macro SWEEP src, dst
    movq    $1, %rax                    # i = 1
    cmpq    %r10, %rax
    jg      2f                          # no full 4-wide block if 1 > n-5
    .p2align 4
1:                                      # vector body: 4 doubles per step
    vmovupd -8(\src,%rax,8), %ymm0      # src[i-1 .. i+2]
    vmovupd 8(\src,%rax,8), %ymm2       # src[i+1 .. i+4]
    vaddpd  (\src,%rax,8), %ymm0, %ymm0 # left + center
    vaddpd  %ymm2, %ymm0, %ymm0         # + right
    vdivpd  %ymm5, %ymm0, %ymm0         # / 3.0
    vmovupd %ymm0, (\dst,%rax,8)        # dst[i .. i+3]
    addq    $4, %rax
    cmpq    %r10, %rax
    jle     1b                          # while i <= n-5
2:                                      # scalar tail: 0..3 elements
    cmpq    %r11, %rax
    jg      4f                          # top-tested: count may be 0
3:
    vmovsd  -8(\src,%rax,8), %xmm0
    vaddsd  (\src,%rax,8), %xmm0, %xmm0
    vaddsd  8(\src,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (\dst,%rax,8)
    addq    $1, %rax
    cmpq    %r11, %rax
    jle     3b                          # while i <= n-2
4:
.endm

jacobi1d:
    testq   %rdi, %rdi
    jle     .Lret                       # tsteps <= 0: harmless no-op
    leaq    -5(%rsi), %r10              # vec_last = n - 5
    leaq    -2(%rsi), %r11              # int_last = n - 2
    vbroadcastsd .LC3(%rip), %ymm5      # 3.0 in all four lanes
    .p2align 4
.Ltimestep:                             # do { ... } while (--tsteps != 0)
    SWEEP   %rdx, %rcx                  # B <- stencil(A)
    SWEEP   %rcx, %rdx                  # A <- stencil(B)
    subq    $1, %rdi
    jne     .Ltimestep
    vzeroupper
.Lret:
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
