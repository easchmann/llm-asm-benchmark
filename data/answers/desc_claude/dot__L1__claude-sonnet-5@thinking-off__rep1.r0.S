# double dot(long n, const double *x, const double *y)
# rdi = n, rsi = x, rdx = y
# returns xmm0

    .globl dot
    .text
dot:
    vxorpd  %ymm0, %ymm0, %ymm0      # accumulator 0
    vxorpd  %ymm1, %ymm1, %ymm1      # accumulator 1
    xorq    %rcx, %rcx               # index

    movq    %rdi, %rax
    shrq    $3, %rax                 # number of 8-element blocks
    testq   %rax, %rax
    jz      .Ltail_setup

.Lloop8:
    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd 32(%rsi,%rcx,8), %ymm3
    vmovupd (%rdx,%rcx,8), %ymm4
    vmovupd 32(%rdx,%rcx,8), %ymm5

    vfmadd231pd %ymm4, %ymm2, %ymm0
    vfmadd231pd %ymm5, %ymm3, %ymm1

    addq    $8, %rcx
    decq    %rax
    jnz     .Lloop8

.Ltail_setup:
    vaddpd  %ymm1, %ymm0, %ymm0      # combine ymm0+ymm1 -> ymm0

    # horizontal reduce ymm0 (4 doubles) into scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm2
    vmovsd  (%rdx,%rcx,8), %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm0
    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
