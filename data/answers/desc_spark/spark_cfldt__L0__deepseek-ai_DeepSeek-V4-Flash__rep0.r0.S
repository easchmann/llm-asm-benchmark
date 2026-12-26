.globl spark_cfldt
.type spark_cfldt, @function
.text

spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    push %rbp
    mov %rsp, %rbp

    # 1/dx in xmm2
    movsd %xmm0, -8(%rsp)          # store dx to stack
    movsd -8(%rsp), %xmm2
    movsd .L_one(%rip), %xmm3
    divsd %xmm2, %xmm3             # xmm3 = 1/dx

    # r8 = 0 (loop counter)
    xor %r8, %r8
    # initialize maxrate = 0.0 in xmm4
    xorps %xmm4, %xmm4

    # scalar to hold cfl product for comparison
    movsd %xmm1, -16(%rsp)         # store cfl

.Lloop:
    cmp %rdi, %r8
    jge .Ldone

    # compute pointer to cell data
    lea (%rsi, %r8, 8), %rax       # base offset ineffective? We'll compute manually
    imul $7, %r8, %rcx
    lea (%rsi, %rcx, 8), %rax      # rax = q + 7*i

    # load c[GAMC] * c[PRES] / c[DENS]
    movsd 32(%rax), %xmm5          # c[PRES] (offset 4*8=32)
    movsd 40(%rax), %xmm6          # c[GAMC] (offset 5*8=40)
    mulsd %xmm5, %xmm6             # GAMC * PRES
    movsd (%rax), %xmm7            # c[DENS]
    divsd %xmm7, %xmm6             # /DENS

    # sqrt
    sqrtpd %xmm6, %xmm6

    # abs(c[VELX])
    movsd 8(%rax), %xmm7           # VELX
    andpd .L_absmask(%rip), %xmm7  # clear sign bit

    addsd %xmm6, %xmm7             # u + sqrt(...)

    # multiply by inv (1/dx)
    mulsd %xmm3, %xmm7             # rate

    # compare rate * cfl > maxrate * cfl
    movsd -16(%rsp), %xmm8         # cfl
    mulsd %xmm7, %xmm8             # rate * cfl
    mulsd %xmm4, %xmm9             # maxrate * cfl, use xmm9 scratch
    movsd %xmm4, %xmm9
    mulsd -16(%rsp), %xmm9

    ucomisd %xmm8, %xmm9           # compare maxrate*cfl vs rate*cfl (unordered ok)
    jae .Lskip_update
    movsd %xmm7, %xmm4             # update maxrate

.Lskip_update:
    inc %r8
    jmp .Lloop

.Ldone:
    # if maxrate != 0.0 return cfl / maxrate else DBL_MAX
    xorpd %xmm6, %xmm6
    ucomisd %xmm4, %xmm6            # compare 0.0 vs maxrate
    je .Lreturn_inf

    movsd -16(%rsp), %xmm0          # cfl
    divsd %xmm4, %xmm0
    jmp .Lepilogue

.Lreturn_inf:
    movsd .L_dblmax(%rip), %xmm0

.Lepilogue:
    pop %rbp
    ret

.section .rodata
.align 16
.L_one:
    .double 1.0
.L_absmask:
    .quad 0x7FFFFFFFFFFFFFFF
.L_dblmax:
    .double 1.7976931348623157e+308

.size spark_cfldt, .-spark_cfldt
