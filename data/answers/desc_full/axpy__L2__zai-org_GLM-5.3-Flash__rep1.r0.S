# void axpy(long n, double a, const double *x, double *y)
# y[i] = a*x[i] + y[i], i = 0..n-1
#
# System V AMD64 registers:  rdi = n, xmm0 = a, rsi = x, rdx = y
# Assembler: GNU as, AT&T syntax, x86-64 Linux
# Instruction set used: AVX/AVX2 (vbroadcastsd, vzeroupper), no AVX-512, no calls.

    .text
    .globl axpy
    .p2align 4

axpy:
    # Broadcast the scalar multiplier into every lane of ymm15.
    # (AVX2: vbroadcastsd ymm, xmm)
    vbroadcastsd    ymm15, xmm0

    # ---- Main loop: 8 doubles per iteration with 256-bit AVX ----
.Lmain_loop:
    cmp     rdi, 8
    jl      .Lrem

    vmulpd  ymm0, ymm15, [rsi]          # a * x[0..3]
    vmulpd  ymm1, ymm15, [rsi+32]       # a * x[4..7]
    vaddpd  ymm0, ymm0, [rdx]           # + y[0..3]
    vaddpd  ymm1, ymm1, [rdx+32]        # + y[4..7]
    vmovups [rdx], ymm0
    vmovups [rdx+32], ymm1

    add     rsi, 64
    add     rdx, 64
    sub     rdi, 8
    jmp     .Lmain_loop

    # ---- Remainder: fewer than 8 elements ----
.Lrem:
    cmp     rdi, 4
    jl      .Lscalar

    # 4 doubles with 128-bit AVX
    vmulpd  xmm0, xmm15, [rsi]
    vmulpd  xmm1, xmm15, [rsi+16]
    vaddpd  xmm0, xmm0, [rdx]
    vaddpd  xmm1, xmm1, [rdx+16]
    vmovups [rdx], xmm0
    vmovups [rdx+16], xmm1
    add     rsi, 32
    add     rdx, 32
    sub     rdi, 4

    # 1..3 doubles, one at a time
.Lscalar:
    test    rdi, rdi
    jz      .Ldone
.Lscalar_loop:
    vmulsd  xmm1, xmm0, [rsi]
    vaddsd  xmm1, xmm1, [rdx]
    vmovsd  [rdx], xmm1
    add     rsi, 8
    add     rdx, 8
    sub     rdi, 1
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .section .note.GNU-stack, "", @progbits
