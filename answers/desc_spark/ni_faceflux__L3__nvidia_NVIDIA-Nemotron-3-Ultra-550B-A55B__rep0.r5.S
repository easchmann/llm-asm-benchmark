.section .rodata
.align 32
# Constants
const_1e_99:     .double 1e-99
const_1e_36:     .double 1e-36
const_0_85:      .double 0.85
const_0_10:      .double 0.10
const_0_75:      .double 0.75
const_0_50:      .double 0.50
const_13_12:     .double 1.0833333333333333
const_1_4:       .double 0.25
const_1_6:       .double 0.16666666666666666
const_2_6:       .double 0.3333333333333333
const_5_6:       .double 0.8333333333333333
const_11_6:      .double 1.8333333333333333
const_7_6:       .double 1.1666666666666667
const_0_1:       .double 0.1
const_0_6:       .double 0.6
const_0_3:       .double 0.3
const_1_0:       .double 1.0
const_0_0:       .double 0.0
const_0_5:       .double 0.5
const_2_0:       .double 2.0
const_3_0:       .double 3.0
const_4_0:       .double 4.0
const_5_0:       .double 5.0
const_6_0:       .double 6.0
const_7_0:       .double 7.0
const_8_0:       .double 8.0
const_9_0:       .double 9.0
const_10_0:      .double 10.0
const_11_0:      .double 11.0
const_12_0:      .double 12.0
const_13_0:      .double 13.0
const_n1_0:      .double -1.0
abs_mask:        .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.text
.align 16
.globl ni_faceflux
.type ni_faceflux, @function
ni_faceflux:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments (System V: rdi, rsi, rdx, rcx, r8, r9, xmm0-xmm3)
    subq $120, %rsp            # space for saved args and locals
    movq %rdi, -112(%rbp)      # n
    movq %rsi, -120(%rbp)      # q
    movq %rdx, -128(%rbp)      # shock
    movq %rcx, -136(%rbp)      # hybrid
    movq %r8, -144(%rbp)       # flux
    movsd %xmm0, -56(%rbp)     # tiny
    movsd %xmm1, -64(%rbp)     # smalldens
    movsd %xmm2, -72(%rbp)     # smallpres
    movsd %xmm3, -80(%rbp)     # cvisc

    # Compute num_cells = n + 2
    movq -112(%rbp), %rax
    addq $2, %rax
    movq %rax, %r12            # num_cells

    # Allocate temporary arrays on stack: coeff (num_cells*8), left_face (num_cells*56), right_face (num_cells*56)
    # Total bytes = 120 * num_cells, align to 32 bytes
    movq %r12, %rax
    imulq $120, %rax, %rax
    addq $31, %rax
    andq $-32, %rax
    subq %rax, %rsp
    movq %rsp, %r13            # coeff_ptr
    movq %r12, %rax
    imulq $8, %rax, %rax
    addq %rsp, %rax
    movq %rax, %r14            # left_face_ptr
    movq %r12, %rax
    imulq $56, %rax, %rax
    addq %r14, %rax
    movq %rax, %r15            # right_face_ptr

    # Load q pointer
    movq -120(%rbp), %rsi      # q

    # ==================== Step 1: Flattening ====================
    # Load constants into xmm registers
    vmovsd const_1e_99(%rip), %xmm8
    vmovsd const_0_85(%rip), %xmm9
    vmovsd const_0_10(%rip), %xmm10
    vmovsd const_0_75(%rip), %xmm11
    vmovsd const_0_50(%rip), %xmm12
    vmovsd const_1_0(%rip), %xmm13

    # Initialize base pointer for cell c=-1 (i=0): q + 56*2 = q + 112
    leaq 112(%rsi), %rbx
    xorq %rcx, %rcx            # i = 0
    movq %r12, %rdx            # num_cells

.flatten_loop:
    # Load pressures and velocities for cell c = i-1
    vmovsd 32(%rbx), %xmm0       # p_c
    vmovsd -24(%rbx), %xmm1      # p_c-1
    vmovsd 88(%rbx), %xmm2       # p_c+1
    vmovsd -80(%rbx), %xmm3      # p_c-2
    vmovsd 144(%rbx), %xmm4      # p_c+2
    vmovsd 8(%rbx), %xmm5        # u_c
    vmovsd 64(%rbx), %xmm6       # u_c+1
    vmovsd 40(%rbx), %xmm7       # gamma_c

    # d = |p_c+1 - p_c-1|
    vsubsd %xmm1, %xmm2, %xmm2
    vandpd abs_mask(%rip), %xmm2, %xmm2

    # denom = |p_c+2 - p_c-2|
    vsubsd %xmm3, %xmm4, %xmm4
    vandpd abs_mask(%rip), %xmm4, %xmm4
    vmaxsd %xmm8, %xmm4, %xmm4

    # b = d / denom
    vdivsd %xmm4, %xmm2, %xmm2

    # z = d / (gamma_c * p_c)
    vmulsd %xmm0, %xmm7, %xmm7
    vdivsd %xmm7, %xmm2, %xmm3

    # Compare u_c+1 < u_c
    vcomisd %xmm5, %xmm6
    jae .flatten_else

    # u_c+1 < u_c
    vsubsd %xmm2, %xmm9, %xmm0
    vdivsd %xmm10, %xmm0, %xmm0
    vmaxsd const_0_0(%rip), %xmm0, %xmm0
    vminsd %xmm13, %xmm0, %xmm0

    vsubsd %xmm3, %xmm11, %xmm1
    vdivsd %xmm12, %xmm1, %xmm1
    vminsd %xmm13, %xmm1, %xmm1

    vmaxsd %xmm1, %xmm0, %xmm0
    jmp .flatten_store

.flatten_else:
    vmovsd %xmm13, %xmm0

.flatten_store:
    vmovsd %xmm0, (%r13,%rcx,8)

    addq $56, %rbx
    incq %rcx
    cmpq %rdx, %rcx
    jl .flatten_loop

    # ==================== Step 2: Reconstruction ====================
    vmovsd const_13_12(%rip), %xmm8
    vmovsd const_1_4(%rip), %xmm9
    vmovsd const_1_6(%rip), %xmm10
    vmovsd const_2_6(%rip), %xmm11
    vmovsd const_5_6(%rip), %xmm12
    vmovsd const_11_6(%rip), %xmm13
    vmovsd const_7_6(%rip), %xmm14
    vmovsd const_0_1(%rip), %xmm15

    movq -120(%rbp), %rsi
    leaq 112(%rsi), %rbx
    xorq %rcx, %rcx
    movq %r12, %rdx
    movq %r13, %r8
    movq %r14, %r9
    movq %r15, %r10

.recon_outer_loop:
    vmovsd (%r8,%rcx,8), %xmm0

    movq %rcx, %rax
    imulq $56, %rax, %rax
    addq %r10, %rax
    movq %rcx, %rdx
    imulq $56, %rdx, %rdx
    addq %r9, %rdx

    xorq %r11, %r11

.recon_inner_loop:
    vmovsd -112(%rbx,%r11,8), %xmm1
    vmovsd -56(%rbx,%r11,8), %xmm2
    vmovsd (%rbx,%r11,8), %xmm3
    vmovsd 56(%rbx,%r11,8), %xmm4
    vmovsd 112(%rbx,%r11,8), %xmm5

    # b1
    vmovsd %xmm1, %xmm6
    vaddsd %xmm3, %xmm6, %xmm6
    vmulsd const_2_0(%rip), %xmm2, %xmm7
    vsubsd %xmm7, %xmm6, %xmm6
    vmulsd %xmm6, %xmm6, %xmm6
    vmulsd const_13_12(%rip), %xmm6, %xmm6

    vmovsd %xmm1, %xmm7
    vmulsd const_4_0(%rip), %xmm2, %xmm8
    vsubsd %xmm8, %xmm7, %xmm7
    vmulsd const_3_0(%rip), %xmm3, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7
    vmulsd %xmm7, %xmm7, %xmm7
    vmulsd const_1_4(%rip), %xmm7, %xmm7

    vaddsd %xmm7, %xmm6, %xmm6

    # b2
    vmovsd %xmm2, %xmm7
    vaddsd %xmm4, %xmm7, %xmm7
    vmulsd const_2_0(%rip), %xmm3, %xmm8
    vsubsd %xmm8, %xmm7, %xmm7
    vmulsd %xmm7, %xmm7, %xmm7
    vmulsd const_13_12(%rip), %xmm7, %xmm7

    vsubsd %xmm4, %xmm2, %xmm8
    vmulsd %xmm8, %xmm8, %xmm8
    vmulsd const_1_4(%rip), %xmm8, %xmm8

    vaddsd %xmm8, %xmm7, %xmm7

    # b3
    vmovsd %xmm3, %xmm8
    vaddsd %xmm5, %xmm8, %xmm8
    vmulsd const_2_0(%rip), %xmm4, %xmm9
    vsubsd %xmm9, %xmm8, %xmm8
    vmulsd %xmm8, %xmm8, %xmm8
    vmulsd const_13_12(%rip), %xmm8, %xmm8

    vmulsd const_3_0(%rip), %xmm3, %xmm9
    vmulsd const_4_0(%rip), %xmm4, %xmm10
    vsubsd %xmm10, %xmm9, %xmm9
    vaddsd %xmm5, %xmm9, %xmm9
    vmulsd %xmm9, %xmm9, %xmm9
    vmulsd const_1_4(%rip), %xmm9, %xmm9

    vaddsd %xmm9, %xmm8, %xmm8

    vsubsd %xmm8, %xmm6, %xmm9
    vandpd abs_mask(%rip), %xmm9, %xmm9

    vaddsd const_1e_36(%rip), %xmm6, %xmm10
    vdivsd %xmm10, %xmm9, %xmm10
    vaddsd const_1_0(%rip), %xmm10, %xmm10

    vaddsd const_1e_36(%rip), %xmm7, %xmm11
    vdivsd %xmm11, %xmm9, %xmm11
    vaddsd const_1_0(%rip), %xmm11, %xmm11

    vaddsd const_1e_36(%rip), %xmm8, %xmm12
    vdivsd %xmm12, %xmm9, %xmm12
    vaddsd const_1_0(%rip), %xmm12, %xmm12

    vmovsd %xmm10, %xmm6
    vmovsd %xmm11, %xmm7
    vmovsd %xmm12, %xmm8

    # Right weights
    vmulsd const_0_1(%rip), %xmm10, %xmm10
    vmulsd const_0_6(%rip), %xmm11, %xmm11
    vmulsd const_0_3(%rip), %xmm12, %xmm12
    vaddsd %xmm11, %xmm10, %xmm13
    vaddsd %xmm12, %xmm13, %xmm13
    vdivsd %xmm13, %xmm10, %xmm10
    vdivsd %xmm13, %xmm11, %xmm11
    vdivsd %xmm13, %xmm12, %xmm12

    # Right terms
    vmulsd const_2_0(%rip), %xmm1, %xmm13
    vmulsd const_7_0(%rip), %xmm2, %xmm14
    vsubsd %xmm14, %xmm13, %xmm13
    vmulsd const_11_0(%rip), %xmm3, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13
    vdivsd const_6_0(%rip), %xmm13, %xmm13

    vmulsd const_n1_0(%rip), %xmm2, %xmm14
    vmulsd const_5_0(%rip), %xmm3, %xmm15
    vaddsd %xmm15, %xmm14, %xmm14
    vmulsd const_2_0(%rip), %xmm4, %xmm15
    vaddsd %xmm15, %xmm14, %xmm14
    vdivsd const_6_0(%rip), %xmm14, %xmm14

    vmulsd const_2_0(%rip), %xmm3, %xmm15
    vmulsd const_5_0(%rip), %xmm4, %xmm13
    vaddsd %xmm13, %xmm15, %xmm15
    vsubsd %xmm5, %xmm15, %xmm15
    vdivsd const_6_0(%rip), %xmm15, %xmm15

    vmulsd %xmm13, %xmm10, %xmm10
    vmulsd %xmm14, %xmm11, %xmm11
    vmulsd %xmm15, %xmm12, %xmm12
    vaddsd %xmm11, %xmm10, %xmm10
    vaddsd %xmm12, %xmm10, %xmm10

    # Left weights
    vmulsd const_0_3(%rip), %xmm6, %xmm11
    vmulsd const_0_6(%rip), %xmm7, %xmm12
    vmulsd const_0_1(%rip), %xmm8, %xmm13
    vaddsd %xmm12, %xmm11, %xmm14
    vaddsd %xmm13, %xmm14, %xmm14
    vdivsd %xmm14, %xmm11, %xmm11
    vdivsd %xmm14, %xmm12, %xmm12
    vdivsd %xmm14, %xmm13, %xmm13

    # Left terms
    vmulsd const_n1_0(%rip), %xmm1, %xmm14
    vmulsd const_5_0(%rip), %xmm2, %xmm15
    vaddsd %xmm15, %xmm14, %xmm14
    vmulsd const_2_0(%rip), %xmm3, %xmm15
    vaddsd %xmm15, %xmm14, %xmm14
    vdivsd const_6_0(%rip), %xmm14, %xmm14

    vmulsd const_2_0(%rip), %xmm2, %xmm15
    vmulsd const_5_0(%rip), %xmm3, %xmm13
    vaddsd %xmm13, %xmm15, %xmm15
    vsubsd %xmm4, %xmm15, %xmm15
    vdivsd const_6_0(%rip), %xmm15, %xmm15

    vmulsd const_11_0(%rip), %xmm3, %xmm13
    vmulsd const_7_0(%rip), %xmm4, %xmm6
    vsubsd %xmm6, %xmm13, %xmm13
    vmulsd const_2_0(%rip), %xmm5, %xmm6
    vaddsd %xmm6, %xmm13, %xmm13
    vdivsd const_6_0(%rip), %xmm13, %xmm6

    vmulsd %xmm14, %xmm11, %xmm11
    vmulsd %xmm15, %xmm12, %xmm12
    vmulsd %xmm6, %xmm13, %xmm13
    vaddsd %xmm12, %xmm11, %xmm11
    vaddsd %xmm13, %xmm11, %xmm11

    # Mix with cell value
    vsubsd %xmm0, const_1_0(%rip), %xmm12
    vmulsd %xmm10, %xmm0, %xmm10
    vmulsd %xmm3, %xmm12, %xmm12
    vaddsd %xmm12, %xmm10, %xmm10

    vmulsd %xmm11, %xmm0, %xmm11
    vmulsd %xmm3, %xmm12, %xmm12
    vaddsd %xmm12, %xmm11, %xmm11

    # Check (Right - s2)*(s2 - Left) <= 0
    vsubsd %xmm3, %xmm10, %xmm12
    vsubsd %xmm11, %xmm3, %xmm13
    vmulsd %xmm13, %xmm12, %xmm12
    vcomisd const_0_0(%rip), %xmm12
    jg .recon_no_flatten
    vmovsd %xmm3, %xmm10
    vmovsd %xmm3, %xmm11
.recon_no_flatten:

    cmpq $0, %r11
    jne .recon_check_pressure
    movsd -64(%rbp), %xmm12
    vmaxsd %xmm12, %xmm10, %xmm10
    vmaxsd %xmm12, %xmm11, %xmm11
.recon_check_pressure:
    cmpq $4, %r11
    jne .recon_store
    movsd -72(%rbp), %xmm12
    vmaxsd %xmm12, %xmm10, %xmm10
    vmaxsd %xmm12, %xmm11, %xmm11

.recon_store:
    vmovsd %xmm10, (%rax,%r11,8)
    vmovsd %xmm11, (%rdx,%r11,8)

    incq %r11
    cmpq $7, %r11
    jl .recon_inner_loop

    addq $56, %rbx
    incq %rcx
    cmpq %r12, %rcx
    jl .recon_outer_loop

    # ==================== Step 3: Riemann Solver ====================
    movq -144(%rbp), %rdi      # flux
    movq -128(%rbp), %rsi      # shock
    movq -136(%rbp), %rax      # hybrid
    testq %rax, %rax
    movq %rax, -152(%rbp)      # save hybrid flag
    movsd -56(%rbp), %xmm8     # tiny

    movq -112(%rbp), %rcx      # n
    xorq %rdx, %rdx            # f = 0

.riemann_loop:
    movq %rdx, %r11
    imulq $40, %r11, %r11

    movq %rdx, %rax
    imulq $56, %rax, %rax
    addq %r15, %rax
    movq %rdx, %rbx
    incq %rbx
    imulq $56, %rbx, %rbx
    addq %r14, %rbx

    vmovsd (%rax), %xmm0
    vmovsd 8(%rax), %xmm1
    vmovsd 16(%rax), %xmm2
    vmovsd 24(%rax), %xmm3
    vmovsd 32(%rax), %xmm4
    vmovsd 40(%rax), %xmm5
    vmovsd 48(%rax), %xmm6

    vmovsd (%rbx), %xmm7
    vmovsd 8(%rbx), %xmm9
    vmovsd 16(%rbx), %xmm10
    vmovsd 24(%rbx), %xmm11
    vmovsd 32(%rbx), %xmm12
    vmovsd 40(%rbx), %xmm13
    vmovsd 48(%rbx), %xmm14

    vminsd %xmm7, %xmm0, %xmm15
    vminsd %xmm4, %xmm15, %xmm15
    vminsd %xmm12, %xmm15, %xmm15
    vcomisd %xmm8, %xmm15
    jae .riemann_compute

    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%r11)
    vmovsd %xmm0, 8(%rdi,%r11)
    vmovsd %xmm0, 16(%rdi,%r11)
    vmovsd %xmm0, 24(%rdi,%r11)
    vmovsd %xmm0, 32(%rdi,%r11)
    jmp .riemann_next

.riemann_compute:
    # aL
    vmulsd %xmm4, %xmm5, %xmm15
    vdivsd %xmm0, %xmm15, %xmm15
    vsqrtsd %xmm15, %xmm15

    # aR
    vmulsd %xmm12, %xmm13, %xmm14
    vdivsd %xmm7, %xmm14, %xmm14
    vsqrtsd %xmm14, %xmm14

    # UL
    vmovsd (%rax), %xmm0
    vmovsd 8(%rax), %xmm1
    vmovsd 16(%rax), %xmm2
    vmovsd 24(%rax), %xmm3
    vmovsd 32(%rax), %xmm4
    vmovsd 48(%rax), %xmm6

    vmulsd %xmm1, %xmm1, %xmm14
    vmulsd %xmm2, %xmm2, %xmm0
    vaddsd %xmm0, %xmm14, %xmm14
    vmulsd %xmm3, %xmm3, %xmm0
    vaddsd %xmm0, %xmm14, %xmm14
    vmulsd const_0_5(%rip), %xmm14, %xmm14
    vmovsd (%rax), %xmm0
    vmulsd %xmm0, %xmm14, %xmm14
    vaddsd %xmm6, %xmm14, %xmm14

    vmulsd %xmm1, %xmm0, %xmm1
    vmulsd %xmm2, %xmm0, %xmm2
    vmulsd %xmm3, %xmm0, %xmm3

    vmovsd %xmm0, -248(%rbp)
    vmovsd %xmm1, -240(%rbp)
    vmovsd %xmm2, -232(%rbp)
    vmovsd %xmm3, -224(%rbp)
    vmovsd %xmm14, -216(%rbp)

    # UR
    vmovsd (%rbx), %xmm0
    vmovsd 8(%rbx), %xmm1
    vmovsd 16(%rbx), %xmm2
    vmovsd 24(%rbx), %xmm3
    vmovsd 32(%rbx), %xmm4
    vmovsd 48(%rbx), %xmm6

    vmulsd %xmm1, %xmm1, %xmm14
    vmulsd %xmm2, %xmm2, %xmm0
    vaddsd %xmm0, %xmm14, %xmm14
    vmulsd %xmm3, %xmm3, %xmm0
    vaddsd %xmm0, %xmm14, %xmm14
    vmulsd const_0_5(%rip), %xmm14, %xmm14
    vmovsd (%rbx), %xmm0
    vmulsd %xmm0, %xmm14, %xmm14
    vaddsd %xmm6, %xmm14, %xmm14

    vmulsd %xmm1, %xmm0, %xmm1
    vmulsd %xmm2, %xmm0, %xmm2
    vmulsd %xmm3, %xmm0, %xmm3

    vmovsd %xmm0, -208(%rbp)
    vmovsd %xmm1, -200(%rbp)
    vmovsd %xmm2, -192(%rbp)
    vmovsd %xmm3, -184(%rbp)
    vmovsd %xmm14, -176(%rbp)

    # Wave speeds
    vmovsd (%rax), %xmm0
    vmovsd 8(%rax), %xmm1
    vmovsd 32(%rax), %xmm4
    vmovsd 40(%rax), %xmm5
    vmulsd %xmm4, %xmm5, %xmm15
    vdivsd %xmm0, %xmm15, %xmm15
    vsqrtsd %xmm15, %xmm15

    vmovsd (%rbx), %xmm0
    vmovsd 8(%rbx), %xmm9
    vmovsd 32(%rbx), %xmm12
    vmovsd 40(%rbx), %xmm13
    vmulsd %xmm12, %xmm13, %xmm14
    vdivsd %xmm0, %xmm14, %xmm14
    vsqrtsd %xmm14, %xmm14

    vsubsd %xmm15, %xmm1, %xmm0
    vsubsd %xmm14, %xmm9, %xmm1
    vminsd %xmm1, %xmm0, %xmm0

    vmovsd 8(%rax), %xmm1
    vaddsd %xmm15, %xmm1, %xmm1
    vaddsd %xmm14, %xmm9, %xmm9
    vmaxsd %xmm9, %xmm1, %xmm1

    movq -152(%rbp), %rax
    testq %rax, %rax
    jz .riemann_hllc

    movq %rdx, %rax
    movq (%rsi,%rax,8), %rax
    testq %rax, %rax
    jnz .riemann_hll
    movq %rdx, %rax
    incq %rax
    movq (%rsi,%rax,8), %rax
    testq %rax, %rax
    jnz .riemann_hll

.riemann_hllc:
    vcomisd const_0_0(%rip), %xmm0
    jbe .riemann_sl_ge_0
    vcomisd const_0_0(%rip), %xmm1
    jb .riemann_sr_lt_0
    jmp .riemann_contact

.riemann_sl_ge_0:
    vmovsd -248(%rbp), %xmm2
    vmovsd -240(%rbp), %xmm3
    vmovsd -232(%rbp), %xmm4
    vmovsd -224(%rbp), %xmm5
    vmovsd -216(%rbp), %xmm6
    vmovsd 8(%rax), %xmm7
    vmovsd 32(%rax), %xmm8

    vmulsd %xmm7, %xmm3, %xmm3
    vaddsd %xmm8, %xmm3, %xmm3
    vmulsd %xmm7, %xmm4, %xmm4
    vmulsd %xmm7, %xmm5, %xmm5
    vaddsd %xmm8, %xmm6, %xmm6
    vmulsd %xmm7, %xmm6, %xmm6

    vmovsd -240(%rbp), %xmm0
    vmovsd %xmm0, (%rdi,%r11)
    vmovsd %xmm3, 8(%rdi,%r11)
    vmovsd %xmm4, 16(%rdi,%r11)
    vmovsd %xmm5, 24(%rdi,%r11)
    vmovsd %xmm6, 32(%rdi,%r11)
    jmp .riemann_next

.riemann_sr_lt_0:
    vmovsd -208(%rbp), %xmm2
    vmovsd -200(%rbp), %xmm3
    vmovsd -192(%rbp), %xmm4
    vmovsd -184(%rbp), %xmm5
    vmovsd -176(%rbp), %xmm6
    vmovsd 8(%rbx), %xmm7
    vmovsd 32(%rbx), %xmm8

    vmulsd %xmm7, %xmm3, %xmm3
    vaddsd %xmm8, %xmm3, %xmm3
    vmulsd %xmm7, %xmm4, %xmm4
    vmulsd %xmm7, %xmm5, %xmm5
    vaddsd %xmm8, %xmm6, %xmm6
    vmulsd %xmm7, %xmm6, %xmm6

    vmovsd -200(%rbp), %xmm0
    vmovsd %xmm0, (%rdi,%r11)
    vmovsd %xmm3, 8(%rdi,%r11)
    vmovsd %xmm4, 16(%rdi,%r11)
    vmovsd %xmm5, 24(%rdi,%r11)
    vmovsd %xmm6, 32(%rdi,%r11)
    jmp .riemann_next

.riemann_contact:
    vmovsd -248(%rbp), %xmm2
    vmovsd 8(%rax), %xmm3
    vmovsd 32(%rax), %xmm4
    vmovsd -208(%rbp), %xmm5
    vmovsd 8(%rbx), %xmm6
    vmovsd 32(%rbx), %xmm7

    vsubsd %xmm3, %xmm0, %xmm8
    vmulsd %xmm2, %xmm8, %xmm8
    vsubsd %xmm6, %xmm1, %xmm9
    vmulsd %xmm5, %xmm9, %xmm9

    vmulsd %xmm6, %xmm9, %xmm10
    vmulsd %xmm3, %xmm8, %xmm11
    vsubsd %xmm11, %xmm10, %xmm10
    vsubsd %xmm7, %xmm4, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10
    vsubsd %xmm8, %xmm9, %xmm11
    vdivsd %xmm11, %xmm10, %xmm10

    vsubsd %xmm3, %xmm10, %xmm11
    vmulsd %xmm8, %xmm11, %xmm11
    vaddsd %xmm4, %xmm11, %xmm11

    vcomisd const_0_0(%rip), %xmm10
    jb .riemann_right_star

    vsubsd %xmm10, %xmm0, %xmm12
    vmulsd %xmm2, %xmm8, %xmm13
    vdivsd %xmm12, %xmm13, %xmm13
    vmulsd %xmm10, %xmm13, %xmm14

    vmovsd 16(%rax), %xmm15
    vmulsd %xmm15, %xmm2, %xmm15
    vmulsd %xmm8, %xmm15, %xmm15
    vdivsd %xmm12, %xmm15, %xmm15

    vmovsd -224(%rbp), %xmm2
    vmulsd %xmm8, %xmm2, %xmm2
    vdivsd %xmm12, %xmm2, %xmm2

    vmovsd -216(%rbp), %xmm3
    vmulsd %xmm8, %xmm3, %xmm3
    vmulsd %xmm11, %xmm10, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd 32(%rax), %xmm4
    vmovsd 8(%rax), %xmm6
    vmulsd %xmm6, %xmm4, %xmm4
    vsubsd %xmm4, %xmm3, %xmm3
    vdivsd %xmm12, %xmm3, %xmm3

    vmovsd -240(%rbp), %xmm4
    vmovsd -240(%rbp), %xmm5
    vmovsd 8(%rax), %xmm6
    vmovsd 32(%rax), %xmm7
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm7, %xmm5, %xmm5
    vmovsd -232(%rbp), %xmm6
    vmulsd %xmm6, 8(%rax), %xmm6
    vmovsd -224(%rbp), %xmm7
    vmulsd %xmm7, 8(%rax), %xmm7
    vmovsd -216(%rbp), %xmm8
    vaddsd 32(%rax), %xmm8, %xmm8
    vmulsd 8(%rax), %xmm8, %xmm8

    vsubsd -248(%rbp), %xmm13, %xmm9
    vsubsd -240(%rbp), %xmm14, %xmm10
    vsubsd -232(%rbp), %xmm15, %xmm11
    vsubsd -224(%rbp), %xmm2, %xmm12
    vsubsd -216(%rbp), %xmm3, %xmm13

    vmulsd %xmm0, %xmm9, %xmm9
    vmulsd %xmm0, %xmm10, %xmm10
    vmulsd %xmm0, %xmm11, %xmm11
    vmulsd %xmm0, %xmm12, %xmm12
    vmulsd %xmm0, %xmm13, %xmm13

    vaddsd %xmm9, %xmm4, %xmm4
    vaddsd %xmm10, %xmm5, %xmm5
    vaddsd %xmm11, %xmm6, %xmm6
    vaddsd %xmm12, %xmm7, %xmm7
    vaddsd %xmm13, %xmm8, %xmm8

    vmovsd %xmm4, (%rdi,%r11)
    vmovsd %xmm5, 8(%rdi,%r11)
    vmovsd %xmm6, 16(%rdi,%r11)
    vmovsd %xmm7, 24(%rdi,%r11)
    vmovsd %xmm8, 32(%rdi,%r11)
    jmp .riemann_next

.riemann_right_star:
    vsubsd %xmm6, %xmm1, %xmm8
    vsubsd %xmm10, %xmm1, %xmm12
    vmulsd %xmm5, %xmm8, %xmm13
    vdivsd %xmm12, %xmm13, %xmm13
    vmulsd %xmm10, %xmm13, %xmm14

    vmovsd 16(%rbx), %xmm15
    vmulsd %xmm15, %xmm5, %xmm15
    vmulsd %xmm8, %xmm15, %xmm15
    vdivsd %xmm12, %xmm15, %xmm15

    vmovsd -184(%rbp), %xmm2
    vmulsd %xmm8, %xmm2, %xmm2
    vdivsd %xmm12, %xmm2, %xmm2

    vmovsd -176(%rbp), %xmm3
    vmulsd %xmm8, %xmm3, %xmm3
    vmulsd %xmm11, %xmm10, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd 32(%rbx), %xmm4
    vmovsd 8(%rbx), %xmm6
    vmulsd %xmm6, %xmm4, %xmm4
    vsubsd %xmm4, %xmm3, %xmm3
    vdivsd %xmm12, %xmm3, %xmm3

    vmovsd -200(%rbp), %xmm4
    vmovsd -200(%rbp), %xmm5
    vmovsd 8(%rbx), %xmm6
    vmovsd 32(%rbx), %xmm7
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm7, %xmm5, %xmm5
    vmovsd -192(%rbp), %xmm6
    vmulsd 8(%rbx), %xmm6, %xmm6
    vmovsd -184(%rbp), %xmm7
    vmulsd 8(%rbx), %xmm7, %xmm7
    vmovsd -176(%rbp), %xmm8
    vaddsd 32(%rbx), %xmm8, %xmm8
    vmulsd 8(%rbx), %xmm8, %xmm8

    vsubsd -208(%rbp), %xmm13, %xmm9
    vsubsd -200(%rbp), %xmm14, %xmm10
    vsubsd -192(%rbp), %xmm15, %xmm11
    vsubsd -184(%rbp), %xmm2, %xmm12
    vsubsd -176(%rbp), %xmm3, %xmm13

    vmulsd %xmm1, %xmm9, %xmm9
    vmulsd %xmm1, %xmm10, %xmm10
    vmulsd %xmm1, %xmm11, %xmm11
    vmulsd %xmm1, %xmm12, %xmm12
    vmulsd %xmm1, %xmm13, %xmm13

    vaddsd %xmm9, %xmm4, %xmm4
    vaddsd %xmm10, %xmm5, %xmm5
    vaddsd %xmm11, %xmm6, %xmm6
    vaddsd %xmm12, %xmm7, %xmm7
    vaddsd %xmm13, %xmm8, %xmm8

    vmovsd %xmm4, (%rdi,%r11)
    vmovsd %xmm5, 8(%rdi,%r11)
    vmovsd %xmm6, 16(%rdi,%r11)
    vmovsd %xmm7, 24(%rdi,%r11)
    vmovsd %xmm8, 32(%rdi,%r11)
    jmp .riemann_next

.riemann_hll:
    vcomisd const_0_0(%rip), %xmm0
    ja .riemann_sl_gt_0
    vcomisd const_0_0(%rip), %xmm1
    jb .riemann_sr_lt_0_hll
    jmp .riemann_hll_middle

.riemann_sl_gt_0:
    vmovsd -248(%rbp), %xmm2
    vmovsd -240(%rbp), %xmm3
    vmovsd -232(%rbp), %xmm4
    vmovsd -224(%rbp), %xmm5
    vmovsd -216(%rbp), %xmm6
    vmovsd 8(%rax), %xmm7
    vmovsd 32(%rax), %xmm8

    vmulsd %xmm7, %xmm3, %xmm3
    vaddsd %xmm8, %xmm3, %xmm3
    vmulsd %xmm7, %xmm4, %xmm4
    vmulsd %xmm7, %xmm5, %xmm5
    vaddsd %xmm8, %xmm6, %xmm6
    vmulsd %xmm7, %xmm6, %xmm6

    vmovsd -240(%rbp), %xmm0
    vmovsd %xmm0, (%rdi,%r11)
    vmovsd %xmm3, 8(%rdi,%r11)
    vmovsd %xmm4, 16(%rdi,%r11)
    vmovsd %xmm5, 24(%rdi,%r11)
    vmovsd %xmm6, 32(%rdi,%r11)
    jmp .riemann_next

.riemann_sr_lt_0_hll:
    vmovsd -208(%rbp), %xmm2
    vmovsd -200(%rbp), %xmm3
    vmovsd -192(%rbp), %xmm4
    vmovsd -184(%rbp), %xmm5
    vmovsd -176(%rbp), %xmm6
    vmovsd 8(%rbx), %xmm7
    vmovsd 32(%rbx), %xmm8

    vmulsd %xmm7, %xmm3, %xmm3
    vaddsd %xmm8, %xmm3, %xmm3
    vmulsd %xmm7, %xmm4, %xmm4
    vmulsd %xmm7, %xmm5, %xmm5
    vaddsd %xmm8, %xmm6, %xmm6
    vmulsd %xmm7, %xmm6, %xmm6

    vmovsd -200(%rbp), %xmm0
    vmovsd %xmm0, (%rdi,%r11)
    vmovsd %xmm3, 8(%rdi,%r11)
    vmovsd %xmm4, 16(%rdi,%r11)
    vmovsd %xmm5, 24(%rdi,%r11)
    vmovsd %xmm6, 32(%rdi,%r11)
    jmp .riemann_next

.riemann_hll_middle:
    vmovsd -240(%rbp), %xmm2
    vmovsd -240(%rbp), %xmm3
    vmovsd 8(%rax), %xmm4
    vmovsd 32(%rax), %xmm5
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm5, %xmm3, %xmm3
    vmovsd -232(%rbp), %xmm6
    vmulsd %xmm4, %xmm6, %xmm6
    vmovsd -224(%rbp), %xmm7
    vmulsd %xmm4, %xmm7, %xmm7
    vmovsd -216(%rbp), %xmm8
    vaddsd %xmm5, %xmm8, %xmm8
    vmulsd %xmm4, %xmm8, %xmm8
    vmovsd %xmm2, -280(%rbp)
    vmovsd %xmm3, -272(%rbp)
    vmovsd %xmm6, -264(%rbp)
    vmovsd %xmm7, -256(%rbp)
    vmovsd %xmm8, -248(%rbp)

    vmovsd -200(%rbp), %xmm2
    vmovsd -200(%rbp), %xmm3
    vmovsd 8(%rbx), %xmm4
    vmovsd 32(%rbx), %xmm5
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm5, %xmm3, %xmm3
    vmovsd -192(%rbp), %xmm6
    vmulsd %xmm4, %xmm6, %xmm6
    vmovsd -184(%rbp), %xmm7
    vmulsd %xmm4, %xmm7, %xmm7
    vmovsd -176(%rbp), %xmm8
    vaddsd %xmm5, %xmm8, %xmm8
    vmulsd %xmm4, %xmm8, %xmm8
    vmovsd %xmm2, -240(%rbp)
    vmovsd %xmm3, -232(%rbp)
    vmovsd %xmm6, -224(%rbp)
    vmovsd %xmm7, -216(%rbp)
    vmovsd %xmm8, -208(%rbp)

    vsubsd %xmm0, %xmm1, %xmm9
    vmulsd %xmm1, %xmm0, %xmm10

    vmovsd -280(%rbp), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd -240(%rbp), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
    vmovsd -208(%rbp), %xmm3
    vsubsd -248(%rbp), %xmm3, %xmm3
    vmulsd %xmm10, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vdivsd %xmm9, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi,%r11)

    vmovsd -272(%rbp), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd -232(%rbp), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
    vmovsd -200(%rbp), %xmm3
    vsubsd -240(%rbp), %xmm3, %xmm3
    vmulsd %xmm10, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vdivsd %xmm9, %xmm2, %xmm2
    vmovsd %xmm2, 8(%rdi,%r11)

    vmovsd -264(%rbp), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd -224(%rbp), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
    vmovsd -192(%rbp), %xmm3
    vsubsd -232(%rbp), %xmm3, %xmm3
    vmulsd %xmm10, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vdivsd %xmm9, %xmm2, %xmm2
    vmovsd %xmm2, 16(%rdi,%r11)

    vmovsd -256(%rbp), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd -216(%rbp), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
    vmovsd -184(%rbp), %xmm3
    vsubsd -224(%rbp), %xmm3, %xmm3
    vmulsd %xmm10, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vdivsd %xmm9, %xmm2, %xmm2
    vmovsd %xmm2, 24(%rdi,%r11)

    vmovsd -248(%rbp), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd -208(%rbp), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
    vmovsd -176(%rbp), %xmm3
    vsubsd -216(%rbp), %xmm3, %xmm3
    vmulsd %xmm10, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vdivsd %xmm9, %xmm2, %xmm2
    vmovsd %xmm2, 32(%rdi,%r11)

.riemann_next:
    incq %rdx
    cmpq %rcx, %rdx
    jle .riemann_loop

    # ==================== Step 4: Viscosity ====================
    movsd -80(%rbp), %xmm8
    vcomisd const_0_0(%rip), %xmm8
    je .viscosity_done

    movq -112(%rbp), %rcx
    xorq %rdx, %rdx
    movq -120(%rbp), %rsi

.viscosity_loop:
    movq %rdx, %r11
    imulq $40, %r11, %r11

    movq %rdx, %rax
    addq $2, %rax
    imulq $56, %rax, %rax
    addq %rsi, %rax
    movq %rdx, %rbx
    addq $3, %rbx
    imulq $56, %rbx, %rbx
    addq %rsi, %rbx

    vmovsd 8(%rax), %xmm0
    vmovsd 8(%rbx), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmaxsd const_0_0(%rip), %xmm0, %xmm0
    vmulsd %xmm8, %xmm0, %xmm0

    vmovsd (%rax), %xmm1
    vmovsd 8(%rax), %xmm2
    vmovsd 16(%rax), %xmm3
    vmovsd 24(%rax), %xmm4
    vmovsd 48(%rax), %xmm5

    vmulsd %xmm2, %xmm1, %xmm6
    vmulsd %xmm3, %xmm1, %xmm7
    vmulsd %xmm4, %xmm1, %xmm8
    vmulsd %xmm2, %xmm2, %xmm9
    vmulsd %xmm3, %xmm3, %xmm10
    vaddsd %xmm10, %xmm9, %xmm9
    vmulsd %xmm4, %xmm4, %xmm10
    vaddsd %xmm10, %xmm9, %xmm9
    vmulsd const_0_5(%rip), %xmm9, %xmm9
    vmulsd %xmm1, %xmm9, %xmm9
    vaddsd %xmm5, %xmm9, %xmm9

    vmovsd %xmm1, -280(%rbp)
    vmovsd %xmm6, -272(%rbp)
    vmovsd %xmm7, -264(%rbp)
    vmovsd %xmm8, -256(%rbp)
    vmovsd %xmm9, -248(%rbp)

    vmovsd (%rbx), %xmm1
    vmovsd 8(%rbx), %xmm2
    vmovsd 16(%rbx), %xmm3
    vmovsd 24(%rbx), %xmm4
    vmovsd 48(%rbx), %xmm5

    vmulsd %xmm2, %xmm1, %xmm6
    vmulsd %xmm3, %xmm1, %xmm7
    vmulsd %xmm4, %xmm1, %xmm8
    vmulsd %xmm2, %xmm2, %xmm9
    vmulsd %xmm3, %xmm3, %xmm10
    vaddsd %xmm10, %xmm9, %xmm9
    vmulsd %xmm4, %xmm4, %xmm10
    vaddsd %xmm10, %xmm9, %xmm9
    vmulsd const_0_5(%rip), %xmm9, %xmm9
    vmulsd %xmm1, %xmm9, %xmm9
    vaddsd %xmm5, %xmm9, %xmm9

    vmovsd %xmm1, -240(%rbp)
    vmovsd %xmm6, -232(%rbp)
    vmovsd %xmm7, -224(%rbp)
    vmovsd %xmm8, -216(%rbp)
    vmovsd %xmm9, -208(%rbp)

    vmovsd -280(%rbp), %xmm1
    vsubsd -240(%rbp), %xmm1, %xmm1
    vmovsd -272(%rbp), %xmm2
    vsubsd -232(%rbp), %xmm2, %xmm2
    vmovsd -264(%rbp), %xmm3
    vsubsd -224(%rbp), %xmm3, %xmm3
    vmovsd -256(%rbp), %xmm4
    vsubsd -216(%rbp), %xmm4, %xmm4
    vmovsd -248(%rbp), %xmm5
    vsubsd -208(%rbp), %xmm5, %xmm5

    vmulsd %xmm0, %xmm1, %xmm1
    vmulsd %xmm0, %xmm2, %xmm2
    vmulsd %xmm0, %xmm3, %xmm3
    vmulsd %xmm0, %xmm4, %xmm4
    vmulsd %xmm0, %xmm5, %xmm5

    vaddsd %xmm1, (%rdi,%r11), %xmm1
    vmovsd %xmm1, (%rdi,%r11)
    vaddsd %xmm2, 8(%rdi,%r11), %xmm2
    vmovsd %xmm2, 8(%rdi,%r11)
    vaddsd %xmm3, 16(%rdi,%r11), %xmm3
    vmovsd %xmm3, 16(%rdi,%r11)
    vaddsd %xmm4, 24(%rdi,%r11), %xmm4
    vmovsd %xmm4, 24(%rdi,%r11)
    vaddsd %xmm5, 32(%rdi,%r11), %xmm5
    vmovsd %xmm5, 32(%rdi,%r11)

    incq %rdx
    cmpq %rcx, %rdx
    jle .viscosity_loop

.viscosity_done:
    movq %r12, %rax
    imulq $120, %rax, %rax
    addq $31, %rax
    andq $-32, %rax
    addq %rax, %rsp

    addq $120, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size ni_faceflux, .-ni_faceflux
