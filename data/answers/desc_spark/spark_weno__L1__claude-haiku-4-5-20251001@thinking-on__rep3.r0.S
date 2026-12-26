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
    push rbp
    mov rbp, rsp
    sub rsp, 200
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi        # n
    mov r13, rsi        # q
    mov r14, rdx        # flat
    mov r15, rcx        # qm
    mov r10, r8         # qp
    movsd [rbp-8], xmm0 # smalldens
    movsd [rbp-16], xmm1 # smallpres

    xor r11, r11

.cell_loop:
    cmp r11, r12
    jge .cell_end

    movsd xmm13, [r14 + r11*8]  # flat[i]
    movsd [rbp-24], xmm13

    xor r9, r9

.var_loop:
    cmp r9, 7
    jge .var_end

    mov rax, r11
    imul rax, 7
    add rax, r9

    mov rbx, rax
    sub rbx, 14
    movsd xmm2, [r13 + rbx*8]  # s0

    mov rbx, rax
    sub rbx, 7
    movsd xmm3, [r13 + rbx*8]  # s1

    movsd xmm4, [r13 + rax*8]  # s2

    mov rbx, rax
    add rbx, 7
    movsd xmm5, [r13 + rbx*8]  # s3

    mov rbx, rax
    add rbx, 14
    movsd xmm6, [r13 + rbx*8]  # s4

    movsd [rbp-32], xmm2
    movsd [rbp-40], xmm3
    movsd [rbp-48], xmm4
    movsd [rbp-56], xmm5
    movsd [rbp-64], xmm6

    # b1
    movsd xmm7, xmm2
    movsd xmm8, xmm3
    mulsd xmm8, [rip+const_2]
    subsd xmm7, xmm8
    addsd xmm7, xmm4
    movsd xmm8, xmm7
    mulsd xmm8, xmm8
    mulsd xmm8, [rip+const_13_12]

    movsd xmm7, xmm2
    movsd xmm10, xmm3
    mulsd xmm10, [rip+const_4]
    subsd xmm7, xmm10
    movsd xmm10, xmm4
    mulsd xmm10, [rip+const_3]
    addsd xmm7, xmm10
    movsd xmm10, xmm7
    mulsd xmm10, xmm10
    mulsd xmm10, [rip+const_1_4]
    addsd xmm8, xmm10
    movsd [rbp-72], xmm8

    # b2
    movsd xmm7, xmm3
    movsd xmm8, xmm4
    mulsd xmm8, [rip+const_2]
    subsd xmm7, xmm8
    addsd xmm7, xmm5
    movsd xmm8, xmm7
    mulsd xmm8, xmm8
    mulsd xmm8, [rip+const_13_12]

    movsd xmm7, xmm3
    subsd xmm7, xmm5
    movsd xmm10, xmm7
    mulsd xmm10, xmm10
    mulsd xmm10, [rip+const_1_4]
    addsd xmm8, xmm10
    movsd [rbp-80], xmm8

    # b3
    movsd xmm7, xmm4
    movsd xmm8, xmm5
    mulsd xmm8, [rip+const_2]
    subsd xmm7, xmm8
    addsd xmm7, xmm6
    movsd xmm8, xmm7
    mulsd xmm8, xmm8
    mulsd xmm8, [rip+const_13_12]

    movsd xmm7, xmm4
    mulsd xmm7, [rip+const_3]
    movsd xmm10, xmm5
    mulsd xmm10, [rip+const_4]
    subsd xmm7, xmm10
    addsd xmm7, xmm6
    movsd xmm10, xmm7
    mulsd xmm10, xmm10
    mulsd xmm10, [rip+const_1_4]
    addsd xmm8, xmm10
    movsd [rbp-88], xmm8

    # tau = |b1 - b3|
    movsd xmm7, [rbp-72]
    movsd xmm8, [rbp-88]
    subsd xmm7, xmm8
    movq rax, xmm7
    mov rdx, 0x7FFFFFFFFFFFFFFF
    and rax, rdx
    movq xmm7, rax
    movsd [rbp-96], xmm7

    # c1, c2, c3
    movsd xmm7, [rbp-72]
    addsd xmm7, [rip+const_1e36]
    movsd xmm8, [rbp-96]
    divsd xmm8, xmm7
    addsd xmm8, [rip+const_1]
    movsd [rbp-104], xmm8

    movsd xmm7, [rbp-80]
    addsd xmm7, [rip+const_1e36]
    movsd xmm8, [rbp-96]
    divsd xmm8, xmm7
    addsd xmm8, [rip+const_1]
    movsd [rbp-112], xmm8

    movsd xmm7, [rbp-88]
    addsd xmm7, [rip+const_1e36]
    movsd xmm8, [rbp-96]
    divsd xmm8, xmm7
    addsd xmm8, [rip+const_1]
    movsd [rbp-120], xmm8

    # Right face: d1=0.1, d2=0.6, d3=0.3
    movsd xmm7, [rbp-104]
    mulsd xmm7, [rip+const_0_1]
    movsd xmm8, [rbp-112]
    mulsd xmm8, [rip+const_0_6]
    movsd xmm9, [rbp-120]
    mulsd xmm9, [rip+const_0_3]
    movsd xmm10, xmm7
    addsd xmm10, xmm8
    addsd xmm10, xmm9
    movsd [rbp-128], xmm10  # a_sum

    # w1, w2, w3
    movsd xmm11, xmm7
    divsd xmm11, xmm10

    movsd xmm0, xmm2
    movsd xmm1, xmm3
    movsd xmm12, xmm4

    # stencil 1: (2*s0 - 7*s1 + 11*s2)/6
    movsd xmm7, xmm0
    mulsd xmm7, [rip+const_2]
    movsd xmm14, xmm1
    mulsd xmm14, [rip+const_7]
    subsd xmm7, xmm14
    movsd xmm14, xmm12
    mulsd xmm14, [rip+const_11]
    addsd xmm7, xmm14
    mulsd xmm7, [rip+const_1div6]
    mulsd xmm7, xmm11

    movsd xmm11, xmm8
    divsd xmm11, xmm10

    # stencil 2: (-s1 + 5*s2 + 2*s3)/6
    movsd xmm8, xmm1
    negsd xmm8
    movsd xmm14, xmm12
    mulsd xmm14, [rip+const_5]
    addsd xmm8, xmm14
    movsd xmm14, xmm5
    mulsd xmm14, [rip+const_2]
    addsd xmm8, xmm14
    mulsd xmm8, [rip+const_1div6]
    mulsd xmm8, xmm11
    addsd xmm7, xmm8

    movsd xmm11, xmm9
    divsd xmm11, xmm10

    # stencil 3: (2*s2 + 5*s3 - s4)/6
    movsd xmm8, xmm12
    mulsd xmm8, [rip+const_2]
    movsd xmm14, xmm5
    mulsd xmm14, [rip+const_5]
    addsd xmm8, xmm14
    subsd xmm8, xmm6
    mulsd xmm8, [rip+const_1div6]
    mulsd xmm8, xmm11
    addsd xmm7, xmm8

    movsd xmm14, [rbp-24]  # f
    movsd xmm11, [rip+const_1]
    subsd xmm11, xmm14
    movsd xmm8, xmm12  # s2
    mulsd xmm8, xmm11
    mulsd xmm7, xmm14
    addsd xmm7, xmm8
    movsd [rbp-136], xmm7  # r (right face)

    # Left face: d1=0.3, d2=0.6, d3=0.1
    movsd xmm7, [rbp-104]
    mulsd xmm7, [rip+const_0_3]
    movsd xmm8, [rbp-112]
    mulsd xmm8, [rip+const_0_6]
    movsd xmm9, [rbp-120]
    mulsd xmm9, [rip+const_0_1]
    movsd xmm10, xmm7
    addsd xmm10, xmm8
    addsd xmm10, xmm9
    movsd [rbp-144], xmm10  # a_sum

    movsd xmm11, xmm7
    divsd xmm11, xmm10

    # stencil 1: (-s0 + 5*s1 + 2*s2)/6
    movsd xmm7, xmm0
    negsd xmm7
    movsd xmm14, xmm1
    mulsd xmm14, [rip+const_5]
    addsd xmm7, xmm14
    movsd xmm14, xmm12
    mulsd xmm14, [rip+const_2]
    addsd xmm7, xmm14
    mulsd xmm7, [rip+const_1div6]
    mulsd xmm7, xmm11

    movsd xmm11, xmm8
    divsd xmm11, xmm10

    # stencil 2: (2*s1 + 5*s2 - s3)/6
    movsd xmm8, xmm1
    mulsd xmm8, [rip+const_2]
    movsd xmm14, xmm12
    mulsd xmm14, [rip+const_5]
    addsd xmm8, xmm14
    subsd xmm8, xmm5
    mulsd xmm8, [rip+const_1div6]
    mulsd xmm8, xmm11
    addsd xmm7, xmm8

    movsd xmm11, xmm9
    divsd xmm11, xmm10

    # stencil 3: (11*s2 - 7*s3 + 2*s4)/6
    movsd xmm8, xmm12
    mulsd xmm8, [rip+const_11]
    movsd xmm14, xmm5
    mulsd xmm14, [rip+const_7]
    subsd xmm8, xmm14
    movsd xmm14, xmm6
    mulsd xmm14, [rip+const_2]
    addsd xmm8, xmm14
    mulsd xmm8, [rip+const_1div6]
    mulsd xmm8, xmm11
    addsd xmm7, xmm8

    movsd xmm14, [rbp-24]  # f
    movsd xmm11, [rip+const_1]
    subsd xmm11, xmm14
    movsd xmm8, xmm12  # s2
    mulsd xmm8, xmm11
    mulsd xmm7, xmm14
    addsd xmm7, xmm8
    movsd [rbp-152], xmm7  # l (left face)

    # Monotonicity check
    movsd xmm7, [rbp-136]  # r
    subsd xmm7, xmm12  # r - s2
    movsd xmm8, xmm12
    subsd xmm8, [rbp-152]  # s2 - l
    mulsd xmm7, xmm8
    
    movsd xmm8, [rip+const_1e36]
    ucomisd xmm7, xmm8
    ja .monotone_ok

    movsd [rbp-136], xmm12
    movsd [rbp-152], xmm12

.monotone_ok:
    # Store results
    mov rax, r11
    imul rax, 7
    add rax, r9

    movsd xmm7, [rbp-136]
    movsd [r10 + rax*8], xmm7

    movsd xmm7, [rbp-152]
    movsd [r15 + rax*8], xmm7

    inc r9
    jmp .var_loop

.var_end:
    # Apply floors
    mov rax, r11
    imul rax, 7

    # Density floor (v=0)
    movsd xmm7, [r15 + rax*8]
    movsd xmm8, [rbp-8]
    maxsd xmm7, xmm8
    movsd [r15 + rax*8], xmm7

    movsd xmm7, [r10 + rax*8]
    movsd xmm8, [rbp-8]
    maxsd xmm7, xmm8
    movsd [r10 + rax*8], xmm7

    # Pressure floor (v=4)
    mov rax, r11
    imul rax, 7
    add rax, 4

    movsd xmm7, [r15 + rax*8]
    movsd xmm8, [rbp-16]
    maxsd xmm7, xmm8
    movsd [r15 + rax*8], xmm7

    movsd xmm7, [r10 + rax*8]
    movsd xmm8, [rbp-16]
    maxsd xmm7, xmm8
    movsd [r10 + rax*8], xmm7

    inc r11
    jmp .cell_loop

.cell_end:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    add rsp, 200
    pop rbp
    ret
