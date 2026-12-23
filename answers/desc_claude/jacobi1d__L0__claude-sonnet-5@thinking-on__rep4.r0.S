# jacobi1d - x86-64 AVX/AVX2 implementation
# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

    .section .rodata
    .align 8
.Lconst3:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function

# Macro performing one sweep:
#   dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0   for i = 1 .. n-2
# src pointer passed in \src, dst pointer passed in \dst (registers rdx/rcx).
# %rsi must hold n. %ymm4 (and its low xmm4 half) must hold {3.0,3.0,3.0,3.0}.
.macro STENCIL_PASS src, dst
    movq    \src, %r8          # r8 = src base pointer
    movq    \dst, %r9          # r9 = dst base pointer
    movq    %rsi, %r10         # r10 = n
    subq    $2, %r10           # r10 = count = n - 2
    movq    $1, %r11           # r11 = i, starts at 1

.Lvec_\@:
    cmpq    $4, %r10
    jl      .Lscalar_\@

    vmovupd -8(%r8,%r11,8), %ymm0   # src[i-1 .. i+2]
    vmovupd  (%r8,%r11,8), %ymm1    # src[i   .. i+3]
    vmovupd  8(%r8,%r11,8), %ymm2   # src[i+1 .. i+4]

    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vdivpd  %ymm4, %ymm3, %ymm3

    vmovupd %ymm3, (%r9,%r11,8)

    addq    $4, %r11
    subq    $4, %r10
    jmp     .Lvec_\@

.Lscalar_\@:
    testq   %r10, %r10
    jz      .Ldone_\@

.Lscalarloop_\@:
    vmovsd  -8(%r8,%r11,8), %xmm0
    vaddsd   (%r8,%r11,8), %xmm0, %xmm0
    vaddsd   8(%r8,%r11,8), %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%r11,8)

    incq    %r11
    decq    %r10
    jnz     .Lscalarloop_\@

.Ldone_\@:
.endm

jacobi1d:
    testq   %rdi, %rdi
    jle     .Lexit

    vbroadcastsd .Lconst3(%rip), %ymm4   # ymm4 = {3,3,3,3}; xmm4 low = 3.0

.Ltloop:
    STENCIL_PASS %rdx, %rcx     # B = f(A)
    STENCIL_PASS %rcx, %rdx     # A = f(B)

    decq    %rdi
    jnz     .Ltloop

.Lexit:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
