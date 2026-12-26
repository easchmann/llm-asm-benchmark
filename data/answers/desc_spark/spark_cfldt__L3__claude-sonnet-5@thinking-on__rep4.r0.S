    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    xorpd   %xmm2, %xmm2        # xmm2 = max_sum, init 0
    movq    %rsi, %rax          # rax = pointer into q
    xorq    %rcx, %rcx          # rcx = i = 0

.Lloop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    movsd   (%rax), %xmm3       # density
    movsd   8(%rax), %xmm4      # vx
    movsd   32(%rax), %xmm5     # pressure
    movsd   40(%rax), %xmm6     # gamma

    mulsd   %xmm5, %xmm6        # gamma*p
    divsd   %xmm3, %xmm6        # gamma*p/density
    sqrtsd  %xmm6, %xmm6        # sound speed

    andpd   .Labsmask(%rip), %xmm4   # |vx|
    addsd   %xmm4, %xmm6             # sum = |vx| + cs

    maxsd   %xmm6, %xmm2        # max_sum = max(max_sum, sum)

    addq    $56, %rax           # next cell (7 doubles * 8 bytes)
    incq    %rcx
    jmp     .Lloop

.Ldone:
    xorpd   %xmm7, %xmm7
    ucomisd %xmm7, %xmm2
    je      .Lzero

    mulsd   %xmm0, %xmm1        # cfl * dx
    divsd   %xmm2, %xmm1        # (cfl*dx) / max_sum
    movapd  %xmm1, %xmm0
    ret

.Lzero:
    movsd   .Ldblmax(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.Labsmask:
    .quad 0x7fffffffffffffff

    .align 8
.Ldblmax:
    .quad 0x7fefffffffffffff
