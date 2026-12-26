# double dot(long n, const double *x, const double *y)
# System V AMD64: n -> rdi, x -> rsi, y -> rdx, return -> xmm0
# Uses AVX (256-bit) for the main loop, scalar DD path for the remainder.

    .text
    .globl  dot
    .type   dot, @function
dot:
    # acc = 0.0 (vector accumulator, 8-lane)
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rdi, %rax              # rax = remaining count

.Lvec_loop:
    cmpq    $8, %rax                # 8 doubles left?
    jl      .Lreduce
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1     # x[i..i+7] * y[i..i+7]
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $8, %rax
    jmp     .Lvec_loop

.Lreduce:
    # horizontal sum of the 8-lane accumulator -> xmm0 low double
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # lanes 0+2, 1+3
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # final pair

.Ltail:
    testq   %rax, %rax
    jz      .Ldone
.Ltail_loop:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulpd  %xmm2, %xmm1, %xmm1     # x[i] * y[i]
    vaddsd  %xmm1, %xmm0, %xmm0     # s += product
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rax
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   dot, .-dot
