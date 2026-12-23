    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    # rdi = n
    # rsi = q
    # xmm0 = dx
    # xmm1 = cfl

    # Compute inv = 1.0 / dx
    movsd   %xmm0, %xmm2
    movsd   .Lone(%rip), %xmm3
    divsd   %xmm2, %xmm3          # xmm3 = inv

    # maxrate = 0.0
    xorpd   %xmm4, %xmm4

    # Loop counter i = 0
    xorl    %eax, %eax
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    # c = q + 7*i
    leaq    (%rsi,%rax,8), %rcx   # 8 bytes per double
    # Since 7*i: 7*8 = 56 bytes per cell
    # use imul or shift+add
    # Actually: 7*i = i + 2*i + 4*i => but easier use lea with scale 1 and modify
    # We'll compute offset = i*56
    imulq   $56, %rax, %rdx
    leaq    (%rsi,%rdx), %rcx

    # Load u = |c[VELX]| (offset 1)
    movsd   8(%rcx), %xmm5
    andpd   .Labsmask(%rip), %xmm5   # clear sign bit

    # Load c[GAMC] (offset 5)
    movsd   40(%rcx), %xmm6
    # Load c[PRES] (offset 4)
    movsd   32(%rcx), %xmm7
    # Load c[DENS] (offset 0)
    movsd   0(%rcx), %xmm8

    # sqrt(gamma * pressure / density)
    mulsd   %xmm7, %xmm6            # gamma * pressure
    divsd   %xmm8, %xmm6            # / density
    sqrtsd  %xmm6, %xmm6            # sqrt

    # rate = (u + sqrt(...)) * inv
    addsd   %xmm6, %xmm5
    mulsd   %xmm3, %xmm5            # * inv

    # compare rate*cfl > maxrate*cfl
    mulsd   %xmm1, %xmm5            # tmp in xmm5 = rate*cfl
    mulsd   %xmm1, %xmm4            # maxrate*cfl
    ucomisd %xmm4, %xmm5
    jbe     .Lskip

    # update maxrate
    divsd   %xmm1, %xmm5            # back to rate
    movapd  %xmm5, %xmm4

.Lskip:
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone:
    # if maxrate != 0.0 return cfl/maxrate else DBL_MAX
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm4
    jp      .Lret_max        # NaN case (impossible)
    je      .Lret_max
    # maxrate != 0
    movsd   %xmm1, %xmm0
    divsd   %xmm4, %xmm0
    ret

.Lret_max:
    movsd   .Ldblmax(%rip), %xmm0
    ret

    .section .rodata
.Lone:
    .double 1.0
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
.Ldblmax:
    .quad 0x7FEFFFFFFFFFFFFF   # DBL_MAX
    .text
