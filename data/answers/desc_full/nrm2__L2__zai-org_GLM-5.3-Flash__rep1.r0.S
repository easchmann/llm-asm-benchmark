    .text
    .globl nrm2
    .type   nrm2, @function

# double nrm2(long n, const double *x)
# rdi = n (at least 1), rsi = x
# returns sqrt(sum x[i]^2) in xmm0

nrm2:
    # zero the vector accumulator (zeroing a 128-bit reg zeroes the full ymm)
    vpxor   %xmm0, %xmm0, %xmm0

    movq    %rdi, %rax              # rax = remaining count

    cmp     $4, %rax
    jb      .Ltail

.Lloop:
    vmovupd (%rsi), %ymm1           # load 4 doubles
    vmulpd  %ymm1, %ymm1, %ymm1     # square
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    add     $32, %rsi
    sub     $4, %rax
    cmp     $4, %rax
    jae     .Lloop

.Ltail:                             # 0 <= rax < 4 remaining elements
    test    $2, %rax
    jz      .Lone
    vmovupd (%rsi), %xmm1           # load 2 doubles
    vmulpd  %xmm1, %xmm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    add     $16, %rsi

.Lone:
    test    $1, %rax
    jz      .Lreduce
    vmovsd  (%rsi), %xmm1           # load 1 double
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lreduce:
    # horizontal sum of ymm0 (4 lanes)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # low 64: a0+a2, high 64: a1+a3
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # full sum in low 64 bits

    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
