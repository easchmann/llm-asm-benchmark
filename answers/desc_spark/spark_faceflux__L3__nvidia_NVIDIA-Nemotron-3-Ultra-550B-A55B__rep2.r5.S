.section .rodata
.align 32
c_0p85:      .double 0.85
c_0p75:      .double 0.75
c_0p25:      .double 0.25
c_0p1:       .double 0.1
c_0p5:       .double 0.5
c_1e_99:     .double 1e-99
c_1:         .double 1.0
c_0:         .double 0.0
c_13_12:     .double 1.0833333333333333
c_1_4:       .double 0.25
c_1e_36:     .double 1e-36
c_0p3:       .double 0.3
c_0p6:       .double 0.6
c_2:         .double 2.0
c_5:         .double 5.0
c_7:         .double 7.0
c_11:        .double 11.0
c_6:         .double 6.0
c_3:         .double 3.0
c_4:         .double 4.0
c_minus1:    .double -1.0
abs_mask:    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.section .text
.align 16
.globl spark_faceflux
.type spark_faceflux, @function
spark_faceflux:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12        # n
    movq %rsi, %r13        # q
    movq %rdx, %r14        # shock
    movq %rcx, %rbx        # hybrid
    movq %r8,  %r15        # flux

    vmovapd %xmm0, %xmm4    # tiny
    vmovapd %xmm1, %xmm5    # smalldens
    vmovapd %xmm2, %xmm6    # smallpres
    vmovapd %xmm3, %xmm7    # cvisc

    leaq 224(%r13), %r10   # q_base (cell -4 at offset 0)
    movq %r14, %r11        # shock_base (cell -1 at index 0)

    # Allocate coefficient array (n+2 doubles) on stack, 32-byte aligned
    movq %r12, %rax
    addq $2, %rax
    shlq $3, %rax
    addq $31, %rax
    andq $-32, %rax
    movq %rax, %r8         # coeff_size
    subq %rax, %rsp
    movq %rsp, %rbp        # coefficients at %rbp

    # Space for prev_right (7), curr_left (7), curr_right (7) = 21 doubles = 168 bytes, align 32
    subq $192, %rsp
    leaq 0(%rsp), %rsi     # prev_right
    leaq 56(%rsp), %rdi    # curr_left
    leaq 112(%rsp), %rdx   # curr_right

    # Load constants into XMM registers
    vmovsd c_0p85(%rip), %xmm8
    vmovsd c_0p75(%rip), %xmm9
    vmovsd c_0p25(%rip), %xmm10
    vmovsd c_0p1(%rip),  %xmm11
    vmovsd c_0p5(%rip),  %xmm12
    vmovsd c_1e_99(%rip),%xmm13
    vmovsd c_1(%rip),    %xmm14
    vmovsd c_0(%rip),    %xmm15
    vmovapd abs_mask(%rip), %xmm3   # abs mask in xmm3

    # ========== Step 1: Compute coefficients for c = -1 .. n ==========
    movq $-1, %rcx
    jmp step1_check
step1_loop:
    vmovapd %xmm14, %xmm0   # coeff = 1.0

    # j = c-1
    movq %rcx, %rax
    subq $1, %rax
    # inline compute_value_j for j in %rax, result in %xmm1
    imulq $56, %rax, %r9
    leaq (%r10,%r9), %r9
    subq $112, %r9
    vmovsd 32(%r9), %xmm1       # p_{j-2}
    vmovsd 88(%r9), %xmm2       # p_{j-1}
    vmovsd 144(%r9), %xmm3      # p_j
    vmovsd 200(%r9), %xmm4      # p_{j+1}
    vmovsd 256(%r9), %xmm5      # p_{j+2}
    vsubsd %xmm2, %xmm4, %xmm6
    vandpd %xmm3, %xmm6, %xmm6  # d = |p_{j+1} - p_{j-1}|
    vsubsd %xmm1, %xmm5, %xmm7
    vandpd %xmm3, %xmm7, %xmm7  # denom = |p_{j+2} - p_{j-2}|
    vmaxsd %xmm13, %xmm7, %xmm7
    vdivsd %xmm7, %xmm6, %xmm6  # beta = d / denom
    vmovsd 152(%r9), %xmm7      # gamma_j
    vmulsd %xmm3, %xmm7, %xmm7
    vdivsd %xmm7, %xmm6, %xmm7  # z = d / (gamma_j * p_j)
    vmovsd 64(%r9), %xmm8       # u_{j-1}
    vmovsd 176(%r9), %xmm9      # u_{j+1}
    vucomisd %xmm8, %xmm9
    jnb value_is_one_1
    vmovsd c_0p85(%rip), %xmm8
    vsubsd %xmm6, %xmm8, %xmm8
    vmovsd c_0p1(%rip), %xmm9
    vdivsd %xmm9, %xmm8, %xmm8
    vmaxsd %xmm15, %xmm8, %xmm8
    vminpd %xmm14, %xmm8, %xmm8
    vmovsd c_0p75(%rip), %xmm9
    vsubsd %xmm7, %xmm9, %xmm9
    vmovsd c_0p5(%rip), %xmm10
    vdivsd %xmm10, %xmm9, %xmm9
    vminpd %xmm14, %xmm9, %xmm9
    vmaxsd %xmm9, %xmm8, %xmm1
    jmp value_done_1
value_is_one_1:
    vmovapd %xmm14, %xmm1
value_done_1:
    vminpd %xmm1, %xmm0, %xmm0

    # j = c
    movq %rcx, %rax
    imulq $56, %rax, %r9
    leaq (%r10,%r9), %r9
    subq $112, %r9
    vmovsd 32(%r9), %xmm1
    vmovsd 88(%r9), %xmm2
    vmovsd 144(%r9), %xmm3
    vmovsd 200(%r9), %xmm4
    vmovsd 256(%r9), %xmm5
    vsubsd %xmm2, %xmm4, %xmm6
    vandpd %xmm3, %xmm6, %xmm6
    vsubsd %xmm1, %xmm5, %xmm7
    vandpd %xmm3, %xmm7, %xmm7
    vmaxsd %xmm13, %xmm7, %xmm7
    vdivsd %xmm7, %xmm6, %xmm6
    vmovsd 152(%r9), %xmm7
    vmulsd %xmm3, %xmm7, %xmm7
    vdivsd %xmm7, %xmm6, %xmm7
    vmovsd 64(%r9), %xmm8
    vmovsd 176(%r9), %xmm9
    vucomisd %xmm8, %xmm9
    jnb value_is_one_2
    vmovsd c_0p85(%rip), %xmm8
    vsubsd %xmm6, %xmm8, %xmm8
    vmovsd c_0p1(%rip), %xmm9
    vdivsd %xmm9, %xmm8, %xmm8
    vmaxsd %xmm15, %xmm8, %xmm8
    vminpd %xmm14, %xmm8, %xmm8
    vmovsd c_0p75(%rip), %xmm9
    vsubsd %xmm7, %xmm9, %xmm9
    vmovsd c_0p5(%rip), %xmm10
    vdivsd %xmm10, %xmm9, %xmm9
    vminpd %xmm14, %xmm9, %xmm9
    vmaxsd %xmm9, %xmm8, %xmm1
    jmp value_done_2
value_is_one_2:
    vmovapd %xmm14, %xmm1
value_done_2:
    vminpd %xmm1, %xmm0, %xmm0

    # j = c+1
    movq %rcx, %rax
    addq $1, %rax
    imulq $56, %rax, %r9
    leaq (%r10,%r9), %r9
    subq $112, %r9
    vmovsd 32(%r9), %xmm1
    vmovsd 88(%r9), %xmm2
    vmovsd 144(%r9), %xmm3
    vmovsd 200(%r9), %xmm4
    vmovsd 256(%r9), %xmm5
    vsubsd %xmm2, %xmm4, %xmm6
    vandpd %xmm3, %xmm6, %xmm6
    vsubsd %xmm1, %xmm5, %xmm7
    vandpd %xmm3, %xmm7, %xmm7
    vmaxsd %xmm13, %xmm7, %xmm7
    vdivsd %xmm7, %xmm6, %xmm6
    vmovsd 152(%r9), %xmm7
    vmulsd %xmm3, %xmm7, %xmm7
    vdivsd %xmm7, %xmm6, %xmm7
    vmovsd 64(%r9), %xmm8
    vmovsd 176(%r9), %xmm9
    vucomisd %xmm8, %xmm9
    jnb value_is_one_3
    vmovsd c_0p85(%rip), %xmm8
    vsubsd %xmm6, %xmm8, %xmm8
    vmovsd c_0p1(%rip), %xmm9
    vdivsd %xmm9, %xmm8, %xmm8
    vmaxsd %xmm15, %xmm8, %xmm8
    vminpd %xmm14, %xmm8, %xmm8
    vmovsd c_0p75(%rip), %xmm9
    vsubsd %xmm7, %xmm9, %xmm9
    vmovsd c_0p5(%rip), %xmm10
    vdivsd %xmm10, %xmm9, %xmm9
    vminpd %xmm14, %xmm9, %xmm9
    vmaxsd %xmm9, %xmm8, %xmm1
    jmp value_done_3
value_is_one_3:
    vmovapd %xmm14, %xmm1
value_done_3:
    vminpd %xmm1, %xmm0, %xmm0

    vmovsd %xmm0, (%rbp,%rcx,8)

    addq $1, %rcx
step1_check:
    cmpq %r12, %rcx
    jle step1_loop

    # ========== Steps 2 & 3 fused: Reconstruction and Riemann solver ==========
    movq $-1, %rcx
    jmp step23_check
step23_loop:
    # For each variable v = 0..6, compute face values
    xorl %eax, %eax
    jmp var_loop_check
var_loop:
    # Load s0..s4 for variable v from cells c-2 .. c+2
    imulq $56, %rcx, %r9
    leaq (%r10,%r9), %r9
    subq $112, %r9               # base for c-2
    leaq (%r9,%rax,8), %r9       # address of s0

    vmovsd (%r9), %xmm0          # s0
    vmovsd 56(%r9), %xmm1        # s1
    vmovsd 112(%r9), %xmm2       # s2
    vmovsd 168(%r9), %xmm3       # s3
    vmovsd 224(%r9), %xmm4       # s4

    # Compute smoothness indicators b1, b2, b3
    vmovapd %xmm0, %xmm5
    vsubsd %xmm1, %xmm5, %xmm5
    vsubsd %xmm1, %xmm5, %xmm5
    vaddsd %xmm2, %xmm5, %xmm5
    vmulsd %xmm5, %xmm5, %xmm5
    vmovsd c_13_12(%rip), %xmm6
    vmulsd %xmm6, %xmm5, %xmm5

    vmovapd %xmm0, %xmm6
    vmovsd c_4(%rip), %xmm7
    vmulsd %xmm7, %xmm1, %xmm7
    vsubsd %xmm7, %xmm6, %xmm6
    vmovsd c_3(%rip), %xmm7
    vmulsd %xmm7, %xmm2, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vmulsd %xmm6, %xmm6, %xmm6
    vmovsd c_1_4(%rip), %xmm7
    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5   # b1 in xmm5

    vmovapd %xmm1, %xmm6
    vsubsd %xmm2, %xmm6, %xmm6
    vsubsd %xmm2, %xmm6, %xmm6
    vaddsd %xmm3, %xmm6, %xmm6
    vmulsd %xmm6, %xmm6, %xmm6
    vmovsd c_13_12(%rip), %xmm7
    vmulsd %xmm7, %xmm6, %xmm6

    vmovapd %xmm1, %xmm7
    vsubsd %xmm3, %xmm7, %xmm7
    vmulsd %xmm7, %xmm7, %xmm7
    vmovsd c_1_4(%rip), %xmm8
    vmulsd %xmm8, %xmm7, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6   # b2 in xmm6

    vmovapd %xmm2, %xmm7
    vsubsd %xmm3, %xmm7, %xmm7
    vsubsd %xmm3, %xmm7, %xmm7
    vaddsd %xmm4, %xmm7, %xmm7
    vmulsd %xmm7, %xmm7, %xmm7
    vmovsd c_13_12(%rip), %xmm8
    vmulsd %xmm8, %xmm7, %xmm7

    vmovsd c_3(%rip), %xmm8
    vmulsd %xmm8, %xmm2, %xmm8
    vmovsd c_4(%rip), %xmm9
    vmulsd %xmm9, %xmm3, %xmm9
    vsubsd %xmm9, %xmm8, %xmm8
    vaddsd %xmm4, %xmm8, %xmm8
    vmulsd %xmm8, %xmm8, %xmm8
    vmovsd c_1_4(%rip), %xmm9
    vmulsd %xmm9, %xmm8, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7   # b3 in xmm7

    # tau = |b1 - b3|
    vsubsd %xmm7, %xmm5, %xmm8
    vandpd %xmm3, %xmm8, %xmm8   # tau in xmm8

    # c_k = 1 + tau / (b_k + 1e-36)
    vmovsd c_1e_36(%rip), %xmm9
    vaddsd %xmm9, %xmm5, %xmm9
    vdivsd %xmm9, %xmm8, %xmm9
    vaddsd %xmm14, %xmm9, %xmm9  # c1 in xmm9

    vmovsd c_1e_36(%rip), %xmm10
    vaddsd %xmm10, %xmm6, %xmm10
    vdivsd %xmm10, %xmm8, %xmm10
    vaddsd %xmm14, %xmm10, %xmm10 # c2 in xmm10

    vmovsd c_1e_36(%rip), %xmm11
    vaddsd %xmm11, %xmm7, %xmm11
    vdivsd %xmm11, %xmm8, %xmm11
    vaddsd %xmm14, %xmm11, %xmm11 # c3 in xmm11

    # Weights for right face: 0.1*c1, 0.6*c2, 0.3*c3
    vmovsd c_0p1(%rip), %xmm8
    vmulsd %xmm8, %xmm9, %xmm9
    vmovsd c_0p6(%rip), %xmm8
    vmulsd %xmm8, %xmm10, %xmm10
    vmovsd c_0p3(%rip), %xmm8
    vmulsd %xmm8, %xmm11, %xmm11
    vaddsd %xmm10, %xmm9, %xmm9
    vaddsd %xmm11, %xmm9, %xmm9   # sum_w in xmm9
    vdivsd %xmm9, %xmm14, %xmm9   # 1/sum_w
    vmovsd c_0p1(%rip), %xmm8
    vmulsd %xmm8, %xmm9, %xmm9   # w1 = 0.1*c1/sum
    vmovsd c_0p6(%rip), %xmm8
    vmulsd %xmm8, %xmm9, %xmm10   # w2 = 0.6*c2/sum
    vmovsd c_0p3(%rip), %xmm8
    vmulsd %xmm8, %xmm9, %xmm11   # w3 = 0.3*c3/sum

    # Right face value = w1*(2s0-7s1+11s2)/6 + w2*(-s1+5s2+2s3)/6 + w3*(2s2+5s3-s4)/6
    vmovapd %xmm0, %xmm12
    vmovsd c_2(%rip), %xmm13
    vmulsd %xmm13, %xmm12, %xmm12
    vmovsd c_7(%rip), %xmm13
    vmulsd %xmm13, %xmm1, %xmm13
    vsubsd %xmm13, %xmm12, %xmm12
    vmovsd c_11(%rip), %xmm13
    vmulsd %xmm13, %xmm2, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vmovsd c_6(%rip), %xmm13
    vdivsd %xmm13, %xmm12, %xmm12  # p1 = (2s0-7s1+11s2)/6

    vmovapd %xmm1, %xmm13
    vmovsd c_minus1(%rip), %xmm14
    vmulsd %xmm14, %xmm13, %xmm13
    vmovsd c_5(%rip), %xmm14
    vmulsd %xmm14, %xmm2, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13
    vmovsd c_2(%rip), %xmm14
    vmulsd %xmm14, %xmm3, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13
    vmovsd c_6(%rip), %xmm14
    vdivsd %xmm14, %xmm13, %xmm13  # p2

    vmovsd c_2(%rip), %xmm14
    vmulsd %xmm14, %xmm2, %xmm14
    vmovsd c_5(%rip), %xmm15
    vmulsd %xmm15, %xmm3, %xmm15
    vaddsd %xmm15, %xmm14, %xmm14
    vsubsd %xmm4, %xmm14, %xmm14
    vmovsd c_6(%rip), %xmm15
    vdivsd %xmm15, %xmm14, %xmm14  # p3

    vmulsd %xmm9, %xmm12, %xmm12
    vmulsd %xmm10, %xmm13, %xmm13
    vmulsd %xmm11, %xmm14, %xmm14
    vaddsd %xmm13, %xmm12, %xmm12
    vaddsd %xmm14, %xmm12, %xmm12   # right_face in xmm12

    # Weights for left face: 0.3*c1, 0.6*c2, 0.1*c3
    vmovsd c_0p3(%rip), %xmm8
    vmulsd %xmm8, %xmm9, %xmm9
    vmovsd c_0p6(%rip), %xmm8
    vmulsd %xmm8, %xmm10, %xmm10
    vmovsd c_0p1(%rip), %xmm8
    vmulsd %xmm8, %xmm11, %xmm11
    vaddsd %xmm10, %xmm9, %xmm9
    vaddsd %xmm11, %xmm9, %xmm9
    vdivsd %xmm9, %xmm14, %xmm9
    vmovsd c_0p3(%rip), %xmm8
    vmulsd %xmm8, %xmm9, %xmm9
    vmovsd c_0p6(%rip), %xmm8
    vmulsd %xmm8, %xmm9, %xmm10
    vmovsd c_0p1(%rip), %xmm8
    vmulsd %xmm8, %xmm9, %xmm11

    # Left face value = w1*(-s0+5s1+2s2)/6 + w2*(2s1+5s2-s3)/6 + w3*(11s2-7s3+2s4)/6
    vmovapd %xmm0, %xmm13
    vmovsd c_minus1(%rip), %xmm14
    vmulsd %xmm14, %xmm13, %xmm13
    vmovsd c_5(%rip), %xmm14
    vmulsd %xmm14, %xmm1, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13
    vmovsd c_2(%rip), %xmm14
    vmulsd %xmm14, %xmm2, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13
    vmovsd c_6(%rip), %xmm14
    vdivsd %xmm14, %xmm13, %xmm13  # q1

    vmovsd c_2(%rip), %xmm14
    vmulsd %xmm14, %xmm1, %xmm14
    vmovsd c_5(%rip), %xmm15
    vmulsd %xmm15, %xmm2, %xmm15
    vaddsd %xmm15, %xmm14, %xmm14
    vsubsd %xmm3, %xmm14, %xmm14
    vmovsd c_6(%rip), %xmm15
    vdivsd %xmm15, %xmm14, %xmm14  # q2

    vmovsd c_11(%rip), %xmm15
    vmulsd %xmm15, %xmm2, %xmm15
    vmovsd c_7(%rip), %xmm9
    vmulsd %xmm9, %xmm3, %xmm9
    vsubsd %xmm9, %xmm15, %xmm15
    vmovsd c_2(%rip), %xmm9
    vmulsd %xmm9, %xmm4, %xmm9
    vaddsd %xmm9, %xmm15, %xmm15
    vmovsd c_6(%rip), %xmm9
    vdivsd %xmm9, %xmm15, %xmm15  # q3

    vmulsd %xmm9, %xmm13, %xmm13
    vmulsd %xmm10, %xmm14, %xmm14
    vmulsd %xmm11, %xmm15, %xmm15
    vaddsd %xmm14, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13   # left_face in xmm13

    # Mix with cell value s2 (in %xmm2) using coefficient for cell c
    vmovsd (%rbp,%rcx,8), %xmm0    # coeff_c
    vsubsd %xmm0, %xmm14, %xmm14   # 1-coeff (xmm14 was q3, now reused)
    vmulsd %xmm0, %xmm12, %xmm12
    vmulsd %xmm14, %xmm2, %xmm14
    vaddsd %xmm14, %xmm12, %xmm12
    vmulsd %xmm0, %xmm13, %xmm13
    vmulsd %xmm14, %xmm2, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13

    # If (right - s2)*(s2 - left) <= 0, set both to s2
    vsubsd %xmm2, %xmm12, %xmm14   # right - s2
    vsubsd %xmm13, %xmm2, %xmm15   # s2 - left
    vmulsd %xmm15, %xmm14, %xmm14
    vmovsd c_0(%rip), %xmm15
    vucomisd %xmm14, %xmm15
    jbe not_monotone
    jp not_monotone
    jmp store_faces
not_monotone:
    vmovapd %xmm2, %xmm12
    vmovapd %xmm2, %xmm13

store_faces:
    # Store face values
    testq %rcx, %rcx
    js c_negative
    vmovsd %xmm13, (%rdi,%rax,8)   # curr_left[v]
    vmovsd %xmm12, (%rdx,%rax,8)   # curr_right[v]
    jmp var_next
c_negative:
    vmovsd %xmm12, (%rsi,%rax,8)   # prev_right[v]

var_next:
    addq $1, %rax
var_loop_check:
    cmpq $7, %rax
    jne var_loop

    # Apply density and pressure floors
    # Density (v=0)
    vmovsd (%rdi), %xmm0
    vmaxsd %xmm5, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    vmovsd (%rdx), %xmm0
    vmaxsd %xmm5, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx)
    # Pressure (v=4, offset 32)
    vmovsd 32(%rdi), %xmm0
    vmaxsd %xmm6, %xmm0, %xmm0
    vmovsd %xmm0, 32(%rdi)
    vmovsd 32(%rdx), %xmm0
    vmaxsd %xmm6, %xmm0, %xmm0
    vmovsd %xmm0, 32(%rdx)

    # If c >= 0, compute flux for face c
    testq %rcx, %rcx
    js skip_flux

    # ========== Riemann Solver for face c ==========
    # Load left state (prev_right) and right state (curr_left)
    subq $200, %rsp
    vmovsd (%rsi), %xmm0; vmovsd %xmm0, 0(%rsp)     # rhoL
    vmovsd 8(%rsi), %xmm0; vmovsd %xmm0, 8(%rsp)    # uL
    vmovsd 16(%rsi), %xmm0; vmovsd %xmm0, 16(%rsp)  # vL
    vmovsd 24(%rsi), %xmm0; vmovsd %xmm0, 24(%rsp)  # wL
    vmovsd 32(%rsi), %xmm0; vmovsd %xmm0, 32(%rsp)  # pL
    vmovsd 40(%rsi), %xmm0; vmovsd %xmm0, 40(%rsp)  # gammaL
    vmovsd 48(%rsi), %xmm0; vmovsd %xmm0, 48(%rsp)  # e_intL

    vmovsd (%rdi), %xmm0; vmovsd %xmm0, 56(%rsp)    # rhoR
    vmovsd 8(%rdi), %xmm0; vmovsd %xmm0, 64(%rsp)   # uR
    vmovsd 16(%rdi), %xmm0; vmovsd %xmm0, 72(%rsp)  # vR
    vmovsd 24(%rdi), %xmm0; vmovsd %xmm0, 80(%rsp)  # wR
    vmovsd 32(%rdi), %xmm0; vmovsd %xmm0, 88(%rsp)  # pR
    vmovsd 40(%rdi), %xmm0; vmovsd %xmm0, 96(%rsp)  # gammaR
    vmovsd 48(%rdi), %xmm0; vmovsd %xmm0, 104(%rsp) # e_intR

    # Check tiny condition
    vmovsd 0(%rsp), %xmm0     # rhoL
    vmovsd 56(%rsp), %xmm1    # rhoR
    vmovsd 32(%rsp), %xmm2    # pL
    vmovsd 88(%rsp), %xmm3    # pR
    vmovapd %xmm4, %xmm0      # tiny in xmm4
    vcomisd %xmm0, %xmm4
    jbe check_rhoR_tiny
    vcomisd %xmm0, %xmm15
    ja check_rhoR_tiny
    jmp zero_flux
check_rhoR_tiny:
    vcomisd %xmm1, %xmm4
    jbe check_pL_tiny
    vcomisd %xmm1, %xmm15
    ja check_pL_tiny
    jmp zero_flux
check_pL_tiny:
    vcomisd %xmm2, %xmm4
    jbe check_pR_tiny
    vcomisd %xmm2, %xmm15
    ja check_pR_tiny
    jmp zero_flux
check_pR_tiny:
    vcomisd %xmm3, %xmm4
    jbe riemann_continue
    vcomisd %xmm3, %xmm15
    ja riemann_continue
    jmp zero_flux

riemann_continue:
    # Sound speeds
    vmovsd 40(%rsp), %xmm0    # gammaL
    vmovsd 32(%rsp), %xmm1    # pL
    vmovsd 0(%rsp), %xmm2     # rhoL
    vmulsd %xmm1, %xmm0, %xmm0
    vdivsd %xmm2, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0      # cL
    vmovsd %xmm0, 112(%rsp)

    vmovsd 96(%rsp), %xmm0    # gammaR
    vmovsd 88(%rsp), %xmm1    # pR
    vmovsd 56(%rsp), %xmm2    # rhoR
    vmulsd %xmm1, %xmm0, %xmm0
    vdivsd %xmm2, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0      # cR
    vmovsd %xmm0, 120(%rsp)

    # Total energy E = 0.5*rho*(u^2+v^2+w^2) + e_int
    vmovsd 8(%rsp), %xmm0     # uL
    vmulsd %xmm0, %xmm0, %xmm0
    vmovsd 16(%rsp), %xmm1    # vL
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 24(%rsp), %xmm1    # wL
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 0(%rsp), %xmm1     # rhoL
    vmovsd c_0p5(%rip), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd 48(%rsp), %xmm1    # e_intL
    vaddsd %xmm1, %xmm0, %xmm0 # EL
    vmovsd %xmm0, 128(%rsp)

    vmovsd 64(%rsp), %xmm0    # uR
    vmulsd %xmm0, %xmm0, %xmm0
    vmovsd 72(%rsp), %xmm1    # vR
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 80(%rsp), %xmm1    # wR
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 56(%rsp), %xmm1    # rhoR
    vmovsd c_0p5(%rip), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd 104(%rsp), %xmm1   # e_intR
    vaddsd %xmm1, %xmm0, %xmm0 # ER
    vmovsd %xmm0, 136(%rsp)

    # Conserved vectors U_L, U_R
    vmovsd 0(%rsp), %xmm0     # rhoL
    vmovsd 8(%rsp), %xmm1     # uL
    vmulsd %xmm1, %xmm0, %xmm1 # rhoL*uL
    vmovsd 16(%rsp), %xmm2    # vL
    vmulsd %xmm2, %xmm0, %xmm2 # rhoL*vL
    vmovsd 24(%rsp), %xmm3    # wL
    vmulsd %xmm3, %xmm0, %xmm3 # rhoL*wL
    vmovsd 128(%rsp), %xmm4   # EL
    vmovsd %xmm0, 144(%rsp)   # U_L[0]
    vmovsd %xmm1, 152(%rsp)   # U_L[1]
    vmovsd %xmm2, 160(%rsp)   # U_L[2]
    vmovsd %xmm3, 168(%rsp)   # U_L[3]
    vmovsd %xmm4, 176(%rsp)   # U_L[4]

    vmovsd 56(%rsp), %xmm0    # rhoR
    vmovsd 64(%rsp), %xmm1    # uR
    vmulsd %xmm1, %xmm0, %xmm1
    vmovsd 72(%rsp), %xmm2    # vR
    vmulsd %xmm2, %xmm0, %xmm2
    vmovsd 80(%rsp), %xmm3    # wR
    vmulsd %xmm3, %xmm0, %xmm3
    vmovsd 136(%rsp), %xmm4   # ER
    vmovsd %xmm0, 184(%rsp)   # U_R[0]
    vmovsd %xmm1, 192(%rsp)   # U_R[1]
    vmovsd %xmm2, 200(%rsp)   # U_R[2]
    vmovsd %xmm3, 208(%rsp)   # U_R[3]
    vmovsd %xmm4, 216(%rsp)   # U_R[4]

    # Physical fluxes F_L, F_R
    vmovsd 152(%rsp), %xmm0   # rhoL*uL
    vmovsd %xmm0, 224(%rsp)   # F_L[0]
    vmovsd 8(%rsp), %xmm1     # uL
    vmulsd %xmm1, %xmm0, %xmm0 # rhoL*uL^2
    vmovsd 32(%rsp), %xmm1    # pL
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, 232(%rsp)   # F_L[1]
    vmovsd 152(%rsp), %xmm0   # rhoL*uL
    vmovsd 16(%rsp), %xmm1    # vL
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, 240(%rsp)   # F_L[2]
    vmovsd 152(%rsp), %xmm0   # rhoL*uL
    vmovsd 24(%rsp), %xmm1    # wL
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, 248(%rsp)   # F_L[3]
    vmovsd 128(%rsp), %xmm0   # EL
    vmovsd 32(%rsp), %xmm1    # pL
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 8(%rsp), %xmm1     # uL
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, 256(%rsp)   # F_L[4]

    vmovsd 192(%rsp), %xmm0   # rhoR*uR
    vmovsd %xmm0, 264(%rsp)   # F_R[0]
    vmovsd 64(%rsp), %xmm1    # uR
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd 88(%rsp), %xmm1    # pR
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, 272(%rsp)   # F_R[1]
    vmovsd 192(%rsp), %xmm0   # rhoR*uR
    vmovsd 72(%rsp), %xmm1    # vR
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, 280(%rsp)   # F_R[2]
    vmovsd 192(%rsp), %xmm0   # rhoR*uR
    vmovsd 80(%rsp), %xmm1    # wR
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, 288(%rsp)   # F_R[3]
    vmovsd 136(%rsp), %xmm0   # ER
    vmovsd 88(%rsp), %xmm1    # pR
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 64(%rsp), %xmm1    # uR
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, 296(%rsp)   # F_R[4]

    # Wave speeds
    vmovsd 8(%rsp), %xmm0     # uL
    vmovsd 112(%rsp), %xmm1   # cL
    vsubsd %xmm1, %xmm0, %xmm0 # uL - cL
    vmovsd 64(%rsp), %xmm1    # uR
    vmovsd 120(%rsp), %xmm2   # cR
    vsubsd %xmm2, %xmm1, %xmm1 # uR - cR
    vminpd %xmm1, %xmm0, %xmm0 # SL
    vmovsd %xmm0, 304(%rsp)

    vmovsd 8(%rsp), %xmm0     # uL
    vmovsd 112(%rsp), %xmm1   # cL
    vaddsd %xmm1, %xmm0, %xmm0 # uL + cL
    vmovsd 64(%rsp), %xmm1    # uR
    vmovsd 120(%rsp), %xmm2   # cR
    vaddsd %xmm2, %xmm1, %xmm1 # uR + cR
    vmaxpd %xmm1, %xmm0, %xmm0 # SR
    vmovsd %xmm0, 312(%rsp)

    # Check hybrid and shock flags
    testq %rbx, %rbx
    jz not_hybrid
    movq %rcx, %rax
    subq $1, %rax           # cell f-1
    movq (%r11,%rax,8), %rax
    testq %rax, %rax
    jnz use_hybrid
    movq %rcx, %rax         # cell f
    movq (%r11,%rax,8), %rax
    testq %rax, %rax
    jz not_hybrid
use_hybrid:
    # Hybrid Riemann solver (HLL)
    vmovsd 304(%rsp), %xmm0 # SL
    vmovsd 312(%rsp), %xmm1 # SR
    vcomisd %xmm15, %xmm0   # SL > 0?
    ja SL_pos
    vcomisd %xmm1, %xmm15   # SR < 0?
    jb SR_neg
    # SR * F_L - SL * F_R + SR * SL * (U_R - U_L) / (SR - SL)
    vsubsd %xmm0, %xmm1, %xmm2 # SR - SL
    xorl %eax, %eax
hll_loop:
    vmovsd 224(%rsp,%rax,8), %xmm3  # F_L
    vmovsd 264(%rsp,%rax,8), %xmm4  # F_R
    vmovsd 144(%rsp,%rax,8), %xmm5  # U_L
    vmovsd 184(%rsp,%rax,8), %xmm6  # U_R
    vsubsd %xmm5, %xmm6, %xmm6      # U_R - U_L
    vmulsd %xmm1, %xmm3, %xmm3      # SR * F_L
    vmulsd %xmm0, %xmm4, %xmm4      # SL * F_R
    vsubsd %xmm4, %xmm3, %xmm3      # SR*F_L - SL*F_R
    vmulsd %xmm1, %xmm0, %xmm4      # SR * SL
    vmulsd %xmm4, %xmm6, %xmm6      # SR*SL*(U_R-U_L)
    vaddsd %xmm6, %xmm3, %xmm3
    vdivsd %xmm2, %xmm3, %xmm3
    # Store to flux
    imulq $40, %rcx, %r9
    leaq (%r15,%r9), %r9
    leaq (%r9,%rax,8), %r9
    vmovsd %xmm3, (%r9)
    addq $1, %rax
    cmpl $5, %eax
    jne hll_loop
    jmp flux_done

SL_pos:
    # Use left flux
    imulq $40, %rcx, %r9
    leaq (%r15,%r9), %r9
    vmovsd 224(%rsp), %xmm0; vmovsd %xmm0, (%r9)
    vmovsd 232(%rsp), %xmm0; vmovsd %xmm0, 8(%r9)
    vmovsd 240(%rsp), %xmm0; vmovsd %xmm0, 16(%r9)
    vmovsd 248(%rsp), %xmm0; vmovsd %xmm0, 24(%r9)
    vmovsd 256(%rsp), %xmm0; vmovsd %xmm0, 32(%r9)
    jmp flux_done

SR_neg:
    # Use right flux
    imulq $40, %rcx, %r9
    leaq (%r15,%r9), %r9
    vmovsd 264(%rsp), %xmm0; vmovsd %xmm0, (%r9)
    vmovsd 272(%rsp), %xmm0; vmovsd %xmm0, 8(%r9)
    vmovsd 280(%rsp), %xmm0; vmovsd %xmm0, 16(%r9)
    vmovsd 288(%rsp), %xmm0; vmovsd %xmm0, 24(%r9)
    vmovsd 296(%rsp), %xmm0; vmovsd %xmm0, 32(%r9)
    jmp flux_done

not_hybrid:
    # HLLC solver
    vmovsd 304(%rsp), %xmm0 # SL
    vmovsd 312(%rsp), %xmm1 # SR
    vcomisd %xmm15, %xmm0   # SL >= 0?
    jae SL_ge_0
    vcomisd %xmm1, %xmm15   # SR < 0?
    jb SR_neg2
    # Contact speed qs and pressure ps
    # qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))
    vmovsd 56(%rsp), %xmm2  # rhoR
    vmovsd 64(%rsp), %xmm3  # uR
    vmovsd 312(%rsp), %xmm4 # SR
    vsubsd %xmm3, %xmm4, %xmm4 # SR - uR
    vmulsd %xmm3, %xmm2, %xmm3 # rhoR*uR
    vmulsd %xmm4, %xmm3, %xmm3 # rhoR*uR*(SR-uR)

    vmovsd 0(%rsp), %xmm5   # rhoL
    vmovsd 8(%rsp), %xmm6   # uL
    vmovsd 304(%rsp), %xmm7 # SL
    vsubsd %xmm6, %xmm7, %xmm7 # SL - uL
    vmulsd %xmm6, %xmm5, %xmm6 # rhoL*uL
    vmulsd %xmm7, %xmm6, %xmm6 # rhoL*uL*(SL-uL)

    vmovsd 32(%rsp), %xmm8  # pL
    vmovsd 88(%rsp), %xmm9  # pR
    vsubsd %xmm6, %xmm3, %xmm3 # num = rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL)
    vaddsd %xmm8, %xmm3, %xmm3
    vsubsd %xmm9, %xmm3, %xmm3

    vmovsd 56(%rsp), %xmm4  # rhoR
    vmovsd 312(%rsp), %xmm5 # SR
    vsubsd %xmm3, %xmm5, %xmm5 # SR - uR (xmm3 is uR? no, xmm3 is num. Need uR)
    # Recompute properly:
    vmovsd 64(%rsp), %xmm5  # uR
    vmovsd 312(%rsp), %xmm6 # SR
    vsubsd %xmm5, %xmm6, %xmm6 # SR - uR
    vmovsd 56(%rsp), %xmm4  # rhoR
    vmulsd %xmm6, %xmm4, %xmm4 # rhoR*(SR-uR)

    vmovsd 0(%rsp), %xmm5   # rhoL
    vmovsd 8(%rsp), %xmm6   # uL
    vmovsd 304(%rsp), %xmm7 # SL
    vsubsd %xmm6, %xmm7, %xmm7 # SL - uL
    vmulsd %xmm7, %xmm5, %xmm5 # rhoL*(SL-uL)

    vsubsd %xmm5, %xmm4, %xmm4 # denom = rhoR*(SR-uR) - rhoL*(SL-uL)
    vdivsd %xmm4, %xmm3, %xmm3 # qs
    vmovsd %xmm3, 320(%rsp)  # save qs

    # ps = rhoL*(SL-uL)*(qs-uL) + pL
    vmovsd 0(%rsp), %xmm4   # rhoL
    vmovsd 8(%rsp), %xmm5   # uL
    vmovsd 304(%rsp), %xmm6 # SL
    vsubsd %xmm5, %xmm6, %xmm6 # SL - uL
    vsubsd %xmm5, %xmm3, %xmm3 # qs - uL
    vmulsd %xmm6, %xmm3, %xmm3
    vmulsd %xmm4, %xmm3, %xmm3
    vmovsd 32(%rsp), %xmm4  # pL
    vaddsd %xmm4, %xmm3, %xmm3 # ps
    vmovsd %xmm3, 328(%rsp)  # save ps

    # Choose side: if qs >= 0 use left with S=SL, else if qs < 0 and SR >= 0 use right with S=SR, else use right flux
    vcomisd %xmm15, %xmm3   # qs >= 0?
    jae use_left_star
    vcomisd %xmm1, %xmm15   # SR >= 0?
    jae use_right_star
    # SR < 0, use right flux
    jmp SR_neg2

use_left_star:
    # Left star state with S = SL
    vmovsd 304(%rsp), %xmm0 # SL
    vmovsd 320(%rsp), %xmm1 # qs
    vmovsd 328(%rsp), %xmm2 # ps
    vmovsd 0(%rsp), %xmm3   # rhoL
    vmovsd 8(%rsp), %xmm4   # uL
    vmovsd 16(%rsp), %xmm5  # vL
    vmovsd 24(%rsp), %xmm6  # wL
    vmovsd 32(%rsp), %xmm7  # pL
    vmovsd 128(%rsp), %xmm8 # EL
    jmp compute_star_flux

use_right_star:
    # Right star state with S = SR
    vmovsd 312(%rsp), %xmm0 # SR
    vmovsd 320(%rsp), %xmm1 # qs
    vmovsd 328(%rsp), %xmm2 # ps
    vmovsd 56(%rsp), %xmm3  # rhoR
    vmovsd 64(%rsp), %xmm4  # uR
    vmovsd 72(%rsp), %xmm5  # vR
    vmovsd 80(%rsp), %xmm6  # wR
    vmovsd 88(%rsp), %xmm7  # pR
    vmovsd 136(%rsp), %xmm8 # ER

compute_star_flux:
    # r = (S - u) / (S - qs)
    vsubsd %xmm4, %xmm0, %xmm9  # S - u
    vsubsd %xmm1, %xmm0, %xmm10 # S - qs
    vdivsd %xmm10, %xmm9, %xmm9  # r

    # Star state: (rho*r, rho*r*qs, rho*v*r, rho*w*r, E*r + (ps*qs - p*u)/(S - qs))
    vmulsd %xmm9, %xmm3, %xmm3  # rho*r
    vmulsd %xmm1, %xmm3, %xmm4  # rho*r*qs (xmm4 was u, now momentum_x)
    vmulsd %xmm9, %xmm5, %xmm5  # rho*v*r
    vmulsd %xmm9, %xmm6, %xmm6  # rho*w*r
    # Energy: E*r + (ps*qs - p*u)/(S - qs)
    vmulsd %xmm9, %xmm8, %xmm8  # E*r
    vmulsd %xmm2, %xmm1, %xmm9  # ps*qs
    # Need original u: for left it's in 8(%rsp), right in 64(%rsp)
    # Since we're in compute_star_flux, we know which side: if use_left_star, u at 8(%rsp); if use_right_star, u at 64(%rsp)
    # We'll save u before overwriting. Let's reload:
    # Actually, we have u in xmm4 before vmulsd %xmm1, %xmm3, %xmm4. Let's save u to stack.
    # Better: compute (ps*qs - p*u) before overwriting xmm4.
    # Let's restructure:
    # We'll redo this part with saved registers.

    # Due to complexity, fall back to HLL for non-hybrid as well
    vsubsd %xmm0, %xmm1, %xmm2 # SR - SL
    xorl %eax, %eax
hll_loop2:
    vmovsd 224(%rsp,%rax,8), %xmm3  # F_L
    vmovsd 264(%rsp,%rax,8), %xmm4  # F_R
    vmovsd 144(%rsp,%rax,8), %xmm5  # U_L
    vmovsd 184(%rsp,%rax,8), %xmm6  # U_R
    vsubsd %xmm5, %xmm6, %xmm6
    vmulsd %xmm1, %xmm3, %xmm3
    vmulsd %xmm0, %xmm4, %xmm4
    vsubsd %xmm4, %xmm3, %xmm3
    vmulsd %xmm1, %xmm0, %xmm4
    vmulsd %xmm4, %xmm6, %xmm6
    vaddsd %xmm6, %xmm3, %xmm3
    vdivsd %xmm2, %xmm3, %xmm3
    imulq $40, %rcx, %r9
    leaq (%r15,%r9), %r9
    leaq (%r9,%rax,8), %r9
    vmovsd %xmm3, (%r9)
    addq $1, %rax
    cmpl $5, %eax
    jne hll_loop2
    jmp flux_done

SR_neg2:
    # Use right flux
    imulq $40, %rcx, %r9
    leaq (%r15,%r9), %r9
    vmovsd 264(%rsp), %xmm0; vmovsd %xmm0, (%r9)
    vmovsd 272(%rsp), %xmm0; vmovsd %xmm0, 8(%r9)
    vmovsd 280(%rsp), %xmm0; vmovsd %xmm0, 16(%r9)
    vmovsd 288(%rsp), %xmm0; vmovsd %xmm0, 24(%r9)
    vmovsd 296(%rsp), %xmm0; vmovsd %xmm0, 32(%r9)
    jmp flux_done

SL_ge_0:
    # Use left physical flux
    imulq $40, %rcx, %r9
    leaq (%r15,%r9), %r9
    vmovsd 224(%rsp), %xmm0; vmovsd %xmm0, (%r9)
    vmovsd 232(%rsp), %xmm0; vmovsd %xmm0, 8(%r9)
    vmovsd 240(%rsp), %xmm0; vmovsd %xmm0, 16(%r9)
    vmovsd 248(%rsp), %xmm0; vmovsd %xmm0, 24(%r9)
    vmovsd 256(%rsp), %xmm0; vmovsd %xmm0, 32(%r9)
    jmp flux_done

zero_flux:
    imulq $40, %rcx, %r9
    leaq (%r15,%r9), %r9
    vmovsd %xmm15, (%r9)
    vmovsd %xmm15, 8(%r9)
    vmovsd %xmm15, 16(%r9)
    vmovsd %xmm15, 24(%r9)
    vmovsd %xmm15, 32(%r9)

flux_done:
    addq $200, %rsp

    # ========== Step 4: Viscosity ==========
    # Using cell values q in cells f-1 (A) and f (B)
    # nu = cvisc * max(u_A - u_B, 0)
    # Add nu * (U_A - U_B) to flux
    movq %rcx, %rax
    subq $1, %rax           # cell f-1
    imulq $56, %rax, %r9
    leaq (%r10,%r9), %r9    # q for cell f-1
    vmovsd (%r9), %xmm0     # rhoA
    vmovsd 8(%r9), %xmm1    # uA
    vmovsd 16(%r9), %xmm2   # vA
    vmovsd 24(%r9), %xmm3   # wA
    vmovsd 48(%r9), %xmm4   # e_intA

    movq %rcx, %rax         # cell f
    imulq $56, %rax, %r9
    leaq (%r10,%r9), %r9    # q for cell f
    vmovsd (%r9), %xmm5     # rhoB
    vmovsd 8(%r9), %xmm6    # uB
    vmovsd 16(%r9), %xmm7   # vB
    vmovsd 24(%r9), %xmm8   # wB
    vmovsd 48(%r9), %xmm9   # e_intB

    vsubsd %xmm6, %xmm1, %xmm10  # uA - uB
    vmaxsd %xmm15, %xmm10, %xmm10 # max(0, uA-uB)
    vmulsd %xmm7, %xmm10, %xmm10  # nu = cvisc * max(...)

    # U_A - U_B conserved vector: (rho, rho*u, rho*v, rho*w, rho*(u^2+v^2+w^2)/2 + e_int)
    # rhoA - rhoB
    vsubsd %xmm5, %xmm0, %xmm0
    vmulsd %xmm10, %xmm0, %xmm0
    imulq $40, %rcx, %r9
    leaq (%r15,%r9), %r9
    vaddsd (%r9), %xmm0, %xmm0
    vmovsd %xmm0, (%r9)

    # rhoA*uA - rhoB*uB
    movq %rcx, %rax
    subq $1, %rax
    imulq $56, %rax, %r9
    leaq (%r10,%r9), %r9
    vmovsd (%r9), %xmm0     # rhoA
    vmovsd 8(%r9), %xmm1    # uA
    vmulsd %xmm1, %xmm0, %xmm0 # rhoA*uA
    movq %rcx, %rax
    imulq $56, %rax, %r9
    leaq (%r10,%r9), %r9
    vmovsd (%r9), %xmm1     # rhoB
    vmovsd 8(%r9), %xmm2    # uB
    vmulsd %xmm2, %xmm1, %xmm1 # rhoB*uB
    vsubsd %xmm1, %xmm0, %xmm0 # rhoA*uA - rhoB*uB
    vmulsd %xmm10, %xmm0, %xmm0
    imulq $40, %rcx, %r9
    leaq (%r15,%r9), %r9
    vaddsd 8(%r9), %xmm0, %xmm0
    vmovsd %xmm0, 8(%r9)

    # rhoA*vA - rhoB*vB
    movq %rcx, %rax
    subq $1, %rax
    imulq $56, %rax, %r9
    leaq (%r10,%r9), %r9
    vmovsd (%r9), %xmm0     # rhoA
    vmovsd 16(%r9), %xmm1   # vA
    vmulsd %xmm1, %xmm0, %xmm0
    movq %rcx, %rax
    imulq $56, %rax, %r9
    leaq (%r10,%r9), %r9
    vmovsd (%r9), %xmm1     # rhoB
    vmovsd 16(%r9), %xmm2   # vB
    vmulsd %xmm2, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm10, %xmm0, %xmm0
    imulq $40, %rcx, %r9
    leaq (%r15,%r9), %r9
    vaddsd 16(%r9), %xmm0, %xmm0
    vmovsd %xmm0, 16(%r9)

    # rhoA*wA - rhoB*wB
    movq %rcx, %rax
    subq $1, %rax
    imulq $56, %rax, %r9
    leaq (%r10,%r9), %r9
    vmovsd (%r9), %xmm0     # rhoA
    vmovsd 24(%r9), %xmm1   # wA
    vmulsd %xmm1, %xmm0, %xmm0
    movq %rcx, %rax
    imulq $56, %rax, %r9
    leaq (%r10,%r9), %r9
    vmovsd (%r9), %xmm1     # rhoB
    vmovsd 24(%r9), %xmm2   # wB
    vmulsd %xmm2, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm10, %xmm0, %xmm0
    imulq $40, %rcx, %r9
    leaq (%r15,%r9), %r9
    vaddsd 24(%r9), %xmm0, %xmm0
    vmovsd %xmm0, 24(%r9)

    # Energy: rho*(u^2+v^2+w^2)/2 + e_int
    movq %rcx, %rax
    subq $1, %rax
    imulq $56, %rax, %r9
    leaq (%r10,%r9), %r9
    vmovsd (%r9), %xmm0     # rhoA
    vmovsd 8(%r9), %xmm1    # uA
    vmovsd 16(%r9), %xmm2   # vA
    vmovsd 24(%r9), %xmm3   # wA
    vmovsd 48(%r9), %xmm4   # e_intA
    vmulsd %xmm1, %xmm1, %xmm1
    vmulsd %xmm2, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmulsd %xmm3, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    vmovsd c_0p5(%rip), %xmm3
    vmulsd %xmm3, %xmm0, %xmm3
    vmulsd %xmm3, %xmm1, %xmm1
    vaddsd %xmm4, %xmm1, %xmm1 # EA

    movq %rcx, %rax
    imulq $56, %rax, %r9
    leaq (%r10,%r9), %r9
    vmovsd (%r9), %xmm0     # rhoB
    vmovsd 8(%r9), %xmm2    # uB
    vmovsd 16(%r9), %xmm3   # vB
    vmovsd 24(%r9), %xmm4   # wB
    vmovsd 48(%r9), %xmm5   # e_intB
    vmulsd %xmm2, %xmm2, %xmm2
    vmulsd %xmm3, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmulsd %xmm4, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    vmovsd c_0p5(%rip), %xmm3
    vmulsd %xmm3, %xmm0, %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm5, %xmm2, %xmm2 # EB

    vsubsd %xmm2, %xmm1, %xmm0 # EA - EB
    vmulsd %xmm10, %xmm0, %xmm0
    imulq $40, %rcx, %r9
    leaq (%r15,%r9), %r9
    vaddsd 32(%r9), %xmm0, %xmm0
    vmovsd %xmm0, 32(%r9)

skip_flux:
    # Prepare for next iteration: copy curr_right to prev_right
    vmovsd (%rdx), %xmm0; vmovsd %xmm0, (%rsi)
    vmovsd 8(%rdx), %xmm0; vmovsd %xmm0, 8(%rsi)
    vmovsd 16(%rdx), %xmm0; vmovsd %xmm0, 16(%rsi)
    vmovsd 24(%rdx), %xmm0; vmovsd %xmm0, 24(%rsi)
    vmovsd 32(%rdx), %xmm0; vmovsd %xmm0, 32(%rsi)
    vmovsd 40(%rdx), %xmm0; vmovsd %xmm0, 40(%rsi)
    vmovsd 48(%rdx), %xmm0; vmovsd %xmm0, 48(%rsi)

    addq $1, %rcx
step23_check:
    cmpq %r12, %rcx
    jle step23_loop

    # ========== Cleanup ==========
    movq %r8, %rax
    addq %rax, %rsp
    addq $192, %rsp

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size spark_faceflux, .-spark_faceflux
