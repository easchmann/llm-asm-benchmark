# double nrm2(long n, const double *x)
# System V AMD64, GNU assembler, AT&T syntax.
# n in %rdi, x in %rsi, result returned in %xmm0.

    .text
    .globl nrm2
    .type   nrm2, @function
nrm2:
    # %rax = n & -4  (count of elements processed in the vector loop)
    movq    %rdi, %rax
    andq    $-4, %rax

    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator of squares

    # ---- vector loop: 4 doubles per iteration ----
    xorl    %ecx, %ecx              # i = 0
.Lvec:
    cmpq    %rax, %rcx
    jae     .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1    # x[i..i+3]
    vmulpd  %ymm1, %ymm1, %ymm1     # square each element
    vaddpd  %ymm0, %ymm0, %ymm1     # hmm, accumulate into %ymm0
    addq    $4, %rcx
    jmp     .Lvec

    # ---- reduce the 4 lanes of %ymm0 into the low lane of %xmm0 ----
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   # upper two lanes
    vaddpd  %xmm1, %xmm0, %xmm0     # %xmm0 = { s0+s2, s1+s3 }
    vmovhlps %xmm0, %xmm1, %xmm1    # %xmm1 low lane = s1+s3
    vaddsd  %xmm1, %xmm0, %xmm0     # %xmm0 = total sum of squares

    # ---- scalar loop for the tail (n % 4 elements) ----
.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1    # x[i]
    vmulsd  %xmm1, %xmm1, %xmm1     # square it
    vaddsd  %xmm1, %xmm0, %xmm0     # accumulate
    incq    %rcx
    jmp     .Ltail

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0     # sqrt of the sum of squares
    vzeroupper
    ret
    .size   nrm2, .-nrm2
