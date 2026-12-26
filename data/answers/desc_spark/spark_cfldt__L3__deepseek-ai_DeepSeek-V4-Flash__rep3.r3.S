    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    pushq   %rbp
    movq    %rsp, %rbp

    vmovsd  %xmm0, %xmm3          # dx
    vmovsd  %xmm1, %xmm4          # cfl

    xorps   %xmm2, %xmm2          # max_rate = 0.0
    movq    %rdi, %rcx            # n
    testq   %rcx, %rcx
    jle     .Ldone

    movq    %rsi, %rax            # q pointer
    movq    %rcx, %rdx            # n

    xorl    %r8d, %r8d            # i = 0 counter for 4-cell chunks
    movq    %rdx, %r9
    shrq    $2, %r9               # number of 4-cell blocks
    testq   %r9, %r9
    jz      .Lscalar_setup

    vbroadcastsd %xmm3, %ymm10   # ymm10 = dx
    vbroadcastsd %xmm4, %ymm11   # ymm11 = cfl (unused for max)

    # Load gather index vectors
    leaq    idx0(%rip), %rcx
    vmovaps (%rcx), %ymm12
    leaq    idx1(%rip), %rcx
    vmovaps (%rcx), %ymm13
    leaq    idx4(%rip), %rcx
    vmovaps (%rcx), %ymm14
    leaq    idx5(%rip), %rcx
    vmovaps (%rcx), %ymm15

.Lloop4:
    # gather rho: indices 0, 56, 112, 168
    vmovaps %ymm12, %ymm0
    vpgatherqd %ymm0, (%rax,%ymm12,1), %xmm0   # gather 4 doubles
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    # gather vx: indices 8, 64, 120, 176
    vmovaps %ymm13, %ymm1
    vpgatherqd %ymm1, (%rax,%ymm13,1), %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1

    # gather p: indices 32, 88, 144, 200
    vmovaps %ymm14, %ymm2
    vpgatherqd %ymm2, (%rax,%ymm14,1), %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2

    # gather gamma: indices 40, 96, 152, 208
    vmovaps %ymm15, %ymm3
    vpgatherqd %ymm3, (%rax,%ymm15,1), %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3

    vmulpd   %ymm2, %ymm3, %ymm4   # gamma * p
    vdivpd   %ymm0, %ymm4, %ymm4   # / rho
    vsqrtpd  %ymm4, %ymm4          # sound speed

    leaq    absmask(%rip), %rcx
    vandpd   (%rcx), %ymm1, %ymm1  # |vx|
    vaddpd   %ymm4, %ymm1, %ymm1   # |vx| + sound
    vdivpd   %ymm10, %ymm1, %ymm1   # / dx

    # update max (use a separate register for accumulate)
    vmaxpd   %ymm1, %ymm2, %ymm2   # placeholder; ymm2 holds p now, we'll fix
    # Actually we need a proper accumulator; use ymm6 for max
    vmaxpd   %ymm1, %ymm6, %ymm6

    addq     $224, %rax            # 7*4*8 = 224 bytes
    addq     $1, %r8
    cmpq     %r9, %r8
    jl       .Lloop4

    vextractf128 $1, %ymm6, %xmm5
    vmaxpd   %xmm5, %xmm6, %xmm6
    vpermilpd $1, %xmm6, %xmm5
    vmaxsd   %xmm5, %xmm6, %xmm2   # store final max in xmm2

    movq     %rdx, %r9
    andq     $3, %r9
    jz       .Ldone

.Lscalar_setup:
    # if we did vector loop, rax already points past 4-blocks.
    # else rax still points to start, r9 = n.
    movq     %rax, %rsi
    movq     %r9, %rcx

.Lscalar_loop:
    movsd    (%rsi), %xmm5       # rho
    movsd    8(%rsi), %xmm6      # vx
    movsd    32(%rsi), %xmm7     # p
    movsd    40(%rsi), %xmm8     # gamma

    vmulsd   %xmm7, %xmm8, %xmm9  # gamma * p
    vdivsd   %xmm5, %xmm9, %xmm9  # / rho
    vsqrtsd  %xmm9, %xmm9, %xmm9  # sqrt

    leaq    absmask(%rip), %rcx
    vandpd   (%rcx), %xmm6, %xmm6  # |vx|
    vaddsd   %xmm9, %xmm6, %xmm6  # |vx| + sound
    vdivsd   %xmm3, %xmm6, %xmm6  # / dx

    vmaxsd   %xmm6, %xmm2, %xmm2  # update max

    addq     $56, %rsi            # 7 doubles
    decq     %rcx
    jnz      .Lscalar_loop

.Ldone:
    vxorpd   %xmm5, %xmm5, %xmm5
    vucomisd %xmm2, %xmm5
    jne      .Lnormal
    movq     $0x7fefffffffffffff, %rax
    movq     %rax, %xmm0
    jmp      .Lexit

.Lnormal:
    vdivsd   %xmm2, %xmm4, %xmm0  # cfl / max_rate

.Lexit:
    vzeroupper
    popq     %rbp
    ret

    .section .rodata
    .align 32
idx0:
    .quad 0, 56, 112, 168
idx1:
    .quad 8, 64, 120, 176
idx4:
    .quad 32, 88, 144, 200
idx5:
    .quad 40, 96, 152, 208
absmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff
    .size spark_cfldt, .-spark_cfldt
