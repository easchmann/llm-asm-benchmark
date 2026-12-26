    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    # rdi = n (long)
    # rsi = q (const double*)
    # xmm0 = dx (double)
    # xmm1 = cfl (double)

    # maxrate accumulator in xmm2 (scalar)
    vxorpd %xmm2, %xmm2, %xmm2       # maxrate = 0.0

    # compute 1/dx in xmm7
    movsd .L_one(%rip), %xmm7
    divsd %xmm0, %xmm7               # xmm7 = 1/dx

    # keep cfl in xmm1 for later
    # loop counter in rax
    xor %eax, %eax

    test %rdi, %rdi
    jle .L_done

.L_loop:
    # r8 = &q[7*i]
    lea (%rsi, %rax, 8), %r8

    # load rho = q[7*i+0]
    movsd (%r8), %xmm3
    # load u = q[7*i+1]
    movsd 8(%r8), %xmm4
    # load p = q[7*i+4]
    movsd 32(%r8), %xmm5
    # load gamma = q[7*i+5]
    movsd 40(%r8), %xmm6

    # compute gamma * p / rho
    mulsd %xmm3, %xmm6               # gamma * rho  (oops, need gamma * p)
    mulsd %xmm5, %xmm6               # gamma * p
    divsd %xmm3, %xmm6               # (gamma * p) / rho
    sqrtsd %xmm6, %xmm6              # sqrt(...)

    # |u|
    movq %xmm4, %rax
    btrq $63, %rax
    movq %rax, %xmm4

    # compute rate = (|u| + c) * (1/dx)
    addsd %xmm6, %xmm4               # |u| + c
    mulsd %xmm7, %xmm4               # rate

    # update maxrate if needed
    comisd %xmm4, %xmm2
    jae .L_skip
    movapd %xmm4, %xmm2
.L_skip:

    inc %rax
    cmp %rdi, %rax
    jl .L_loop

.L_done:
    # if maxrate == 0, return DBL_MAX
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm2
    jne .L_normal

    # return DBL_MAX
    movabs $0x7FEFFFFFFFFFFFFF, %rax
    movq %rax, %xmm0
    ret

.L_normal:
    # return cfl / maxrate
    movapd %xmm1, %xmm0
    divsd %xmm2, %xmm0
    ret

    .section .rodata
.L_one:
    .double 1.0
    .size spark_cfldt, .-spark_cfldt

    .section .note.GNU-stack,"",@progbits
