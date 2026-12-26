    .text
    .globl nrm2
    .type nrm2, @function
# double nrm2(long n, const double *x)
# rdi = n, rsi = x, result in xmm0
nrm2:
    vpxor       %ymm0, %ymm0, %ymm0     # vector accumulator of squares
    movq        %rdi, %rax
    andq        $-4, %rax               # rax = n & -4 (multiple of 4)
    xorq        %rcx, %rcx              # i = 0

.Lvector_loop:
    cmpq        %rax, %rcx
    jae         .Lreduce
    vmovupd     (%rsi,%rcx,8), %ymm1    # load x[i..i+3]
    vmulpd      %ymm1, %ymm1, %ymm1     # squares
    vaddpd      %ymm1, %ymm0, %ymm0     # accumulate
    addq        $4, %rcx
    jmp         .Lvector_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1        # hi 128 bits
    vaddpd      %xmm1, %xmm0, %xmm0     # combine lanes 0-3
    vpermilpd   $1, %xmm0, %xmm1        # swap lanes 0 and 1
    vaddsd      %xmm1, %xmm0, %xmm0     # scalar sum of all four lanes

.Lscalar_loop:
    cmpq        %rdi, %rcx
    jae         .Ldone
    vmovsd      (%rsi,%rcx,8), %xmm1
    vmulsd      %xmm1, %xmm1, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0
    incq        %rcx
    jmp         .Lscalar_loop

.Ldone:
    vsqrtsd     %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
    .size nrm2, .-nrm2
