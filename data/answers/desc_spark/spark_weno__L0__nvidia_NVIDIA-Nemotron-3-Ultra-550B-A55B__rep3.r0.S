.section .rodata
.align 16
CONST_2:        .double 2.0
CONST_4:        .double 4.0
CONST_3:        .double 3.0
CONST_13_12:    .double 1.0833333333333333
CONST_0_25:     .double 0.25
CONST_1:        .double 1.0
CONST_1E_36:    .double 1e-36
CONST_0_1:      .double 0.1
CONST_0_6:      .double 0.6
CONST_0_3:      .double 0.3
CONST_2_6:      .double 0.3333333333333333
CONST_M7_6:     .double -1.1666666666666667
CONST_11_6:     .double 1.8333333333333333
CONST_M1_6:     .double -0.16666666666666666
CONST_5_6:      .double 0.8333333333333333
ABS_MASK:       .quad 0x7fffffffffffffff

.section .text
.global spark_weno
.type spark_weno, @function
spark_weno:
    # Prologue: save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rsp, %rbp
    sub $32, %rsp                 # stack space for smalldens, smallpres

    # Save arguments
    movsd %xmm0, -8(%rbp)         # smalldens
    movsd %xmm1, -16(%rbp)        # smallpres
    mov %rdi, %r12                # n
    mov %rsi, %r15                # q
    mov %rcx, %r13                # qm
    mov %r8, %r14                 # qp
    mov %rdx, %rbx                # flat

    # Load constants kept in registers throughout
    vmovsd CONST_1(%rip), %xmm11
    vmovsd CONST_1E_36(%rip), %xmm12
    vmovsd CONST_0_1(%rip), %xmm13
    vmovsd CONST_0_6(%rip), %xmm14
    vmovsd CONST_0_3(%rip), %xmm15

    # Outer loop over i
    xor %rdi, %rdi                # i = 0
    test %r12, %r12
    jle .Louter_end

.Louter_loop:
    # Load flat factor f
    vmovsd (%rbx,%rdi,8), %xmm5

    # Compute base addresses for this i: base = ptr + i*56
    imul $56, %rdi, %r9
    lea (%r15,%r9), %r8           # base_q
    lea (%r14,%r9), %r10          # base_qp
    lea (%r13,%r9), %r11          # base_qm

    # Inner loop over v = 0..6
    xor %rsi, %rsi

.Linner_loop:
    # Load s0..s4
    vmovsd (%r8,%rsi,8), %xmm0
    vmovsd 56(%r8,%rsi,8), %xmm1
    vmovsd 112(%r8,%rsi,8), %xmm2
    vmovsd 168(%r8,%rsi,8), %xmm3
    vmovsd 224(%r8,%rsi,8), %xmm4

    # Compute b1
    vmulsd CONST_2(%rip), %xmm1, %xmm6
    vsubsd %xmm6, %xmm0, %xmm6
    vaddsd %xmm2, %xmm6, %xmm6                # t1
    vmulsd CONST_4(%rip), %xmm1, %xmm7
    vsubsd %xmm7, %xmm0, %xmm7
    vmulsd CONST_3(%rip), %xmm2, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7                # u1
    vmulsd %xmm6, %xmm6, %xmm6                # t1^2
    vmulsd %xmm7, %xmm7, %xmm7                # u1^2
    vmulsd CONST_13_12(%rip), %xmm6, %xmm6
    vmulsd CONST_0_25(%rip), %xmm7, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6                # b1

    # Compute b2
    vmulsd CONST_2(%rip), %xmm2, %xmm7
    vsubsd %xmm7, %xmm1, %xmm7
    vaddsd %xmm3, %xmm7, %xmm7                # t2
    vsubsd %xmm3, %xmm1, %xmm8                # u2
    vmulsd %xmm7, %xmm7, %xmm7                # t2^2
    vmulsd %xmm8, %xmm8, %xmm8                # u2^2
    vmulsd CONST_13_12(%rip), %xmm7, %xmm7
    vmulsd CONST_0_25(%rip), %xmm8, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7                # b2

    # Compute b3
    vmulsd CONST_2(%rip), %xmm3, %xmm8
    vsubsd %xmm8, %xmm2, %xmm8
    vaddsd %xmm4, %xmm8, %xmm8                # t3
    vmulsd CONST_3(%rip), %xmm2, %xmm9
    vmulsd CONST_4(%rip), %xmm3, %xmm10
    vsubsd %xmm10, %xmm9, %xmm9
    vaddsd %xmm4, %xmm9, %xmm9                # u3
    vmulsd %xmm8, %xmm8, %xmm8                # t3^2
    vmulsd %xmm9, %xmm9, %xmm9                # u3^2
    vmulsd CONST_13_12(%rip), %xmm8, %xmm8
    vmulsd CONST_0_25(%rip), %xmm9, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8                # b3

    # tau = |b1 - b3|
    vsubsd %xmm8, %xmm6, %xmm9
    vandpd ABS_MASK(%rip), %xmm9, %xmm9       # tau

    # Update b1,b2,b3: b = 1 + tau/(b + 1e-36)
    vaddsd %xmm12, %xmm6, %xmm10
    vdivsd %xmm10, %xmm9, %xmm10
    vaddsd %xmm11, %xmm10, %xmm6              # new b1
    vaddsd %xmm12, %xmm7, %xmm10
    vdivsd %xmm10, %xmm9, %xmm10
    vaddsd %xmm11, %xmm10, %xmm7              # new b2
    vaddsd %xmm12, %xmm8, %xmm10
    vdivsd %xmm10, %xmm9, %xmm10
    vaddsd %xmm11, %xmm10, %xmm8              # new b3

    # a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3
    vmulsd %xmm13, %xmm6, %xmm6
    vmulsd %xmm14, %xmm7, %xmm7
    vmulsd %xmm15, %xmm8, %xmm8

    # inv = 1/(a1+a2+a3)
    vaddsd %xmm7, %xmm6, %xmm9
    vaddsd %xmm8, %xmm9, %xmm9
    vdivsd %xmm9, %xmm11, %xmm9               # inv

    # --- Compute up ---
    # Term1 = inv*a1*(2/6*s0 -7/6*s1 + 11/6*s2)
    vmovsd CONST_2_6(%rip), %xmm10
    vmulsd %xmm0, %xmm10, %xmm10
    vmovsd CONST_M7_6(%rip), %xmm11
    vmulsd %xmm1, %xmm11, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10
    vmovsd CONST_11_6(%rip), %xmm11
    vmulsd %xmm2, %xmm11, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10
    vmulsd %xmm6, %xmm10, %xmm10
    vmulsd %xmm9, %xmm10, %xmm10              # term1

    # Term2 = inv*a2*(-1/6*s1 + 5/6*s2 + 2/6*s3)
    vmovsd CONST_M1_6(%rip), %xmm11
    vmulsd %xmm1, %xmm11, %xmm11
    vmovsd CONST_5_6(%rip), %xmm12
    vmulsd %xmm2, %xmm12, %xmm12
    vaddsd %xmm12, %xmm11, %xmm11
    vmovsd CONST_2_6(%rip), %xmm12
    vmulsd %xmm3, %xmm12, %xmm12
    vaddsd %xmm12, %xmm11, %xmm11
    vmulsd %xmm7, %xmm11, %xmm11
    vmulsd %xmm9, %xmm11, %xmm11              # term2
    vaddsd %xmm11, %xmm10, %xmm10             # up_raw

    # Term3 = inv*a3*(2/6*s2 + 5/6*s3 -1/6*s4)
    vmovsd CONST_2_6(%rip), %xmm11
    vmulsd %xmm2, %xmm11, %xmm11
    vmovsd CONST_5_6(%rip), %xmm12
    vmulsd %xmm3, %xmm12, %xmm12
    vaddsd %xmm12, %xmm11, %xmm11
    vmovsd CONST_M1_6(%rip), %xmm12
    vmulsd %xmm4, %xmm12, %xmm12
    vaddsd %xmm12, %xmm11, %xmm11
    vmulsd %xmm8, %xmm11, %xmm11
    vmulsd %xmm9, %xmm11, %xmm11              # term3
    vaddsd %xmm11, %xmm10, %xmm10             # up_raw

    # up = f*up_raw + (1-f)*s2
    vmovsd CONST_1(%rip), %xmm11
    vsubsd %xmm5, %xmm11, %xmm11              # 1-f
    vmulsd %xmm5, %xmm10, %xmm10              # f*up_raw
    vmulsd %xmm11, %xmm2, %xmm11              # (1-f)*s2
    vaddsd %xmm11, %xmm10, %xmm10             # up

    # --- Compute um ---
    # Term1 = inv*a1*(-1/6*s0 + 5/6*s1 + 2/6*s2)
    vmovsd CONST_M1_6(%rip), %xmm11
    vmulsd %xmm0, %xmm11, %xmm11
    vmovsd CONST_5_6(%rip), %xmm12
    vmulsd %xmm1, %xmm12, %xmm12
    vaddsd %xmm12, %xmm11, %xmm11
    vmovsd CONST_2_6(%rip), %xmm12
    vmulsd %xmm2, %xmm12, %xmm12
    vaddsd %xmm12, %xmm11, %xmm11
    vmulsd %xmm6, %xmm11, %xmm11
    vmulsd %xmm9, %xmm11, %xmm11              # term1
    vmovsd %xmm11, %xmm12                     # um_acc = term1

    # Term2 = inv*a2*(2/6*s1 + 5/6*s2 -1/6*s3)
    vmovsd CONST_2_6(%rip), %xmm11
    vmulsd %xmm1, %xmm11, %xmm11
    vmovsd CONST_5_6(%rip), %xmm13
    vmulsd %xmm2, %xmm13, %xmm13
    vaddsd %xmm13, %xmm11, %xmm11
    vmovsd CONST_M1_6(%rip), %xmm13
    vmulsd %xmm3, %xmm13, %xmm13
    vaddsd %xmm13, %xmm11, %xmm11
    vmulsd %xmm7, %xmm11, %xmm11
    vmulsd %xmm9, %xmm11, %xmm11              # term2
    vaddsd %xmm11, %xmm12, %xmm12             # um_acc += term2

    # Term3 = inv*a3*(11/6*s2 -7/6*s3 + 2/6*s4)
    vmovsd CONST_11_6(%rip), %xmm11
    vmulsd %xmm2, %xmm11, %xmm11
    vmovsd CONST_M7_6(%rip), %xmm13
    vmulsd %xmm3, %xmm13, %xmm13
    vaddsd %xmm13, %xmm11, %xmm11
    vmovsd CONST_2_6(%rip), %xmm13
    vmulsd %xmm4, %xmm13, %xmm13
    vaddsd %xmm13, %xmm11, %xmm11
    vmulsd %xmm8, %xmm11, %xmm11
    vmulsd %xmm9, %xmm11, %xmm11              # term3
    vaddsd %xmm11, %xmm12, %xmm12             # um_raw

    # um = f*um_raw + (1-f)*s2
    vmovsd CONST_1(%rip), %xmm11
    vsubsd %xmm5, %xmm11, %xmm11              # 1-f
    vmulsd %xmm5, %xmm12, %xmm12              # f*um_raw
    vmulsd %xmm11, %xmm2, %xmm11              # (1-f)*s2
    vaddsd %xmm11, %xmm12, %xmm12             # um

    # Monotonicity fix: if (up-s2)*(s2-um) <= 0 then up=um=s2
    vsubsd %xmm2, %xmm10, %xmm11              # up - s2
    vsubsd %xmm12, %xmm2, %xmm13              # s2 - um
    vmulsd %xmm13, %xmm11, %xmm11             # product
    vxorpd %xmm13, %xmm13, %xmm13             # zero
    vucomisd %xmm13, %xmm11                   # compare product with 0
    jp .Lstore                                # unordered (NaN) -> skip fix
    jbe .Lmono_fix                            # <=0 -> fix
    jmp .Lstore
.Lmono_fix:
    vmovsd %xmm2, %xmm10                      # up = s2
    vmovsd %xmm2, %xmm12                      # um = s2
.Lstore:
    # Store up and um
    vmovsd %xmm10, (%r10,%rsi,8)              # qp
    vmovsd %xmm12, (%r11,%rsi,8)              # qm

    # Next v
    inc %rsi
    cmp $7, %rsi
    jne .Linner_loop

    # Clamp density (index 0) and pressure (index 4) for qp and qm
    vmovsd -8(%rbp), %xmm13                   # smalldens
    vmovsd -16(%rbp), %xmm14                  # smallpres

    # qp density
    vmovsd (%r10), %xmm10
    vmaxsd %xmm13, %xmm10, %xmm10
    vmovsd %xmm10, (%r10)
    # qp pressure
    vmovsd 32(%r10), %xmm10
    vmaxsd %xmm14, %xmm10, %xmm10
    vmovsd %xmm10, 32(%r10)
    # qm density
    vmovsd (%r11), %xmm10
    vmaxsd %xmm13, %xmm10, %xmm10
    vmovsd %xmm10, (%r11)
    # qm pressure
    vmovsd 32(%r11), %xmm10
    vmaxsd %xmm14, %xmm10, %xmm10
    vmovsd %xmm10, 32(%r11)

    # Next i
    inc %rdi
    cmp %r12, %rdi
    jne .Louter_loop

.Louter_end:
    # Epilogue
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size spark_weno, .-spark_weno
