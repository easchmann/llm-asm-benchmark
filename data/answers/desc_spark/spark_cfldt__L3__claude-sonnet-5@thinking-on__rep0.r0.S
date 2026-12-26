    .text
    .globl spark_cfldt
    .type spark_cfldt,@function

spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    xorpd   %xmm2, %xmm2        # xmm2 = max_rate = 0.0
    xor     %rax, %rax          # rax = i = 0

.Lloop:
    cmp     %rdi, %rax
    jge     .Ldone_loop

    mov     %rax, %rcx
    imul    $56, %rcx           # rcx = i * 56 (7 doubles * 8 bytes)
    lea     (%rsi,%rcx), %rdx   # rdx -> q[7*i]

    movsd   0(%rdx), %xmm3      # density
    movsd   8(%rdx), %xmm4      # vx
    movsd   32(%rdx), %xmm5     # pressure
    movsd   40(%rdx), %xmm6     # gamma

    mulsd   %xmm5, %xmm6        # gamma * p
    divsd   %xmm3, %xmm6        # gamma*p/density
    sqrtsd  %xmm6, %xmm6        # cs

    andpd   .Labsmask(%rip), %xmm4   # |vx|
    addsd   %xmm6, %xmm4             # rate = |vx| + cs

    maxsd   %xmm4, %xmm2        # max_rate = max(max_rate, rate)

    inc     %rax
    jmp     .Lloop

.Ldone_loop:
    xorpd   %xmm7, %xmm7
    ucomisd %xmm7, %xmm2
    je      .Lzero

    mulsd   %xmm0, %xmm1        # cfl * dx
    divsd   %xmm2, %xmm1        # (cfl*dx) / max_rate
    movapd  %xmm1, %xmm0
    ret

.Lzero:
    movsd   .Ldblmax(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .align 8
.Ldblmax:
    .quad 0x7fefffffffffffff
