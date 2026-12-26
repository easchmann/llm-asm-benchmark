    .text
    .globl nrm2
    .type nrm2, @function

# double nrm2(long n, const double *x)
# rdi = n, rsi = x, result in xmm0
# rcx = element index i, rax = n & -4
# ymm0 = vector accumulator, ymm1 = temp

nrm2:
    # rax = n & -4 (number of elements covered by vector loop)
    movq    %rdi, %rax
    andq    $-4, %rax

    # clear accumulator
    vpxor   %xmm0, %xmm0, %xmm0

    xorq    %rcx, %rcx

.Lvec_loop:
    cmpq    %rax, %rcx
    jae     .Lreduce

    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     .Lvec_loop

.Lreduce:
    # reduce 4 lanes: extract the high 128-bit half into an xmm register
    # (destination of vextractf128 must be xmm/m128), then fold it in
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # scalar tail: i from n & -4 to n-1
    movq    %rax, %rcx

.Lscalar_loop:
    cmpq    %rdi, %rcx
    jae     .Ldone

    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
