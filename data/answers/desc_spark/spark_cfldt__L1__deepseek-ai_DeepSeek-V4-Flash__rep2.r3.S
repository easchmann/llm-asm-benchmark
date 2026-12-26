    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    # Arguments:
    #   rdi = n
    #   rsi = q
    #   xmm0 = dx
    #   xmm1 = cfl
    
    # Save callee-saved registers we use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14

    # Load dx and cfl into xmm regs
    movsd %xmm0, %xmm8      # dx
    movsd %xmm1, %xmm9      # cfl

    # Compute 1/dx in xmm10
    movsd .L_one(%rip), %xmm10
    divsd %xmm8, %xmm10

    # maxrate = 0 (xmm11)
    xorpd %xmm11, %xmm11

    # Loop counter
    xorl %eax, %eax         # i = 0

.Lloop:
    cmpq %rdi, %rax
    jge .Ldone

    # Compute base pointer for cell i
    imulq $7, %rax, %rcx    # offset = 7*i
    leaq (%rsi,%rcx,8), %r12 # r12 = &q[7*i]

    # Load rho = q[0]
    movsd (%r12), %xmm0     # rho

    # Load u = q[1]
    movsd 8(%r12), %xmm1    # u

    # Load p = q[4]
    movsd 32(%r12), %xmm2   # p

    # Load gamma = q[5]
    movsd 40(%r12), %xmm3   # gamma

    # Compute gamma * p
    mulsd %xmm3, %xmm2      # gp = gamma * p

    # Compute gp / rho
    divsd %xmm0, %xmm2      # gp/rho

    # sqrt
    sqrtsd %xmm2, %xmm2     # sqrt(gp/rho)

    # |u| in xmm1
    andpd .L_abs_mask(%rip), %xmm1

    # rate = |u| + sqrt(...)
    addsd %xmm1, %xmm2

    # multiply by (1/dx)
    mulsd %xmm10, %xmm2

    # Compare with maxrate
    ucomisd %xmm11, %xmm2
    jbe .Lskip_update

    movapd %xmm2, %xmm11    # maxrate = rate

.Lskip_update:
    incq %rax
    jmp .Lloop

.Ldone:
    # If maxrate == 0, return DBL_MAX
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm11
    jne .Lnonzero
    jp .Lnonzero            # NaN case (not expected)

    # maxrate == 0 -> return DBL_MAX
    movsd .L_dblmax(%rip), %xmm0
    jmp .Lreturn

.Lnonzero:
    # return cfl / maxrate
    movsd %xmm9, %xmm0
    divsd %xmm11, %xmm0

.Lreturn:
    # Restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
    .align 8
.L_one:
    .double 1.0
.L_abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.L_dblmax:
    .double 1.7976931348623157e+308

    .size spark_cfldt, .-spark_cfldt
