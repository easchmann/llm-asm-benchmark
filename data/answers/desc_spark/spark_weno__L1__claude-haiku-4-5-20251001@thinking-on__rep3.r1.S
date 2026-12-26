.section .rodata
.align 8
const_0_1: .double 0.1
const_0_3: .double 0.3
const_0_6: .double 0.6
const_1: .double 1.0
const_1_4: .double 0.25
const_1e36: .double 1.0e-36
const_1div6: .double 0.166666666666667
const_2: .double 2.0
const_3: .double 3.0
const_4: .double 4.0
const_5: .double 5.0
const_6: .double 6.0
const_7: .double 7.0
const_11: .double 11.0
const_13_12: .double 1.083333333333333

.text
.globl spark_weno
.type spark_weno, @function

spark_weno:
    pushq %rbp
    movq %rsp, %rbp
    subq $200, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12        # n
    movq %rsi, %r13        # q
    movq %rdx, %r14        # flat
    movq %rcx, %r15        # qm
    movq %r8, %r10         # qp
    movsd %xmm0, -8(%rbp) # smalldens
    movsd %xmm1, -16(%rbp) # smallpres

    xorq %r11, %r11

.cell_loop:
    cmpq %r12, %r11
    jge .cell_end

    movsd 0(%r14, %r11, 8), %xmm13  # flat[i]
    movsd %xmm13, -24(%rbp)

    xorq %r9, %r9

.var_loop:
    cmpq $7, %r9
    jge .var_end

    movq %r11, %rax
    imulq $7, %rax
    addq %r9, %rax

    movq %rax, %rbx
    subq $14, %rbx
    movsd 0(%r13, %rbx, 8), %xmm2  # s0

    movq %rax, %rbx
    subq $7, %rbx
    movsd 0(%r13, %rbx, 8), %xmm3  # s1

    movsd 0(%r13, %rax, 8), %xmm4  # s2

    movq %rax, %rbx
    addq $7, %rbx
    movsd 0(%r13, %rbx, 8), %xmm5  # s3

    movq %rax, %rbx
    addq $14, %rbx
    movsd 0(%r13, %rbx, 8), %xmm6  # s4

    movsd %xmm2, -32(%rbp)
    movsd %xmm3, -40(%rbp)
    movsd %xmm4, -48(%rbp)
    movsd %xmm5, -56(%rbp)
    movsd %xmm6, -64(%rbp)

    # b1
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm8
    mulsd const_2(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd const_13_12(%rip), %xmm8

    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm10
    mulsd const_4(%rip), %xmm10
    subsd %xmm10, %xmm7
    movsd %xmm4, %xmm10
    mulsd const_3(%rip), %xmm10
    addsd %xmm10, %xmm7
    movsd %xmm7, %xmm10
    mulsd %xmm10, %xmm10
    mulsd const_1_4(%rip), %xmm10
    addsd %xmm10, %xmm8
    movsd %xmm8, -72(%rbp)

    # b2
    movsd %xmm3, %xmm7
    movsd %xmm4, %xmm8
    mulsd const_2(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm5, %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd const_13_12(%rip), %xmm8

    movsd %xmm3, %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm7, %xmm10
    mulsd %xmm10, %xmm10
    mulsd const_1_4(%rip), %xmm10
    addsd %xmm10, %xmm8
    movsd %xmm8, -80(%rbp)

    # b3
    movsd %xmm4, %xmm7
    movsd %xmm5, %xmm8
    mulsd const_2(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd const_13_12(%rip), %xmm8

    movsd %xmm4, %xmm7
    mulsd const_3(%rip), %xmm7
    movsd %xmm5, %xmm10
    mulsd const_4(%rip), %xmm10
    subsd %xmm10, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, %xmm10
    mulsd %xmm10, %xmm10
    mulsd const_1_4(%rip), %xmm10
    addsd %xmm10, %xmm8
    movsd %xmm8, -88(%rbp)

    # tau = |b1 - b3|
    movsd -72(%rbp), %xmm7
    movsd -88(%rbp), %xmm8
    subsd %xmm8, %xmm7
    movq %xmm7, %rax
    movq $0x7FFFFFFFFFFFFFFF, %rdx
    andq %rdx, %rax
    movq %rax, %xmm7
    movsd %xmm7, -96(%rbp)

    # c1, c2, c3
    movsd -72(%rbp), %xmm7
    addsd const_1e36(%rip), %xmm7
    movsd -96(%rbp), %xmm8
    divsd %xmm7, %xmm8
    addsd const_1(%rip), %xmm8
    movsd %xmm8, -104(%rbp)

    movsd -80(%rbp), %xmm7
    addsd const_1e36(%rip), %xmm7
    movsd -96(%rbp), %xmm8
    divsd %xmm7, %xmm8
    addsd const_1(%rip), %xmm8
    movsd %xmm8, -112(%rbp)

    movsd -88(%rbp), %xmm7
    addsd const_1e36(%rip), %xmm7
    movsd -96(%rbp), %xmm8
    divsd %xmm7, %xmm8
    addsd const_1(%rip), %xmm8
    movsd %xmm8, -120(%rbp)

    # Right face: d1=0.1, d2=0.6, d3=0.3
    movsd -104(%rbp), %xmm7
    mulsd const_0_1(%rip), %xmm7
    movsd -112(%rbp), %xmm8
    mulsd const_0_6(%rip), %xmm8
    movsd -120(%rbp), %xmm9
    mulsd const_0_3(%rip), %xmm9
    movsd %xmm7, %xmm10
    addsd %xmm8, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm10, -128(%rbp)  # a_sum

    # w1, w2, w3
    movsd %xmm7, %xmm11
    divsd %xmm10, %xmm11

    movsd %xmm2, %xmm0
    movsd %xmm3, %xmm1
    movsd %xmm4, %xmm12

    # stencil 1: (2*s0 - 7*s1 + 11*s2)/6
    movsd %xmm0, %xmm7
    mulsd const_2(%rip), %xmm7
    movsd %xmm1, %xmm14
    mulsd const_7(%rip), %xmm14
    subsd %xmm14, %xmm7
    movsd %xmm12, %xmm14
    mulsd const_11(%rip), %xmm14
    addsd %xmm14, %xmm7
    mulsd const_1div6(%rip), %xmm7
    mulsd %xmm11, %xmm7

    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11

    # stencil 2: (-s1 + 5*s2 + 2*s3)/6
    movsd %xmm1, %xmm8
    negsd %xmm8
    movsd %xmm12, %xmm14
    mulsd const_5(%rip), %xmm14
    addsd %xmm14, %xmm8
    movsd %xmm5, %xmm14
    mulsd const_2(%rip), %xmm14
    addsd %xmm14, %xmm8
    mulsd const_1div6(%rip), %xmm8
    mulsd %xmm11, %xmm8
    addsd %xmm8, %xmm7

    movsd %xmm9, %xmm11
    divsd %xmm10, %xmm11

    # stencil 3: (2*s2 + 5*s3 - s4)/6
    movsd %xmm12, %xmm8
    mulsd const_2(%rip), %xmm8
    movsd %xmm5, %xmm14
    mulsd const_5(%rip), %xmm14
    addsd %xmm14, %xmm8
    subsd %xmm6, %xmm8
    mulsd const_1div6(%rip), %xmm8
    mulsd %xmm11, %xmm8
    addsd %xmm8, %xmm7

    movsd -24(%rbp), %xmm14  # f
    movsd const_1(%rip), %xmm11
    subsd %xmm14, %xmm11
    movsd %xmm12, %xmm8  # s2
    mulsd %xmm11, %xmm8
    mulsd %xmm14, %xmm7
    addsd %xmm8, %xmm7
    movsd %xmm7, -136(%rbp)  # r (right face)

    # Left face: d1=0.3, d2=0.6, d3=0.1
    movsd -104(%rbp), %xmm7
    mulsd const_0_3(%rip), %xmm7
    movsd -112(%rbp), %xmm8
    mulsd const_0_6(%rip), %xmm8
    movsd -120(%rbp), %xmm9
    mulsd const_0_1(%rip), %xmm9
    movsd %xmm7, %xmm10
    addsd %xmm8, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm10, -144(%rbp)  # a_sum

    movsd %xmm7, %xmm11
    divsd %xmm10, %xmm11

    # stencil 1: (-s0 + 5*s1 + 2*s2)/6
    movsd %xmm0, %xmm7
    negsd %xmm7
    movsd %xmm1, %xmm14
    mulsd const_5(%rip), %xmm14
    addsd %xmm14, %xmm7
    movsd %xmm12, %xmm14
    mulsd const_2(%rip), %xmm14
    addsd %xmm14, %xmm7
    mulsd const_1div6(%rip), %xmm7
    mulsd %xmm11, %xmm7

    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11

    # stencil 2: (2*s1 + 5*s2 - s3)/6
    movsd %xmm1, %xmm8
    mulsd const_2(%rip), %xmm8
    movsd %xmm12, %xmm14
    mulsd const_5(%rip), %xmm14
    addsd %xmm14, %xmm8
    subsd %xmm5, %xmm8
    mulsd const_1div6(%rip), %xmm8
    mulsd %xmm11, %xmm8
    addsd %xmm8, %xmm7

    movsd %xmm9, %xmm11
    divsd %xmm10, %xmm11

    # stencil 3: (11*s2 - 7*s3 + 2*s4)/6
    movsd %xmm12, %xmm8
    mulsd const_11(%rip), %xmm8
    movsd %xmm5, %xmm14
    mulsd const_7(%rip), %xmm14
    subsd %xmm14, %xmm8
    movsd %xmm6, %xmm14
    mulsd const_2(%rip), %xmm14
    addsd %xmm14, %xmm8
    mulsd const_1div6(%rip), %xmm8
    mulsd %xmm11, %xmm8
    addsd %xmm8, %xmm7

    movsd -24(%rbp), %xmm14  # f
    movsd const_1(%rip), %xmm11
    subsd %xmm14, %xmm11
    movsd %xmm12, %xmm8  # s2
    mulsd %xmm11, %xmm8
    mulsd %xmm14, %xmm7
    addsd %xmm8, %xmm7
    movsd %xmm7, -152(%rbp)  # l (left face)

    # Monotonicity check
    movsd -136(%rbp), %xmm7  # r
    subsd %xmm12, %xmm7  # r - s2
    movsd %xmm12, %xmm8
    subsd -152(%rbp), %xmm8  # s2 - l
    mulsd %xmm8, %xmm7
    
    movsd const_1e36(%rip), %xmm8
    ucomisd %xmm8, %xmm7
    ja .monotone_ok

    movsd %xmm12, -136(%rbp)
    movsd %xmm12, -152(%rbp)

.monotone_ok:
    # Store results
    movq %r11, %rax
    imulq $7, %rax
    addq %r9, %rax

    movsd -136(%rbp), %xmm7
    movsd %xmm7, 0(%r10, %rax, 8)

    movsd -152(%rbp), %xmm7
    movsd %xmm7, 0(%r15, %rax, 8)

    incq %r9
    jmp .var_loop

.var_end:
    # Apply floors
    movq %r11, %rax
    imulq $7, %rax

    # Density floor (v=0)
    movsd 0(%r15, %rax, 8), %xmm7
    movsd -8(%rbp), %xmm8
    maxsd %xmm8, %xmm7
    movsd %xmm7, 0(%r15, %rax, 8)

    movsd 0(%r10, %rax, 8), %xmm7
    movsd -8(%rbp), %xmm8
    maxsd %xmm8, %xmm7
    movsd %xmm7, 0(%r10, %rax, 8)

    # Pressure floor (v=4)
    movq %r11, %rax
    imulq $7, %rax
    addq $4, %rax

    movsd 0(%r15, %rax, 8), %xmm7
    movsd -16(%rbp), %xmm8
    maxsd %xmm8, %xmm7
    movsd %xmm7, 0(%r15, %rax, 8)

    movsd 0(%r10, %rax, 8), %xmm7
    movsd -16(%rbp), %xmm8
    maxsd %xmm8, %xmm7
    movsd %xmm7, 0(%r10, %rax, 8)

    incq %r11
    jmp .cell_loop

.cell_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    addq $200, %rsp
    popq %rbp
    ret
