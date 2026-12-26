# double nrm2(long n, const double *x)
# Computes sqrt(sum_{i=0}^{n-1} x[i]^2)
# GNU assembler, AT&T syntax, System V AMD64

    .text
    .globl  nrm2
    .type   nrm2, @function
    .p2align 4
nrm2:
    # rdi = n, rsi = x
    movq    %rdi, %rax              # rax = n (saved)
    movq    %rdi, %rcx
    andq    $-4, %rcx               # rcx = count of doubles handled 4 at a time
    leaq    (%rsi,%rcx,8), %r8      # r8 = end of the vectorized portion
    leaq    (%rsi,%rax,8), %r9      # r9 = end of the whole array (tail end)

    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 4-wide accumulator

    cmpq    %rsi, %r8
    je      .Ltail

.Lvloop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1     # square 4 doubles
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $32, %rsi
    cmpq    %r8, %rsi
    jb      .Lvloop

.Ltail:
    # tail elements are at rsi .. r9-1 (up to 3 doubles)
    cmpq    %rsi, %r9
    je      .Lreduce

.Ltloop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1     # square one double
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    cmpq    %r9, %rsi
    jb      .Ltloop

.Lreduce:
    # Horizontal reduction: ymm0 lanes = (x0,x1,x2,x3)
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = (x2, x3)
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = (x0+x2, x1+x3)
    vpermilpd $1, %xmm0, %xmm1      # xmm1 = (x1+x3, ...)
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 = total sum

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0     # sqrt of the sum
    vzeroupper
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
