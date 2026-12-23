    .text
    .p2align 4
    .globl  dot
    .type   dot, @function

# double dot(long n, const double *x, const double *y)
# System V AMD64: n -> rdi, x -> rsi, y -> rdx, return -> xmm0
#
# Accumulates 4 doubles per iteration with AVX (256-bit), then
# handles the remaining (n % 4) elements one at a time.

dot:
    vxorpd      %xmm0, %xmm0, %xmm0     # scalar accumulator / final result
    movq        %rdi, %rax
    andq        $3, %rax                # rax = n % 4  (tail element count)
    movq        %rdi, %r9
    subq        %rax, %r9               # r9 = n - (n % 4), multiple of 4
    vxorpd      %ymm4, %ymm4, %ymm4     # vector accumulator (zeroed)

    testq       %r9, %r9
    je          .Ltail

.Lloop:
    vmovupd     (%rsi), %ymm1           # x[i..i+3]
    vmovupd     (%rdx), %ymm2           # y[i..i+3]
    vmulpd      %ymm2, %ymm1, %ymm1     # x[i..i+3] * y[i..i+3]
    vaddpd      %ymm1, %ymm4, %ymm4     # accumulate
    addq        $32, %rsi
    addq        $32, %rdx
    subq        $4, %r9
    jne         .Lloop

    # horizontal reduction of ymm4 into xmm4
    vextractf128 $1, %ymm4, %xmm1        # xmm1 = [p2, p3]
    vaddpd      %xmm1, %xmm4, %xmm4     # xmm4 = [p0+p2, p1+p3]

.Ltail:
    testq       %rax, %rax
    je          .Lfin
.Ltailloop:
    vmovsd      (%rsi), %xmm1           # x[i]
    vmulsd      (%rdx), %xmm1, %xmm1    # x[i] * y[i]
    vaddsd      %xmm1, %xmm0, %xmm0     # accumulate
    addq        $8, %rsi
    addq        $8, %rdx
    decq        %rax
    jne         .Ltailloop

.Lfin:
    vhaddpd     %xmm4, %xmm4, %xmm4     # total sum in low 64 bits
    vaddsd      %xmm4, %xmm0, %xmm0     # add vector part to scalar part
    vzeroupper
    ret

    .size   dot, .-dot
