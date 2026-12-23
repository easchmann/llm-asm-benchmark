.text
.globl nrm2
.type nrm2, @function
.p2align 4
nrm2:
    .cfi_startproc
    /* rdi = n, rsi = x */
    vxorpd   %ymm0, %ymm0, %ymm0          # vector accumulator = 0
    mov      %rdi, %rax
    and      $~3, %rax                    # rax = n & -4 (number of elements processed in vector loop)
    test     %rax, %rax
    jz       .Lscalar                     # if n < 4, skip vector loop

    xor      %rcx, %rcx                   # i = 0
.Lvector:
    vmovupd  (%rsi,%rcx,8), %ymm1         # load 4 doubles (unaligned)
    vmulpd   %ymm1, %ymm1, %ymm1          # square
    vaddpd   %ymm1, %ymm0, %ymm0          # accumulate
    add      $4, %rcx
    cmp      %rax, %rcx
    jne      .Lvector

    /* Reduce ymm0 to xmm0 without vhaddpd */
    vextractf128 $1, %ymm0, %xmm1         # high 128 bits -> xmm1
    vaddpd   %xmm1, %xmm0, %xmm0          # add high to low (now two doubles in xmm0)
    vunpckhpd %xmm0, %xmm0, %xmm1         # xmm1 = [xmm0[1], xmm0[1]]
    vaddsd   %xmm1, %xmm0, %xmm0          # xmm0[0] += xmm0[1]

.Lscalar:
    cmp      %rdi, %rcx
    jge      .Lsqrt
.Lscalar_loop:
    vmovsd   (%rsi,%rcx,8), %xmm1         # load scalar
    vmulsd   %xmm1, %xmm1, %xmm1          # square
    vaddsd   %xmm1, %xmm0, %xmm0          # accumulate
    inc      %rcx
    cmp      %rdi, %rcx
    jne      .Lscalar_loop

.Lsqrt:
    vsqrtsd  %xmm0, %xmm0, %xmm0          # sqrt of low 64 bits
    vzeroupper
    ret
    .cfi_endproc
.size nrm2, .-nrm2
