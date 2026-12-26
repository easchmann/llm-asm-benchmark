.section .text
.globl spark_weno
.type spark_weno, @function
spark_weno:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Allocate stack space:
    # 160 bytes for xmm6-xmm15 (10 regs * 16)
    # 16 bytes for smalldens, smallpres
    # 112 bytes for left/right faces (14 doubles)
    # 24 bytes for c1, c2, c3
    # Total = 312, round up to 320 for 16-byte alignment
    subq    $320, %rsp

    # Save xmm6-xmm15 (callee-saved)
    movaps  %xmm6, 0(%rsp)
    movaps  %xmm7, 16(%rsp)
    movaps  %xmm8, 32(%rsp)
    movaps  %xmm9, 48(%rsp)
    movaps  %xmm10, 64(%rsp)
    movaps  %xmm11, 80(%rsp)
    movaps  %xmm12, 96(%rsp)
    movaps  %xmm13, 112(%rsp)
    movaps  %xmm14, 128(%rsp)
    movaps  %xmm15, 144(%rsp)

    # Store smalldens (xmm0) and smallpres (xmm1)
    movsd   %xmm0, 160(%rsp)
    movsd   %xmm1, 168(%rsp)

    # Move arguments to callee-saved registers
    movq    %rdi, %rbx        # n
    movq    %rsi, %r12        # q
    movq    %rdx, %r13        # flat
    movq    %rcx, %r14        # qm
    movq    %r8,  %r15        # qp

    # Set up running pointers
    movq    %r12, %r8         # q_ptr
    movq    %r13, %r9         # flat_ptr
    movq    %r14, %r10        # qm_ptr
    movq    %r15, %r11        # qp_ptr

.cell_loop:
    # Load flat[i] and compute 1 - flat[i]
    movsd   (%r9), %xmm0              # flat_i
    movsd   c_1(%rip), %xmm1
    subsd   %xmm0, %xmm1              # one_minus_flat = 1 - flat_i

    # Loop over 7 variables (v = 0..6)
    xorq    %rcx, %rcx
.var_loop:
    # Load s0..s4 for variable v
    # s0 = q_ptr[v], s1 = q_ptr[7+v], s2 = q_ptr[14+v], s3 = q_ptr[21+v], s4 = q_ptr[28+v]
    movsd   0(%r8, %rcx, 8), %xmm2    # s0
    movsd   56(%r8, %rcx, 8), %xmm3   # s1
    movsd   112(%r8, %rcx, 8), %xmm4  # s2
    movsd   168(%r8, %rcx, 8), %xmm5  # s3
    movsd   224(%r8, %rcx, 8), %xmm6  # s4

    # ---- Smoothness measures ----
    # b1 = 13/12*(s0 - 2*s1 + s2)^2 + 1/4*(s0 - 4*s1 + 3*s2)^2
    movapd  %xmm2, %xmm7              # tmp1 = s0
    movapd  %xmm3, %xmm8
    mulsd   c_2(%rip), %xmm8          # 2*s1
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7              # tmp1 = s0 - 2*s1 + s2

    movapd  %xmm2, %xmm8              # tmp2 = s0
    movapd  %xmm3, %xmm9
    mulsd   c_4(%rip), %xmm9          # 4*s1
    subsd   %xmm9, %xmm8
    movapd  %xmm4, %xmm9
    mulsd   c_3(%rip), %xmm9          # 3*s2
    addsd   %xmm9, %xmm8              # tmp2 = s0 - 4*s1 + 3*s2

    mulsd   %xmm7, %xmm7              # tmp1^2
    mulsd   %xmm8, %xmm8              # tmp2^2
    mulsd   c_13_12(%rip), %xmm7
    mulsd   c_1_4(%rip), %xmm8
    addsd   %xmm8, %xmm7              # xmm7 = b1

    # b2 = 13/12*(s1 - 2*s2 + s3)^2 + 1/4*(s1 - s3)^2
    movapd  %xmm3, %xmm8              # tmp1 = s1
    movapd  %xmm4, %xmm9
    mulsd   c_2(%rip), %xmm9          # 2*s2
    subsd   %xmm9, %xmm8
    addsd   %xmm5, %xmm8              # tmp1 = s1 - 2*s2 + s3

    movapd  %xmm3, %xmm9              # tmp2 = s1 - s3
    subsd   %xmm5, %xmm9

    mulsd   %xmm8, %xmm8
    mulsd   %xmm9, %xmm9
    mulsd   c_13_12(%rip), %xmm8
    mulsd   c_1_4(%rip), %xmm9
    addsd   %xmm9, %xmm8              # xmm8 = b2

    # b3 = 13/12*(s2 - 2*s3 + s4)^2 + 1/4*(3*s2 - 4*s3 + s4)^2
    movapd  %xmm4, %xmm9              # tmp1 = s2
    movapd  %xmm5, %xmm10
    mulsd   c_2(%rip), %xmm10         # 2*s3
    subsd   %xmm10, %xmm9
    addsd   %xmm6, %xmm9              # tmp1 = s2 - 2*s3 + s4

    movapd  %xmm4, %xmm10             # tmp2 = 3*s2
    mulsd   c_3(%rip), %xmm10
    movapd  %xmm5, %xmm11
    mulsd   c_4(%rip), %xmm11         # 4*s3
    subsd   %xmm11, %xmm10
    addsd   %xmm6, %xmm10             # tmp2 = 3*s2 - 4*s3 + s4

    mulsd   %xmm9, %xmm9
    mulsd   %xmm10, %xmm10
    mulsd   c_13_12(%rip), %xmm9
    mulsd   c_1_4(%rip), %xmm10
    addsd   %xmm10, %xmm9             # xmm9 = b3

    # tau = |b1 - b3|
    movapd  %xmm7, %xmm10
    subsd   %xmm9, %xmm10
    andpd   c_abs_mask(%rip), %xmm10  # xmm10 = tau

    # c1 = 1 + tau/(b1 + 1e-36)
    addsd   c_1e_36(%rip), %xmm7      # b1 + eps
    movapd  %xmm10, %xmm11
    divsd   %xmm7, %xmm11
    addsd   c_1(%rip), %xmm11         # xmm11 = c1

    # c2 = 1 + tau/(b2 + 1e-36)
    addsd   c_1e_36(%rip), %xmm8      # b2 + eps
    movapd  %xmm10, %xmm12
    divsd   %xmm8, %xmm12
    addsd   c_1(%rip), %xmm12         # xmm12 = c2

    # c3 = 1 + tau/(b3 + 1e-36)
    addsd   c_1e_36(%rip), %xmm9      # b3 + eps
    movapd  %xmm10, %xmm13
    divsd   %xmm9, %xmm13
    addsd   c_1(%rip), %xmm13         # xmm13 = c3

    # Save c1, c2, c3 to stack for later use in left weights
    movsd   %xmm11, 288(%rsp)
    movsd   %xmm12, 296(%rsp)
    movsd   %xmm13, 304(%rsp)

    # ---- Right face weights (0.1, 0.6, 0.3) ----
    mulsd   c_0_1(%rip), %xmm11       # w1 = 0.1*c1
    mulsd   c_0_6(%rip), %xmm12       # w2 = 0.6*c2
    mulsd   c_0_3(%rip), %xmm13       # w3 = 0.3*c3
    movapd  %xmm11, %xmm8
    addsd   %xmm12, %xmm8
    addsd   %xmm13, %xmm8             # xmm8 = sum
    divsd   %xmm8, %xmm11             # w1 /= sum
    divsd   %xmm8, %xmm12             # w2 /= sum
    divsd   %xmm8, %xmm13             # w3 /= sum

    # ---- Right face candidates ----
    # cand_r1 = (2*s0 - 7*s1 + 11*s2)/6
    movapd  %xmm2, %xmm8              # s0
    mulsd   c_2(%rip), %xmm8          # 2*s0
    movapd  %xmm3, %xmm9              # s1
    mulsd   c_7(%rip), %xmm9          # 7*s1
    subsd   %xmm9, %xmm8
    movapd  %xmm4, %xmm9              # s2
    mulsd   c_11(%rip), %xmm9         # 11*s2
    addsd   %xmm9, %xmm8
    mulsd   c_1_6(%rip), %xmm8        # cand_r1 in xmm8

    # cand_r2 = (-s1 + 5*s2 + 2*s3)/6
    movapd  %xmm3, %xmm9              # s1
    mulsd   c_neg1(%rip), %xmm9       # -s1
    movapd  %xmm4, %xmm10             # s2
    mulsd   c_5(%rip), %xmm10         # 5*s2
    addsd   %xmm10, %xmm9
    movapd  %xmm5, %xmm10             # s3
    mulsd   c_2(%rip), %xmm10         # 2*s3
    addsd   %xmm10, %xmm9
    mulsd   c_1_6(%rip), %xmm9        # cand_r2 in xmm9

    # cand_r3 = (2*s2 + 5*s3 - s4)/6
    movapd  %xmm4, %xmm10             # s2
    mulsd   c_2(%rip), %xmm10         # 2*s2
    movapd  %xmm5, %xmm14             # s3
    mulsd   c_5(%rip), %xmm14         # 5*s3
    addsd   %xmm14, %xmm10
    movapd  %xmm6, %xmm14             # s4
    mulsd   c_neg1(%rip), %xmm14      # -s4
    addsd   %xmm14, %xmm10
    mulsd   c_1_6(%rip), %xmm10       # cand_r3 in xmm10

    # right = w1*cand_r1 + w2*cand_r2 + w3*cand_r3
    mulsd   %xmm11, %xmm8
    mulsd   %xmm12, %xmm9
    mulsd   %xmm13, %xmm10
    addsd   %xmm9, %xmm8
    addsd   %xmm10, %xmm8             # xmm8 = right face
    movapd  %xmm8, %xmm9              # save right face in xmm9

    # ---- Left face weights (0.3, 0.6, 0.1) ----
    # Restore c1, c2, c3 from stack
    movsd   288(%rsp), %xmm11
    movsd   296(%rsp), %xmm12
    movsd   304(%rsp), %xmm13
    mulsd   c_0_3(%rip), %xmm11       # w1 = 0.3*c1
    mulsd   c_0_6(%rip), %xmm12       # w2 = 0.6*c2
    mulsd   c_0_1(%rip), %xmm13       # w3 = 0.1*c3
    movapd  %xmm11, %xmm8
    addsd   %xmm12, %xmm8
    addsd   %xmm13, %xmm8             # sum
    divsd   %xmm8, %xmm11
    divsd   %xmm8, %xmm12
    divsd   %xmm8, %xmm13             # weights in xmm11, xmm12, xmm13

    # ---- Left face candidates ----
    # cand_l1 = (-s0 + 5*s1 + 2*s2)/6
    movapd  %xmm2, %xmm8              # s0
    mulsd   c_neg1(%rip), %xmm8       # -s0
    movapd  %xmm3, %xmm9              # s1
    mulsd   c_5(%rip), %xmm9          # 5*s1
    addsd   %xmm9, %xmm8
    movapd  %xmm4, %xmm9              # s2
    mulsd   c_2(%rip), %xmm9          # 2*s2
    addsd   %xmm9, %xmm8
    mulsd   c_1_6(%rip), %xmm8        # cand_l1 in xmm8

    # cand_l2 = (2*s1 + 5*s2 - s3)/6
    movapd  %xmm3, %xmm9              # s1
    mulsd   c_2(%rip), %xmm9          # 2*s1
    movapd  %xmm4, %xmm10             # s2
    mulsd   c_5(%rip), %xmm10         # 5*s2
    addsd   %xmm10, %xmm9
    movapd  %xmm5, %xmm10             # s3
    mulsd   c_neg1(%rip), %xmm10      # -s3
    addsd   %xmm10, %xmm9
    mulsd   c_1_6(%rip), %xmm9        # cand_l2 in xmm9

    # cand_l3 = (11*s2 - 7*s3 + 2*s4)/6
    movapd  %xmm4, %xmm10             # s2
    mulsd   c_11(%rip), %xmm10        # 11*s2
    movapd  %xmm5, %xmm14             # s3
    mulsd   c_7(%rip), %xmm14         # 7*s3
    mulsd   c_neg1(%rip), %xmm14      # -7*s3
    addsd   %xmm14, %xmm10
    movapd  %xmm6, %xmm14             # s4
    mulsd   c_2(%rip), %xmm14         # 2*s4
    addsd   %xmm14, %xmm10
    mulsd   c_1_6(%rip), %xmm10       # cand_l3 in xmm10

    # left = w1*cand_l1 + w2*cand_l2 + w3*cand_l3
    mulsd   %xmm11, %xmm8
    mulsd   %xmm12, %xmm9
    mulsd   %xmm13, %xmm10
    addsd   %xmm9, %xmm8
    addsd   %xmm10, %xmm8             # xmm8 = left face

    # ---- Mix with flat ----
    # right_mixed = flat_i * right + (1-flat_i) * s2
    movapd  %xmm9, %xmm10             # right
    mulsd   %xmm0, %xmm10             # flat_i * right
    movapd  %xmm4, %xmm11             # s2
    mulsd   %xmm1, %xmm11             # (1-flat_i) * s2
    addsd   %xmm11, %xmm10            # right_mixed in xmm10

    # left_mixed = flat_i * left + (1-flat_i) * s2
    movapd  %xmm8, %xmm11             # left
    mulsd   %xmm0, %xmm11             # flat_i * left
    movapd  %xmm4, %xmm12             # s2
    mulsd   %xmm1, %xmm12             # (1-flat_i) * s2
    addsd   %xmm12, %xmm11            # left_mixed in xmm11

    # ---- Check if (right_mixed - s2)*(s2 - left_mixed) <= 0 ----
    movapd  %xmm10, %xmm12            # right_mixed
    subsd   %xmm4, %xmm12             # right_mixed - s2
    movapd  %xmm4, %xmm13             # s2
    subsd   %xmm11, %xmm13            # s2 - left_mixed
    mulsd   %xmm13, %xmm12            # product
    xorpd   %xmm13, %xmm13            # zero
    ucomisd %xmm13, %xmm12
    jbe     .set_to_s2                # if product <= 0, set faces to s2

    # Store mixed faces
    jmp     .store_faces

.set_to_s2:
    movapd  %xmm4, %xmm10             # right = s2
    movapd  %xmm4, %xmm11             # left = s2

.store_faces:
    # Store left and right to stack (faces area)
    # left at 176(%rsp) + v*8, right at 232(%rsp) + v*8
    movsd   %xmm11, 176(%rsp, %rcx, 8)
    movsd   %xmm10, 232(%rsp, %rcx, 8)

    incq    %rcx
    cmpq    $7, %rcx
    jne     .var_loop

    # ---- Clamp density (v=0) and pressure (v=4) ----
    # density left (176), density right (232)
    movsd   176(%rsp), %xmm14
    maxsd   160(%rsp), %xmm14         # smalldens
    movsd   %xmm14, 176(%rsp)

    movsd   232(%rsp), %xmm14
    maxsd   160(%rsp), %xmm14
    movsd   %xmm14, 232(%rsp)

    # pressure left (208), pressure right (264)
    movsd   208(%rsp), %xmm14
    maxsd   168(%rsp), %xmm14         # smallpres
    movsd   %xmm14, 208(%rsp)

    movsd   264(%rsp), %xmm14
    maxsd   168(%rsp), %xmm14
    movsd   %xmm14, 264(%rsp)

    # ---- Write to qm and qp ----
    xorq    %rcx, %rcx
.write_loop:
    movsd   176(%rsp, %rcx, 8), %xmm14
    movsd   %xmm14, (%r10, %rcx, 8)
    movsd   232(%rsp, %rcx, 8), %xmm14
    movsd   %xmm14, (%r11, %rcx, 8)
    incq    %rcx
    cmpq    $7, %rcx
    jne     .write_loop

    # Advance pointers for next cell
    addq    $56, %r8      # q_ptr += 7*8
    addq    $8,  %r9      # flat_ptr += 8
    addq    $56, %r10     # qm_ptr += 7*8
    addq    $56, %r11     # qp_ptr += 7*8

    decq    %rbx
    jnz     .cell_loop

    # Restore xmm6-xmm15
    movaps  0(%rsp), %xmm6
    movaps  16(%rsp), %xmm7
    movaps  32(%rsp), %xmm8
    movaps  48(%rsp), %xmm9
    movaps  64(%rsp), %xmm10
    movaps  80(%rsp), %xmm11
    movaps  96(%rsp), %xmm12
    movaps  112(%rsp), %xmm13
    movaps  128(%rsp), %xmm14
    movaps  144(%rsp), %xmm15

    # Restore stack and registers
    addq    $320, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size spark_weno, .-spark_weno

.section .rodata
.align 16
c_13_12:    .double 1.0833333333333333   # 13/12
c_1_4:      .double 0.25
c_1_6:      .double 0.16666666666666666  # 1/6
c_0_1:      .double 0.1
c_0_6:      .double 0.6
c_0_3:      .double 0.3
c_1e_36:    .double 1e-36
c_1:        .double 1.0
c_2:        .double 2.0
c_3:        .double 3.0
c_4:        .double 4.0
c_5:        .double 5.0
c_7:        .double 7.0
c_11:       .double 11.0
c_neg1:     .double -1.0
.align 16
c_abs_mask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
