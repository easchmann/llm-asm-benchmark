    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
sign_mask:
    .quad 0x8000000000000000, 0x8000000000000000
half_const:
    .double 0.5, 0.5
tenth_const:
    .double 0.1, 0.1

    .text
    .globl spark_shockdetect
    .type spark_shockdetect,@function
spark_shockdetect:
    # rdi = n, rsi = q, xmm0 = tiny, rdx = shock
    testq %rdi, %rdi
    jle .Ldone

    leaq 56(%rsi), %rax     # rax -> Q(0,DENS)
    movq %rdi, %rcx         # loop counter
    movq %rdx, %r9          # output pointer

.Lloop:
    # loads for cell i-1 (offset -56), i (offset 0), i+1 (offset +56)
    movsd -56(%rax), %xmm4   # dens_m1
    movsd -24(%rax), %xmm5   # pres_m1
    movsd -16(%rax), %xmm6   # gamc_m1
    movsd -48(%rax), %xmm13  # velx_m1

    movsd 0(%rax), %xmm7     # dens0
    movsd 32(%rax), %xmm8    # pres0
    movsd 40(%rax), %xmm9    # gamc0

    movsd 56(%rax), %xmm10   # densp1
    movsd 88(%rax), %xmm11   # presp1
    movsd 96(%rax), %xmm12   # gamcp1
    movsd 64(%rax), %xmm14   # velxp1

    # c_m1 -> xmm1
    movapd %xmm4, %xmm15
    maxsd  %xmm0, %xmm15        # r = max(dens_m1, tiny)
    movapd %xmm6, %xmm1
    mulsd  %xmm5, %xmm1         # gamc_m1 * pres_m1
    divsd  %xmm15, %xmm1
    sqrtsd %xmm1, %xmm1

    # c0 -> xmm2
    movapd %xmm7, %xmm15
    maxsd  %xmm0, %xmm15        # r = max(dens0, tiny)
    movapd %xmm9, %xmm2
    mulsd  %xmm8, %xmm2         # gamc0 * pres0
    divsd  %xmm15, %xmm2
    sqrtsd %xmm2, %xmm2

    # cp1 -> xmm3
    movapd %xmm10, %xmm15
    maxsd  %xmm0, %xmm15        # r = max(densp1, tiny)
    movapd %xmm12, %xmm3
    mulsd  %xmm11, %xmm3        # gamcp1 * presp1
    divsd  %xmm15, %xmm3
    sqrtsd %xmm3, %xmm3

    # minc -> xmm1
    minsd  %xmm2, %xmm1
    minsd  %xmm3, %xmm1

    # minp -> xmm4
    movapd %xmm5, %xmm4
    minsd  %xmm8, %xmm4
    minsd  %xmm11, %xmm4

    # gradp = |0.5*(presp1-presm1)| -> xmm6
    movapd %xmm11, %xmm6
    subsd  %xmm5, %xmm6
    mulsd  half_const(%rip), %xmm6
    andpd  abs_mask(%rip), %xmm6

    # half_minp = 0.5*minp -> xmm4
    mulsd  half_const(%rip), %xmm4

    # divv = 0.5*(velxp1-velxm1) -> xmm7
    movapd %xmm14, %xmm7
    subsd  %xmm13, %xmm7
    mulsd  half_const(%rip), %xmm7

    # lhs2 = -(0.1*minc) -> xmm1
    mulsd  tenth_const(%rip), %xmm1
    xorpd  sign_mask(%rip), %xmm1

    # cond1: gradp >= half_minp
    ucomisd %xmm4, %xmm6
    setae  %r8b

    # cond2: lhs2 >= divv
    ucomisd %xmm7, %xmm1
    setae  %r10b

    andb   %r10b, %r8b
    movzbq %r8b, %r8
    movq   %r8, (%r9)

    addq $56, %rax
    addq $8, %r9
    decq %rcx
    jnz .Lloop

.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect
