# double nrm2(long n, const double *x)
# Computes sqrt(sum_{i=0}^{n-1} x[i]^2)
# GNU assembler, AT&T syntax, System V AMD64

    .text
    .globl  nrm2
    .type   nrm2, @function
    .p2align 4
nrm2:
    # rdi = n, rsi = x
    movq    %rdi, %rcx
    andq    $-4, %rcx               # rcx = number of doubles processed 4 at a time
    leaq    (%rsi,%rcx,8), %r8      # r8 = end of the vectorized portion
    andq    $3, %rdi                # rdi = tail count (0..3)
    leaq    (%rsi,%rdi,8), %r9      # r9 = end of the tail

    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 4-wide accumulator
    # also zero upper half of xmm via ymm zeroing above

    cmpq    %rsi, %r8
    je      .Ltail

.Lvloop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1     # square 4 doubles
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $32, %rsi
    cmpq    %r8, %rsi
    jb      .Lvloop

    # Horizontal reduction of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail:
    cmpq    %rsi, %r9
    je      .Ldone

.Ltloop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1     # square one double
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    cmpq    %r9, %rsi
    jb      .Ltloop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0     # sqrt of the sum
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
