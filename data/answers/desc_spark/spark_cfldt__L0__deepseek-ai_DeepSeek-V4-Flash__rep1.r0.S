    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    # rdi = n (long)
    # rsi = q (const double*)
    # xmm0 = dx (double)
    # xmm1 = cfl (double)

    push    %rbp
    movq    %rsp, %rbp

    # Load constants
    movsd   %xmm0, -8(%rbp)         # store dx
    movsd   %xmm1, -16(%rbp)        # store cfl
    movsd   .Lone(%rip), %xmm2      # 1.0
    divsd   -8(%rbp), %xmm2         # inv = 1.0/dx
    movsd   %xmm2, -24(%rbp)        # store inv

    # maxrate init 0.0
    xorpd   %xmm3, %xmm3            # maxrate = 0.0

    # Loop index
    xorl    %eax, %eax              # i = 0

.Lloop:
    cmpq    %rdi, %rax
    jge     .Ldone

    # c = q + 7*i
    imulq   $7, %rax, %rcx
    leaq    (%rsi,%rcx,8), %r10    # c pointer

    # Load values
    movsd   (%r10), %xmm4          # dens
    movsd   8(%r10), %xmm5         # velx
    movsd   24(%r10), %xmm6        # pres
    movsd   32(%r10), %xmm7        # gamc

    # u = abs(velx)
    movapd  %xmm5, %xmm8
    andpd   .Labsmask(%rip), %xmm8 # clear sign bit

    # gamc * pres
    mulsd   %xmm7, %xmm6

    # / dens
    divsd   %xmm4, %xmm6

    # sqrt
    sqrtsd  %xmm6, %xmm9

    # u + sqrt(...)
    addsd   %xmm8, %xmm9

    # * inv
    mulsd   -24(%rbp), %xmm9

    # if (rate * cfl > maxrate * cfl)
    movsd   -16(%rbp), %xmm10       # cfl
    mulsd   %xmm9, %xmm10           # rate*cfl
    movsd   -16(%rbp), %xmm11       # cfl
    mulsd   %xmm3, %xmm11           # maxrate*cfl
    ucomisd %xmm10, %xmm11          # compare maxrate*cfl, rate*cfl
    jae     .Lskip
    movapd  %xmm9, %xmm3            # maxrate = rate

.Lskip:
    incq    %rax
    jmp     .Lloop

.Ldone:
    # if maxrate != 0.0 return cfl / maxrate else DBL_MAX
    xorps   %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    je      .Lzero

    # cfl / maxrate
    movsd   -16(%rbp), %xmm0
    divsd   %xmm3, %xmm0
    jmp     .Lreturn

.Lzero:
    movsd   .Lmaxval(%rip), %xmm0

.Lreturn:
    popq    %rbp
    ret

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.Lone:
    .double 1.0
.Lmaxval:
    .double 1.7976931348623157e+308   # DBL_MAX
    .size spark_cfldt, .-spark_cfldt
