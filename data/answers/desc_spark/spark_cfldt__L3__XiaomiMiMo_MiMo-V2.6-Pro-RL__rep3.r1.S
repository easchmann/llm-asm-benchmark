    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
    .p2align 4
spark_cfldt:
    .cfi_startproc
    # SysV: rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2            # xmm2 = invdx = 1.0 / dx

    # build abs mask 0x7FFFFFFFFFFFFFFF in both 64-bit lanes
    pcmpeqd %xmm3, %xmm3            # all ones
    psrlq   $1, %xmm3               # clear sign bit of each lane

    pxor    %xmm7, %xmm7            # running max rate = (0, 0)
    cmpq    $2, %rdi
    jb      .Ltail

    .p2align 4
.Lloop2:
    # cell i at (%rsi), cell i+1 at 56(%rsi)
    movupd  (%rsi), %xmm4           # (rho_i, vx_i)
    movupd  56(%rsi), %xmm5         # (rho_i1, vx_i1)
    movapd  %xmm4, %xmm6
    unpcklpd %xmm5, %xmm6           # rho = (rho_i, rho_i1)
    unpckhpd %xmm5, %xmm4           # vx  = (vx_i, vx_i1)

    movupd  32(%rsi), %xmm5         # (p_i, gamma_i)
    movupd  88(%rsi), %xmm0         # (p_i1, gamma_i1)
    movapd  %xmm5, %xmm8
    unpcklpd %xmm0, %xmm8           # p     = (p_i, p_i1)
    unpckhpd %xmm0, %xmm5           # gamma = (gamma_i, gamma_i1)

    andpd   %xmm3, %xmm4            # |vx|
    mulpd   %xmm8, %xmm5            # gamma * p
    divpd   %xmm6, %xmm5            # gamma*p / rho
    sqrtpd  %xmm5, %xmm5            # sound speed
    addpd   %xmm4, %xmm5            # |vx| + cs
    mulpd   %xmm2, %xmm5            # * (1.0/dx)  -> rate
    maxpd   %xmm5, %xmm7

    addq    $112, %rsi              # 2 cells * 56 bytes
    subq    $2, %rdi
    cmpq    $2, %rdi
    jae     .Lloop2

.Ltail:
    testq   %rdi, %rdi
    jz      .Lreduce
    # one remaining cell
    movsd   (%rsi), %xmm4           # rho
    movsd   8(%rsi), %xmm6          # vx
    movsd   32(%rsi), %xmm5         # p
    movsd   40(%rsi), %xmm0         # gamma
    andpd   %xmm3, %xmm6            # |vx|
    mulsd   %xmm5, %xmm0            # gamma * p
    divsd   %xmm4, %xmm0            # gamma*p / rho
    sqrtsd  %xmm0, %xmm0            # sound speed
    addsd   %xmm6, %xmm0            # |vx| + cs
    mulsd   %xmm2, %xmm0            # * (1.0/dx)  -> rate
    maxsd   %xmm0, %xmm7

.Lreduce:
    movapd  %xmm7, %xmm6
    unpckhpd %xmm7, %xmm7
    maxsd   %xmm6, %xmm7            # xmm7[0] = max over both lanes

    pxor    %xmm5, %xmm5
    ucomisd %xmm5, %xmm7            # maxrate ? 0
    jp      .Lnonzero               # NaN -> do the division
    je      .Lzero                  # maxrate == 0 -> DBL_MAX
.Lnonzero:
    divsd   %xmm7, %xmm1            # cfl / maxrate
    movapd  %xmm1, %xmm0
    ret
.Lzero:
    movsd   .Ldbltmax(%rip), %xmm0
    ret
    .cfi_endproc
    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .p2align 3
.Ldbltmax:
    .quad   0x7FEFFFFFFFFFFFFF      # DBL_MAX
    .p2align 3
.Lone:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
