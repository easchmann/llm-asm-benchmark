# double dot(long n, const double *x, const double *y)
# System V AMD64: n in rdi, x in rsi, y in rdx, result in xmm0.
# Uses AVX (256-bit), no FMA, no AVX-512.

    .text
    .globl dot
    .type  dot, @function
dot:
    # ymm0 = vector accumulator (four partial sums in four 64-bit lanes)
    vxorps      %ymm0, %ymm0, %ymm0

    # rax = n & -4  (number of elements handled by the vector loop)
    mov         %rdi, %rax
    and         $-4, %rax

    # rcx = element index i
    xor         %ecx, %ecx

    # if i >= n&-4, skip the vector loop entirely (n < 4 case)
    cmp         %rax, %rcx
    jae         .Lreduce

.Lvec:
    # ymm1 = x[i..i+3]
    vmovupd     (%rsi,%rcx,8), %ymm1
    # ymm1 = x[i..i+3] * y[i..i+3]
    vmulpd      (%rdx,%rcx,8), %ymm1, %ymm1
    # accumulate
    vaddpd      %ymm1, %ymm0, %ymm0

    add         $4, %rcx
    cmp         %rax, %rcx
    jb          .Lvec

.Lreduce:
    # fold the four lanes down to a single scalar:
    #   xmm0 = {s0, s1} + {s2, s3} = {s0+s2, s1+s3}
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0
    #   horizontal add: xmm0 = {s0+s2+s1+s3, ...}; sum in low lane
    vhaddpd     %xmm0, %xmm0, %xmm0

    # scalar tail: handle the last (n mod 4) elements
    cmp         %rdi, %rcx
    jae         .Ldone
.Ltail:
    vmovsd      (%rsi,%rcx,8), %xmm2
    vmulsd      (%rdx,%rcx,8), %xmm2, %xmm2
    vaddsd      %xmm2, %xmm0, %xmm0

    inc         %rcx
    cmp         %rdi, %rcx
    jb          .Ltail

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot
