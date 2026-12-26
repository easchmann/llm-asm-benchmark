.section .rodata
.align 32
# Constants
const_1e_99:     .double 1e-99
const_1e_36:     .double 1e-36
const_0_85:      .double 0.85
const_0_10:      .double 0.10
const_0_75:      .double 0.75
const_0_50:      .double 0.50
const_13_12:     .double 13.0/12.0
const_1_4:       .double 0.25
const_1_6:       .double 1.0/6.0
const_2_6:       .double 2.0/6.0
const_5_6:       .double 5.0/6.0
const_11_6:      .double 11.0/6.0
const_7_6:       .double 7.0/6.0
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
abs_mask:        .quad 0x7fffffffffffffff   # mask for absolute value (clear sign bit)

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
    subq $104, %rsp            # space for saved args and locals
    movq %rdi, -80(%rbp)       # n
    movq %rsi, -88(%rbp)       # q
    movq %rdx, -96(%rbp)       # shock
    movq %rcx, -104(%rbp)      # hybrid
    movq %r8, -112(%rbp)       # flux
    movsd %xmm0, -48(%rbp)     # tiny
    movsd %xmm1, -56(%rbp)     # smalldens
    movsd %xmm2, -64(%rbp)     # smallpres
    movsd %xmm3, -72(%rbp)     # cvisc

    # Compute num_cells = n + 2
    movq -80(%rbp), %rax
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
    movq -88(%rbp), %rsi       # q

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
    # p_c = base+32, p_c-1 = base-24, p_c+1 = base+88, p_c-2 = base-80, p_c+2 = base+144
    # u_c = base+8, u_c+1 = base+64, gamma_c = base+40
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
    vandpd abs_mask(%rip), %xmm2, %xmm2   # absolute value

    # denom = |p_c+2 - p_c-2|
    vsubsd %xmm3, %xmm4, %xmm4
    vandpd abs_mask(%rip), %xmm4, %xmm4
    vmaxsd %xmm8, %xmm4, %xmm4   # denom = max(denom, 1e-99)

    # b = d / denom
    vdivsd %xmm4, %xmm2, %xmm2   # b in xmm2

    # z = d / (gamma_c * p_c)
    vmulsd %xmm0, %xmm7, %xmm7
    vdivsd %xmm7, %xmm2, %xmm3   # z in xmm3

    # Compare u_c+1 < u_c
    vcomisd %xmm5, %xmm6
    jae .flatten_else            # if u_c+1 >= u_c

    # u_c+1 < u_c
    # A = (0.85 - b) / 0.10, clamped to [0,1]
    vsubsd %xmm2, %xmm9, %xmm0
    vdivsd %xmm10, %xmm0, %xmm0
    vmaxsd const_0_0(%rip), %xmm0, %xmm0
    vminsd %xmm13, %xmm0, %xmm0

    # B = (0.75 - z) / 0.50, capped at 1
    vsubsd %xmm3, %xmm11, %xmm1
    vdivsd %xmm12, %xmm1, %xmm1
    vminsd %xmm13, %xmm1, %xmm1

    # coeff = max(A, B)
    vmaxsd %xmm1, %xmm0, %xmm0
    jmp .flatten_store

.flatten_else:
    vmovsd %xmm13, %xmm0         # coeff = 1.0

.flatten_store:
    vmovsd %xmm0, (%r13,%rcx,8)  # store coeff[i]

    addq $56, %rbx               # next cell base
    incq %rcx
    cmpq %rdx, %rcx
    jl .flatten_loop

    # ==================== Step 2: Reconstruction ====================
    # Load constants
    vmovsd const_13_12(%rip), %xmm8
    vmovsd const_1_4(%rip), %xmm9
    vmovsd const_1_6(%rip), %xmm10
    vmovsd const_2_6(%rip), %xmm11
    vmovsd const_5_6(%rip), %xmm12
    vmovsd const_11_6(%rip), %xmm13
    vmovsd const_7_6(%rip), %xmm14
    vmovsd const_0_1(%rip), %xmm15

    # Reset pointers
    movq -88(%rbp), %rsi         # q
    leaq 112(%rsi), %rbx         # base_c for i=0
    xorq %rcx, %rcx              # i = 0
    movq %r12, %rdx              # num_cells
    movq %r13, %r8               # coeff_ptr
    movq %r14, %r9               # left_face_ptr
    movq %r15, %r10              # right_face_ptr

.recon_outer_loop:
    # Load coeff for this cell
    vmovsd (%r8,%rcx,8), %xmm0   # coeff in xmm0

    # Compute base addresses for this cell's face storage
    movq %rcx, %rax
    imulq $56, %rax, %rax
    addq %r10, %rax              # %rax = right_face_cell_base
    movq %rcx, %rdx
    imulq $56, %rdx, %rdx
    addq %r9, %rdx               # %rdx = left_face_cell_base

    xorq %r11, %r11              # v = 0

.recon_inner_loop:
    # Load s0..s4 for variable v
    # s0 = base_c - 112 + v*8, s1 = base_c - 56 + v*8, s2 = base_c + v*8, s3 = base_c + 56 + v*8, s4 = base_c + 112 + v*8
    vmovsd -112(%rbx,%r11,8), %xmm1  # s0
    vmovsd -56(%rbx,%r11,8), %xmm2   # s1
    vmovsd (%rbx,%r11,8), %xmm3      # s2
    vmovsd 56(%rbx,%r11,8), %xmm4    # s3
    vmovsd 112(%rbx,%r11,8), %xmm5   # s4

    # ---- Compute b1 ----
    # t1 = s0 - 2*s1 + s2
    vmovsd %xmm1, %xmm6
    vaddsd %xmm3, %xmm6, %xmm6
    vmulsd const_2_0(%rip), %xmm2, %xmm7
    vsubsd %xmm7, %xmm6, %xmm6
    vmulsd %xmm6, %xmm6, %xmm6
    vmulsd const_13_12(%rip), %xmm6, %xmm6  # term1

    # t2 = s0 - 4*s1 + 3*s2
    vmovsd %xmm1, %xmm7
    vmulsd const_4_0(%rip), %xmm2, %xmm8
    vsubsd %xmm8, %xmm7, %xmm7
    vmulsd const_3_0(%rip), %xmm3, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7
    vmulsd %xmm7, %xmm7, %xmm7
    vmulsd const_1_4(%rip), %xmm7, %xmm7   # term2

    vaddsd %xmm7, %xmm6, %xmm6   # b1 in xmm6

    # ---- Compute b2 ----
    # t1 = s1 - 2*s2 + s3
    vmovsd %xmm2, %xmm7
    vaddsd %xmm4, %xmm7, %xmm7
    vmulsd const_2_0(%rip), %xmm3, %xmm8
    vsubsd %xmm8, %xmm7, %xmm7
    vmulsd %xmm7, %xmm7, %xmm7
    vmulsd const_13_12(%rip), %xmm7, %xmm7  # term1

    # t2 = s1 - s3
    vsubsd %xmm4, %xmm2, %xmm8
    vmulsd %xmm8, %xmm8, %xmm8
    vmulsd const_1_4(%rip), %xmm8, %xmm8   # term2

    vaddsd %xmm8, %xmm7, %xmm7   # b2 in xmm7

    # ---- Compute b3 ----
    # t1 = s2 - 2*s3 + s4
    vmovsd %xmm3, %xmm8
    vaddsd %xmm5, %xmm8, %xmm8
    vmulsd const_2_0(%rip), %xmm4, %xmm9
    vsubsd %xmm9, %xmm8, %xmm8
    vmulsd %xmm8, %xmm8, %xmm8
    vmulsd const_13_12(%rip), %xmm8, %xmm8  # term1

    # t2 = 3*s2 - 4*s3 + s4
    vmulsd const_3_0(%rip), %xmm3, %xmm9
    vmulsd const_4_0(%rip), %xmm4, %xmm10
    vsubsd %xmm10, %xmm9, %xmm9
    vaddsd %xmm5, %xmm9, %xmm9
    vmulsd %xmm9, %xmm9, %xmm9
    vmulsd const_1_4(%rip), %xmm9, %xmm9   # term2

    vaddsd %xmm9, %xmm8, %xmm8   # b3 in xmm8

    # tau = |b1 - b3|
    vsubsd %xmm8, %xmm6, %xmm9
    vandpd abs_mask(%rip), %xmm9, %xmm9   # tau in xmm9

    # c1 = 1 + tau/(b1+1e-36), etc.
    vaddsd const_1e_36(%rip), %xmm6, %xmm10
    vdivsd %xmm10, %xmm9, %xmm10
    vaddsd const_1_0(%rip), %xmm10, %xmm10  # c1

    vaddsd const_1e_36(%rip), %xmm7, %xmm11
    vdivsd %xmm11, %xmm9, %xmm11
    vaddsd const_1_0(%rip), %xmm11, %xmm11  # c2

    vaddsd const_1e_36(%rip), %xmm8, %xmm12
    vdivsd %xmm12, %xmm9, %xmm12
    vaddsd const_1_0(%rip), %xmm12, %xmm12  # c3

    # Save c1,c2,c3 for left weights
    vmovsd %xmm10, %xmm6
    vmovsd %xmm11, %xmm7
    vmovsd %xmm12, %xmm8

    # ---- Right weights ----
    vmulsd const_0_1(%rip), %xmm10, %xmm10  # w1 = 0.1*c1
    vmulsd const_0_6(%rip), %xmm11, %xmm11  # w2 = 0.6*c2
    vmulsd const_0_3(%rip), %xmm12, %xmm12  # w3 = 0.3*c3
    vaddsd %xmm11, %xmm10, %xmm13
    vaddsd %xmm12, %xmm13, %xmm13  # sum
    vdivsd %xmm13, %xmm10, %xmm10
    vdivsd %xmm13, %xmm11, %xmm11
    vdivsd %xmm13, %xmm12, %xmm12

    # Right terms
    # TermA = (2*s0 - 7*s1 + 11*s2)/6
    vmulsd const_2_0(%rip), %xmm1, %xmm13
    vmulsd const_7_0(%rip), %xmm2, %xmm14
    vsubsd %xmm14, %xmm13, %xmm13
    vmulsd const_11_0(%rip), %xmm3, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13
    vdivsd const_6_0(%rip), %xmm13, %xmm13

    # TermB = (-s1 + 5*s2 + 2*s3)/6
    vmulsd const_n1_0(%rip), %xmm2, %xmm14
    vmulsd const_5_0(%rip), %xmm3, %xmm15
    vaddsd %xmm15, %xmm14, %xmm14
    vmulsd const_2_0(%rip), %xmm4, %xmm15
    vaddsd %xmm15, %xmm14, %xmm14
    vdivsd const_6_0(%rip), %xmm14, %xmm14

    # TermC = (2*s2 + 5*s3 - s4)/6
    vmulsd const_2_0(%rip), %xmm3, %xmm15
    vmulsd const_5_0(%rip), %xmm4, %xmm13
    vaddsd %xmm13, %xmm15, %xmm15
    vsubsd %xmm5, %xmm15, %xmm15
    vdivsd const_6_0(%rip), %xmm15, %xmm15

    # Right = w1*TermA + w2*TermB + w3*TermC
    vmulsd %xmm13, %xmm10, %xmm10
    vmulsd %xmm14, %xmm11, %xmm11
    vmulsd %xmm15, %xmm12, %xmm12
    vaddsd %xmm11, %xmm10, %xmm10
    vaddsd %xmm12, %xmm10, %xmm10  # Right in xmm10

    # ---- Left weights ----
    vmulsd const_0_3(%rip), %xmm6, %xmm11  # 0.3*c1
    vmulsd const_0_6(%rip), %xmm7, %xmm12  # 0.6*c2
    vmulsd const_0_1(%rip), %xmm8, %xmm13  # 0.1*c3
    vaddsd %xmm12, %xmm11, %xmm14
    vaddsd %xmm13, %xmm14, %xmm14  # sum
    vdivsd %xmm14, %xmm11, %xmm11
    vdivsd %xmm14, %xmm12, %xmm12
    vdivsd %xmm14, %xmm13, %xmm13

    # Left terms
    # TermA' = (-s0 + 5*s1 + 2*s2)/6
    vmulsd const_n1_0(%rip), %xmm1, %xmm14
    vmulsd const_5_0(%rip), %xmm2, %xmm15
    vaddsd %xmm15, %xmm14, %xmm14
    vmulsd const_2_0(%rip), %xmm3, %xmm15
    vaddsd %xmm15, %xmm14, %xmm14
    vdivsd const_6_0(%rip), %xmm14, %xmm14

    # TermB' = (2*s1 + 5*s2 - s3)/6
    vmulsd const_2_0(%rip), %xmm2, %xmm15
    vmulsd const_5_0(%rip), %xmm3, %xmm13
    vaddsd %xmm13, %xmm15, %xmm15
    vsubsd %xmm4, %xmm15, %xmm15
    vdivsd const_6_0(%rip), %xmm15, %xmm15

    # TermC' = (11*s2 - 7*s3 + 2*s4)/6
    vmulsd const_11_0(%rip), %xmm3, %xmm13
    vmulsd const_7_0(%rip), %xmm4, %xmm6
    vsubsd %xmm6, %xmm13, %xmm13
    vmulsd const_2_0(%rip), %xmm5, %xmm6
    vaddsd %xmm6, %xmm13, %xmm13
    vdivsd const_6_0(%rip), %xmm13, %xmm6  # TermC' in xmm6

    # Left = w1'*TermA' + w2'*TermB' + w3'*TermC'
    vmulsd %xmm14, %xmm11, %xmm11
    vmulsd %xmm15, %xmm12, %xmm12
    vmulsd %xmm6, %xmm13, %xmm13
    vaddsd %xmm12, %xmm11, %xmm11
    vaddsd %xmm13, %xmm11, %xmm11  # Left in xmm11

    # Mix with cell value s2 (xmm3) using coeff (xmm0)
    vsubsd %xmm0, const_1_0(%rip), %xmm12  # 1-coeff
    vmulsd %xmm10, %xmm0, %xmm10
    vmulsd %xmm3, %xmm12, %xmm12
    vaddsd %xmm12, %xmm10, %xmm10  # new Right

    vmulsd %xmm11, %xmm0, %xmm11
    vmulsd %xmm3, %xmm12, %xmm12
    vaddsd %xmm12, %xmm11, %xmm11  # new Left

    # Check (Right - s2)*(s2 - Left) <= 0
    vsubsd %xmm3, %xmm10, %xmm12  # Right - s2
    vsubsd %xmm11, %xmm3, %xmm13  # s2 - Left
    vmulsd %xmm13, %xmm12, %xmm12
    vcomisd const_0_0(%rip), %xmm12
    jg .recon_no_flatten
    vmovsd %xmm3, %xmm10
    vmovsd %xmm3, %xmm11
.recon_no_flatten:

    # Enforce floors for density (v=0) and pressure (v=4)
    cmpq $0, %r11
    jne .recon_check_pressure
    movsd -56(%rbp), %xmm12  # smalldens
    vmaxsd %xmm12, %xmm10, %xmm10
    vmaxsd %xmm12, %xmm11, %xmm11
.recon_check_pressure:
    cmpq $4, %r11
    jne .recon_store
    movsd -64(%rbp), %xmm12  # smallpres
    vmaxsd %xmm12, %xmm10, %xmm10
    vmaxsd %xmm12, %xmm11, %xmm11

.recon_store:
    vmovsd %xmm10, (%rax,%r11,8)   # right face
    vmovsd %xmm11, (%rdx,%r11,8)   # left face

    incq %r11
    cmpq $7, %r11
    jl .recon_inner_loop

    # Next cell
    addq $56, %rbx
    incq %rcx
    cmpq %rdx, %rcx
    jl .recon_outer_loop

    # ==================== Step 3: Riemann Solver ====================
    movq -112(%rbp), %rdi        # flux
    movq -96(%rbp), %rsi         # shock
    movq -104(%rbp), %rax        # hybrid
    testq %rax, %rax
    movq %rax, -120(%rbp)        # save hybrid flag (0/1)
    movsd -48(%rbp), %xmm8       # tiny

    # Loop over faces f = 0..n (n = original n)
    movq -80(%rbp), %rcx         # n
    xorq %rdx, %rdx              # f = 0

.riemann_loop:
    # Left state: right_face of cell f-1 -> index f in right_face array (since cell f-1 corresponds to i=f)
    # Right state: left_face of cell f -> index f+1 in left_face array
    movq %rdx, %rax
    imulq $56, %rax, %rax
    addq %r15, %rax              # %rax = right_face + f*56 (left state)
    movq %rdx, %rbx
    incq %rbx
    imulq $56, %rbx, %rbx
    addq %r14, %rbx              # %rbx = left_face + (f+1)*56 (right state)

    # Load left state (7 doubles)
    vmovsd (%rax), %xmm0         # rhoL
    vmovsd 8(%rax), %xmm1        # uL
    vmovsd 16(%rax), %xmm2       # vL
    vmovsd 24(%rax), %xmm3       # wL
    vmovsd 32(%rax), %xmm4       # pL
    vmovsd 40(%rax), %xmm5       # gammaL
    vmovsd 48(%rax), %xmm6       # e_intL

    # Load right state
    vmovsd (%rbx), %xmm7         # rhoR
    vmovsd 8(%rbx), %xmm9        # uR
    vmovsd 16(%rbx), %xmm10      # vR
    vmovsd 24(%rbx), %xmm11      # wR
    vmovsd 32(%rbx), %xmm12      # pR
    vmovsd 40(%rbx), %xmm13      # gammaR
    vmovsd 48(%rbx), %xmm14      # e_intR

    # Check tiny: min(rhoL, rhoR, pL, pR) < tiny -> zero flux
    vminpd %xmm7, %xmm0, %xmm15  # min(rhoL, rhoR)
    vminpd %xmm4, %xmm15, %xmm15 # min(rho, pL)
    vminpd %xmm12, %xmm15, %xmm15 # min(rho, pL, pR)
    vcomisd %xmm8, %xmm15
    jae .riemann_compute         # if min >= tiny, compute flux

    # Zero flux
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%rdx,40)      # mass
    vmovsd %xmm0, 8(%rdi,%rdx,40)     # x-mom
    vmovsd %xmm0, 16(%rdi,%rdx,40)    # y-mom
    vmovsd %xmm0, 24(%rdi,%rdx,40)    # z-mom
    vmovsd %xmm0, 32(%rdi,%rdx,40)    # energy
    jmp .riemann_next

.riemann_compute:
    # Compute sound speeds
    # aL = sqrt(gammaL * pL / rhoL)
    vmulsd %xmm4, %xmm5, %xmm15
    vdivsd %xmm0, %xmm15, %xmm15
    vsqrtsd %xmm15, %xmm15         # aL in xmm15

    # aR = sqrt(gammaR * pR / rhoR)
    vmulsd %xmm12, %xmm13, %xmm14
    vdivsd %xmm7, %xmm14, %xmm14
    vsqrtsd %xmm14, %xmm14         # aR in xmm14

    # Conserved vectors UL, UR
    # We'll store them on stack for later use
    # Stack slots (relative to %rbp):
    # -120: rhoL, -112: rhoL*uL, -104: rhoL*vL, -96: rhoL*wL, -88: energyL
    # -80: rhoR, -72: rhoR*uR, -64: rhoR*vR, -56: rhoR*wR, -48: energyR
    # Also save uL, vL, wL, uR, vR, wR, pL, pR, gammaL, gammaR, aL, aR for wave speeds
    # We'll reload from memory when needed.

    # Compute UL components
    # energyL = 0.5*rhoL*(uL^2+vL^2+wL^2) + e_intL
    vmulsd %xmm1, %xmm1, %xmm14    # uL^2
    vmulsd %xmm2, %xmm2, %xmm0     # vL^2
    vaddsd %xmm0, %xmm14, %xmm14
    vmulsd %xmm3, %xmm3, %xmm0     # wL^2
    vaddsd %xmm0, %xmm14, %xmm14
    vmulsd const_0_5(%rip), %xmm14, %xmm14
    vmulsd %xmm0? Wait, we overwrote xmm0 (rhoL). Need rhoL. Let's save rhoL first.
    # We have rhoL in xmm0 originally, but we used xmm0 for vL^2. Let's reorganize: save rhoL to stack first.
    # Actually, we can reload from memory. Simpler: reload primitives from %rax and %rbx when needed.
    # Given the complexity, we'll compute conserved vectors by reloading primitives from the face state arrays.
    # We'll store the face state pointers and reload.

    # Let's save the face state pointers and recompute conserved vectors with fresh loads.
    # We'll push %rax and %rbx to stack? We have them in registers. We'll keep them.
    # We'll compute UL:
    vmovsd (%rax), %xmm0           # rhoL
    vmovsd 8(%rax), %xmm1          # uL
    vmovsd 16(%rax), %xmm2         # vL
    vmovsd 24(%rax), %xmm3         # wL
    vmovsd 32(%rax), %xmm4         # pL
    vmovsd 40(%rax), %xmm5         # gammaL
    vmovsd 48(%rax), %xmm6         # e_intL

    # energyL
    vmulsd %xmm1, %xmm1, %xmm14
    vmulsd %xmm2, %xmm2, %xmm0
    vaddsd %xmm0, %xmm14, %xmm14
    vmulsd %xmm3, %xmm3, %xmm0
    vaddsd %xmm0, %xmm14, %xmm14
    vmulsd const_0_5(%rip), %xmm14, %xmm14
    vmovsd (%rax), %xmm0           # rhoL again
    vmulsd %xmm0, %xmm14, %xmm14
    vaddsd %xmm6, %xmm14, %xmm14   # energyL

    # rhoL*uL, rhoL*vL, rhoL*wL
    vmulsd %xmm1, %xmm0, %xmm1
    vmulsd %xmm2, %xmm0, %xmm2
    vmulsd %xmm3, %xmm0, %xmm3

    vmovsd %xmm0, -120(%rbp)       # rhoL
    vmovsd %xmm1, -112(%rbp)       # rhoL*uL
    vmovsd %xmm2, -104(%rbp)       # rhoL*vL
    vmovsd %xmm3, -96(%rbp)        # rhoL*wL
    vmovsd %xmm14, -88(%rbp)       # energyL

    # Compute UR
    vmovsd (%rbx), %xmm0           # rhoR
    vmovsd 8(%rbx), %xmm1          # uR
    vmovsd 16(%rbx), %xmm2         # vR
    vmovsd 24(%rbx), %xmm3         # wR
    vmovsd 32(%rbx), %xmm4         # pR
    vmovsd 40(%rbx), %xmm5         # gammaR
    vmovsd 48(%rbx), %xmm6         # e_intR

    vmulsd %xmm1, %xmm1, %xmm14
    vmulsd %xmm2, %xmm2, %xmm0
    vaddsd %xmm0, %xmm14, %xmm14
    vmulsd %xmm3, %xmm3, %xmm0
    vaddsd %xmm0, %xmm14, %xmm14
    vmulsd const_0_5(%rip), %xmm14, %xmm14
    vmovsd (%rbx), %xmm0           # rhoR
    vmulsd %xmm0, %xmm14, %xmm14
    vaddsd %xmm6, %xmm14, %xmm14   # energyR

    vmulsd %xmm1, %xmm0, %xmm1
    vmulsd %xmm2, %xmm0, %xmm2
    vmulsd %xmm3, %xmm0, %xmm3

    vmovsd %xmm0, -80(%rbp)        # rhoR
    vmovsd %xmm1, -72(%rbp)        # rhoR*uR
    vmovsd %xmm2, -64(%rbp)        # rhoR*vR
    vmovsd %xmm3, -56(%rbp)        # rhoR*wR
    vmovsd %xmm14, -48(%rbp)       # energyR

    # Now compute wave speeds SL, SR using Davis estimates
    # Reload primitives for left and right
    vmovsd (%rax), %xmm0           # rhoL
    vmovsd 8(%rax), %xmm1          # uL
    vmovsd 32(%rax), %xmm4         # pL
    vmovsd 40(%rax), %xmm5         # gammaL
    vmulsd %xmm4, %xmm5, %xmm15
    vdivsd %xmm0, %xmm15, %xmm15
    vsqrtsd %xmm15, %xmm15         # aL

    vmovsd (%rbx), %xmm0           # rhoR
    vmovsd 8(%rbx), %xmm9          # uR
    vmovsd 32(%rbx), %xmm12        # pR
    vmovsd 40(%rbx), %xmm13        # gammaR
    vmulsd %xmm12, %xmm13, %xmm14
    vdivsd %xmm0, %xmm14, %xmm14
    vsqrtsd %xmm14, %xmm14         # aR

    # SL = min(uL - aL, uR - aR)
    vsubsd %xmm15, %xmm1, %xmm0    # uL - aL
    vsubsd %xmm14, %xmm9, %xmm1    # uR - aR
    vminsd %xmm1, %xmm0, %xmm0     # SL in xmm0

    # SR = max(uL + aL, uR + aR)
    vaddsd %xmm15, %xmm1, %xmm1    # uL + aL (but xmm1 was uR - aR, need uL again)
    vmovsd 8(%rax), %xmm1          # uL
    vaddsd %xmm15, %xmm1, %xmm1    # uL + aL
    vaddsd %xmm14, %xmm9, %xmm9    # uR + aR
    vmaxsd %xmm9, %xmm1, %xmm1     # SR in xmm1

    # Now we have SL in xmm0, SR in xmm1.
    # Check hybrid and shock flags
    movq -120(%rbp), %rax          # hybrid flag
    testq %rax, %rax
    jz .riemann_hllc               # if hybrid == 0, use HLLC

    # hybrid != 0: check shock flags for cell f-1 and f
    # shock array: shock[i+1] for cell i. Cell f-1 -> index f, cell f -> index f+1
    movq %rdx, %rax                # f
    movb 1(%rsi,%rax,8), %al       # shock[f] (cell f-1)
    testb %al, %al
    jnz .riemann_hll               # if shock flag set, use HLL
    movb 9(%rsi,%rdx,8), %al       # shock[f+1] (cell f)
    testb %al, %al
    jnz .riemann_hll               # if shock flag set, use HLL

.riemann_hllc:
    # HLLC solver
    # If SL >= 0: flux = left physical flux
    # If SR < 0: flux = right physical flux
    # Else: compute contact wave
    vcomisd const_0_0(%rip), %xmm0
    jbe .riemann_sl_ge_0
    vcomisd const_0_0(%rip), %xmm1
    jb .riemann_sr_lt_0
    # Else: SL < 0 and SR >= 0 -> compute contact wave
    jmp .riemann_contact

.riemann_sl_ge_0:
    # flux = left physical flux
    # Left physical flux = UL * uL, with pressure added to x-momentum, energy = (energyL + pL) * uL
    vmovsd -120(%rbp), %xmm2       # rhoL
    vmovsd -112(%rbp), %xmm3       # rhoL*uL
    vmovsd -104(%rbp), %xmm4       # rhoL*vL
    vmovsd -96(%rbp), %xmm5        # rhoL*wL
    vmovsd -88(%rbp), %xmm6        # energyL
    vmovsd 8(%rax), %xmm7          # uL
    vmovsd 32(%rax), %xmm8         # pL

    # mass flux = rhoL * uL = xmm3 (rhoL*uL)
    # x-momentum flux = rhoL*uL*uL + pL = xmm3*uL + pL
    vmulsd %xmm7, %xmm3, %xmm3
    vaddsd %xmm8, %xmm3, %xmm3
    # y-momentum flux = rhoL*vL*uL = xmm4 * uL
    vmulsd %xmm7, %xmm4, %xmm4
    # z-momentum flux = rhoL*wL*uL = xmm5 * uL
    vmulsd %xmm7, %xmm5, %xmm5
    # energy flux = (energyL + pL) * uL
    vaddsd %xmm8, %xmm6, %xmm6
    vmulsd %xmm7, %xmm6, %xmm6

    # Store flux
    vmovsd -112(%rbp), %xmm0       # mass flux = rhoL*uL
    vmovsd %xmm0, (%rdi,%rdx,40)
    vmovsd %xmm3, 8(%rdi,%rdx,40)
    vmovsd %xmm4, 16(%rdi,%rdx,40)
    vmovsd %xmm5, 24(%rdi,%rdx,40)
    vmovsd %xmm6, 32(%rdi,%rdx,40)
    jmp .riemann_next

.riemann_sr_lt_0:
    # flux = right physical flux
    vmovsd -80(%rbp), %xmm2        # rhoR
    vmovsd -72(%rbp), %xmm3        # rhoR*uR
    vmovsd -64(%rbp), %xmm4        # rhoR*vR
    vmovsd -56(%rbp), %xmm5        # rhoR*wR
    vmovsd -48(%rbp), %xmm6        # energyR
    vmovsd 8(%rbx), %xmm7          # uR
    vmovsd 32(%rbx), %xmm8         # pR

    vmulsd %xmm7, %xmm3, %xmm3
    vaddsd %xmm8, %xmm3, %xmm3
    vmulsd %xmm7, %xmm4, %xmm4
    vmulsd %xmm7, %xmm5, %xmm5
    vaddsd %xmm8, %xmm6, %xmm6
    vmulsd %xmm7, %xmm6, %xmm6

    vmovsd -72(%rbp), %xmm0        # mass flux = rhoR*uR
    vmovsd %xmm0, (%rdi,%rdx,40)
    vmovsd %xmm3, 8(%rdi,%rdx,40)
    vmovsd %xmm4, 16(%rdi,%rdx,40)
    vmovsd %xmm5, 24(%rdi,%rdx,40)
    vmovsd %xmm6, 32(%rdi,%rdx,40)
    jmp .riemann_next

.riemann_contact:
    # HLLC contact wave
    # mL = rhoL * (SL - uL), mR = rhoR * (SR - uR)
    # qs = (mR*uR - mL*uL + pL - pR) / (mR - mL)
    # ps = mL*(qs - uL) + pL
    # Choose side based on qs >= 0
    vmovsd -120(%rbp), %xmm2       # rhoL
    vmovsd 8(%rax), %xmm3          # uL
    vmovsd 32(%rax), %xmm4         # pL
    vmovsd -80(%rbp), %xmm5        # rhoR
    vmovsd 8(%rbx), %xmm6          # uR
    vmovsd 32(%rbx), %xmm7         # pR
    # SL in xmm0, SR in xmm1
    vsubsd %xmm3, %xmm0, %xmm8     # SL - uL
    vmulsd %xmm2, %xmm8, %xmm8     # mL
    vsubsd %xmm6, %xmm1, %xmm9     # SR - uR
    vmulsd %xmm5, %xmm9, %xmm9     # mR

    # qs = (mR*uR - mL*uL + pL - pR) / (mR - mL)
    vmulsd %xmm6, %xmm9, %xmm10    # mR*uR
    vmulsd %xmm3, %xmm8, %xmm11    # mL*uL
    vsubsd %xmm11, %xmm10, %xmm10
    vsubsd %xmm7, %xmm4, %xmm11    # pL - pR
    vaddsd %xmm11, %xmm10, %xmm10  # numerator
    vsubsd %xmm8, %xmm9, %xmm11    # mR - mL
    vdivsd %xmm11, %xmm10, %xmm10  # qs in xmm10

    # ps = mL*(qs - uL) + pL
    vsubsd %xmm3, %xmm10, %xmm11   # qs - uL
    vmulsd %xmm8, %xmm11, %xmm11   # mL*(qs - uL)
    vaddsd %xmm4, %xmm11, %xmm11   # ps in xmm11

    # Choose side: if qs >= 0 use left with S=SL, else right with S=SR
    vcomisd const_0_0(%rip), %xmm10
    jb .riemann_right_star

    # Left star state
    # k = S - u = SL - uL (already in xmm8)
    # d = S - qs = SL - qs
    vsubsd %xmm10, %xmm0, %xmm12   # d = SL - qs
    # star density = rhoL * k / d
    vmulsd %xmm2, %xmm8, %xmm13
    vdivsd %xmm12, %xmm13, %xmm13  # rho_star
    # star x-momentum = rho_star * qs
    vmulsd %xmm10, %xmm13, %xmm14
    # star y-momentum = rhoL * vL * k / d
    vmovsd 16(%rax), %xmm15        # vL
    vmulsd %xmm15, %xmm2, %xmm15   # rhoL*vL
    vmulsd %xmm8, %xmm15, %xmm15
    vdivsd %xmm12, %xmm15, %xmm15
    # star z-momentum = rhoL * wL * k / d
    vmovsd 24(%rax), %xmm2         # wL
    vmulsd %xmm2, %xmm13, %xmm2? Wait, we need rhoL*wL * k/d. We have rhoL*wL in -96(%rbp).
    vmovsd -96(%rbp), %xmm2        # rhoL*wL
    vmulsd %xmm8, %xmm2, %xmm2
    vdivsd %xmm12, %xmm2, %xmm2
    # star energy = (energyL * k + ps*qs - pL*uL) / d
    vmovsd -88(%rbp), %xmm3        # energyL
    vmulsd %xmm8, %xmm3, %xmm3
    vmulsd %xmm11, %xmm10, %xmm4   # ps*qs
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd 32(%rax), %xmm4         # pL
    vmovsd 8(%rax), %xmm6          # uL
    vmulsd %xmm6, %xmm4, %xmm4     # pL*uL
    vsubsd %xmm4, %xmm3, %xmm3
    vdivsd %xmm12, %xmm3, %xmm3    # energy_star

    # Flux = left physical flux + SL * (star state - left conserved)
    # Left physical flux components:
    vmovsd -112(%rbp), %xmm4       # mass flux = rhoL*uL
    vmovsd -112(%rbp), %xmm5       # rhoL*uL
    vmovsd 8(%rax), %xmm6          # uL
    vmovsd 32(%rax), %xmm7         # pL
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm7, %xmm5, %xmm5     # x-mom flux
    vmovsd -104(%rbp), %xmm6       # rhoL*vL
    vmulsd %xmm6? Wait, we need uL again.
    vmovsd 8(%rax), %xmm6
    vmulsd %xmm6, -104(%rbp), %xmm6 # y-mom flux
    vmovsd 8(%rax), %xmm7
    vmulsd %xmm7, -96(%rbp), %xmm7  # z-mom flux
    vmovsd -88(%rbp), %xmm8        # energyL
    vaddsd %xmm7? Actually energy flux = (energyL + pL)*uL
    vaddsd 32(%rax), %xmm8, %xmm8
    vmulsd 8(%rax), %xmm8, %xmm8

    # Now add SL * (star - conserved)
    # star conserved: (rho_star, rho_star*qs, star_y, star_z, energy_star)
    # left conserved: (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, energyL)
    # We have SL in xmm0 (but we overwrote xmm0? SL is in xmm0 originally, but we used xmm0 for SL - uL. We still have SL in xmm0? No, we did vsubsd %xmm3, %xmm0, %xmm8 which changed xmm0? Actually vsubsd %xmm3, %xmm0, %xmm8: xmm0 = SL, xmm3 = uL, result in xmm8. So xmm0 still holds SL. Good.
    # Compute differences:
    vsubsd -120(%rbp), %xmm13, %xmm9   # rho_star - rhoL
    vsubsd -112(%rbp), %xmm14, %xmm10  # rho_star*qs - rhoL*uL
    vsubsd -104(%rbp), %xmm15, %xmm11  # star_y - rhoL*vL
    vsubsd -96(%rbp), %xmm2, %xmm12    # star_z - rhoL*wL
    vsubsd -88(%rbp), %xmm3, %xmm13    # energy_star - energyL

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

    # Store flux
    vmovsd %xmm4, (%rdi,%rdx,40)
    vmovsd %xmm5, 8(%rdi,%rdx,40)
    vmovsd %xmm6, 16(%rdi,%rdx,40)
    vmovsd %xmm7, 24(%rdi,%rdx,40)
    vmovsd %xmm8, 32(%rdi,%rdx,40)
    jmp .riemann_next

.riemann_right_star:
    # Right star state (similar but with right side)
    # k = S - u = SR - uR
    vsubsd %xmm6, %xmm1, %xmm8     # SR - uR (xmm6 is uR, xmm1 is SR)
    # d = S - qs = SR - qs
    vsubsd %xmm10, %xmm1, %xmm12   # d = SR - qs
    # star density = rhoR * k / d
    vmulsd %xmm5, %xmm8, %xmm13    # rhoR * k
    vdivsd %xmm12, %xmm13, %xmm13  # rho_star
    # star x-momentum = rho_star * qs
    vmulsd %xmm10, %xmm13, %xmm14
    # star y-momentum = rhoR * vR * k / d
    vmovsd 16(%rbx), %xmm15        # vR
    vmulsd %xmm15, %xmm5, %xmm15   # rhoR*vR
    vmulsd %xmm8, %xmm15, %xmm15
    vdivsd %xmm12, %xmm15, %xmm15
    # star z-momentum = rhoR * wR * k / d
    vmovsd -64(%rbp), %xmm2        # rhoR*vR? Actually rhoR*wR is -56(%rbp)
    vmovsd -56(%rbp), %xmm2        # rhoR*wR
    vmulsd %xmm8, %xmm2, %xmm2
    vdivsd %xmm12, %xmm2, %xmm2
    # star energy = (energyR * k + ps*qs - pR*uR) / d
    vmovsd -48(%rbp), %xmm3        # energyR
    vmulsd %xmm8, %xmm3, %xmm3
    vmulsd %xmm11, %xmm10, %xmm4   # ps*qs
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd 32(%rbx), %xmm4         # pR
    vmovsd 8(%rbx), %xmm6          # uR
    vmulsd %xmm6, %xmm4, %xmm4     # pR*uR
    vsubsd %xmm4, %xmm3, %xmm3
    vdivsd %xmm12, %xmm3, %xmm3    # energy_star

    # Flux = right physical flux + SR * (star state - right conserved)
    # Right physical flux:
    vmovsd -72(%rbp), %xmm4        # mass flux = rhoR*uR
    vmovsd -72(%rbp), %xmm5        # rhoR*uR
    vmovsd 8(%rbx), %xmm6          # uR
    vmovsd 32(%rbx), %xmm7         # pR
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm7, %xmm5, %xmm5     # x-mom flux
    vmovsd -64(%rbp), %xmm6        # rhoR*vR
    vmulsd 8(%rbx), %xmm6, %xmm6   # y-mom flux
    vmovsd -56(%rbp), %xmm7        # rhoR*wR
    vmulsd 8(%rbx), %xmm7, %xmm7   # z-mom flux
    vmovsd -48(%rbp), %xmm8        # energyR
    vaddsd 32(%rbx), %xmm8, %xmm8
    vmulsd 8(%rbx), %xmm8, %xmm8   # energy flux

    # SR in xmm1
    vsubsd -80(%rbp), %xmm13, %xmm9   # rho_star - rhoR
    vsubsd -72(%rbp), %xmm14, %xmm10  # rho_star*qs - rhoR*uR
    vsubsd -64(%rbp), %xmm15, %xmm11  # star_y - rhoR*vR
    vsubsd -56(%rbp), %xmm2, %xmm12   # star_z - rhoR*wR
    vsubsd -48(%rbp), %xmm3, %xmm13   # energy_star - energyR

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

    vmovsd %xmm4, (%rdi,%rdx,40)
    vmovsd %xmm5, 8(%rdi,%rdx,40)
    vmovsd %xmm6, 16(%rdi,%rdx,40)
    vmovsd %xmm7, 24(%rdi,%rdx,40)
    vmovsd %xmm8, 32(%rdi,%rdx,40)
    jmp .riemann_next

.riemann_hll:
    # HLL solver (hybrid with shock)
    # If SL > 0: flux = left physical flux
    # If SR < 0: flux = right physical flux
    # Else: flux = (SR * FL - SL * FR + SR * SL * (UR - UL)) / (SR - SL)
    vcomisd const_0_0(%rip), %xmm0
    ja .riemann_sl_gt_0
    vcomisd const_0_0(%rip), %xmm1
    jb .riemann_sr_lt_0_hll
    # Else: SL <= 0 and SR >= 0
    jmp .riemann_hll_middle

.riemann_sl_gt_0:
    # Same as .riemann_sl_ge_0 but condition is SL > 0 (we already have SL > 0)
    # flux = left physical flux
    # (code duplicated from .riemann_sl_ge_0)
    vmovsd -120(%rbp), %xmm2
    vmovsd -112(%rbp), %xmm3
    vmovsd -104(%rbp), %xmm4
    vmovsd -96(%rbp), %xmm5
    vmovsd -88(%rbp), %xmm6
    vmovsd 8(%rax), %xmm7
    vmovsd 32(%rax), %xmm8

    vmulsd %xmm7, %xmm3, %xmm3
    vaddsd %xmm8, %xmm3, %xmm3
    vmulsd %xmm7, %xmm4, %xmm4
    vmulsd %xmm7, %xmm5, %xmm5
    vaddsd %xmm8, %xmm6, %xmm6
    vmulsd %xmm7, %xmm6, %xmm6

    vmovsd -112(%rbp), %xmm0
    vmovsd %xmm0, (%rdi,%rdx,40)
    vmovsd %xmm3, 8(%rdi,%rdx,40)
    vmovsd %xmm4, 16(%rdi,%rdx,40)
    vmovsd %xmm5, 24(%rdi,%rdx,40)
    vmovsd %xmm6, 32(%rdi,%rdx,40)
    jmp .riemann_next

.riemann_sr_lt_0_hll:
    # flux = right physical flux
    vmovsd -80(%rbp), %xmm2
    vmovsd -72(%rbp), %xmm3
    vmovsd -64(%rbp), %xmm4
    vmovsd -56(%rbp), %xmm5
    vmovsd -48(%rbp), %xmm6
    vmovsd 8(%rbx), %xmm7
    vmovsd 32(%rbx), %xmm8

    vmulsd %xmm7, %xmm3, %xmm3
    vaddsd %xmm8, %xmm3, %xmm3
    vmulsd %xmm7, %xmm4, %xmm4
    vmulsd %xmm7, %xmm5, %xmm5
    vaddsd %xmm8, %xmm6, %xmm6
    vmulsd %xmm7, %xmm6, %xmm6

    vmovsd -72(%rbp), %xmm0
    vmovsd %xmm0, (%rdi,%rdx,40)
    vmovsd %xmm3, 8(%rdi,%rdx,40)
    vmovsd %xmm4, 16(%rdi,%rdx,40)
    vmovsd %xmm5, 24(%rdi,%rdx,40)
    vmovsd %xmm6, 32(%rdi,%rdx,40)
    jmp .riemann_next

.riemann_hll_middle:
    # FL = left physical flux, FR = right physical flux
    # Compute FL
    vmovsd -112(%rbp), %xmm2       # mass flux L
    vmovsd -112(%rbp), %xmm3       # rhoL*uL
    vmovsd 8(%rax), %xmm4          # uL
    vmovsd 32(%rax), %xmm5         # pL
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm5, %xmm3, %xmm3     # x-mom flux L
    vmovsd -104(%rbp), %xmm6
    vmulsd %xmm4, %xmm6, %xmm6     # y-mom flux L
    vmovsd -96(%rbp), %xmm7
    vmulsd %xmm4, %xmm7, %xmm7     # z-mom flux L
    vmovsd -88(%rbp), %xmm8
    vaddsd %xmm5, %xmm8, %xmm8
    vmulsd %xmm4, %xmm8, %xmm8     # energy flux L
    # Store FL in stack slots -200 to -168? We'll use registers and stack.
    # We'll store FL components in xmm2..xmm8, but we need them later. Let's spill to stack.
    vmovsd %xmm2, -200(%rbp)
    vmovsd %xmm3, -192(%rbp)
    vmovsd %xmm6, -184(%rbp)
    vmovsd %xmm7, -176(%rbp)
    vmovsd %xmm8, -168(%rbp)

    # Compute FR
    vmovsd -72(%rbp), %xmm2        # mass flux R
    vmovsd -72(%rbp), %xmm3        # rhoR*uR
    vmovsd 8(%rbx), %xmm4          # uR
    vmovsd 32(%rbx), %xmm5         # pR
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm5, %xmm3, %xmm3     # x-mom flux R
    vmovsd -64(%rbp), %xmm6
    vmulsd %xmm4, %xmm6, %xmm6     # y-mom flux R
    vmovsd -56(%rbp), %xmm7
    vmulsd %xmm4, %xmm7, %xmm7     # z-mom flux R
    vmovsd -48(%rbp), %xmm8
    vaddsd %xmm5, %xmm8, %xmm8
    vmulsd %xmm4, %xmm8, %xmm8     # energy flux R

    # Compute flux = (SR * FL - SL * FR + SR * SL * (UR - UL)) / (SR - SL)
    # SL in xmm0, SR in xmm1
    vsubsd %xmm0, %xmm1, %xmm9     # SR - SL
    vmulsd %xmm1, -200(%rbp), %xmm2 # SR * FL_mass
    vmulsd %xmm0, %xmm2, %xmm3      # SL * FR_mass (xmm2 is FR_mass)
    vsubsd %xmm3, %xmm2, %xmm2
    # SR * SL * (UR_mass - UL_mass)
    vmulsd %xmm1, %xmm0, %xmm3
    vsubsd -120(%rbp), -80(%rbp), %xmm4  # UR_mass - UL_mass? Actually UL_mass = rhoL, UR_mass = rhoR
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vdivsd %xmm9, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi,%rdx,40)

    # x-momentum
    vmulsd %xmm1, -192(%rbp), %xmm2
    vmulsd %xmm0, %xmm3, %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
    vmulsd %xmm1, %xmm0, %xmm3
    vsubsd -112(%rbp), -72(%rbp), %xmm4  # rhoR*uR - rhoL*uL
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vdivsd %xmm9, %xmm2, %xmm2
    vmovsd %xmm2, 8(%rdi,%rdx,40)

    # y-momentum
    vmulsd %xmm1, -184(%rbp), %xmm2
    vmulsd %xmm0, %xmm6, %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
    vmulsd %xmm1, %xmm0, %xmm3
    vsubsd -104(%rbp), -64(%rbp), %xmm4  # rhoR*vR - rhoL*vL
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vdivsd %xmm9, %xmm2, %xmm2
    vmovsd %xmm2, 16(%rdi,%rdx,40)

    # z-momentum
    vmulsd %xmm1, -176(%rbp), %xmm2
    vmulsd %xmm0, %xmm7, %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
    vmulsd %xmm1, %xmm0, %xmm3
    vsubsd -96(%rbp), -56(%rbp), %xmm4   # rhoR*wR - rhoL*wL
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vdivsd %xmm9, %xmm2, %xmm2
    vmovsd %xmm2, 24(%rdi,%rdx,40)

    # energy
    vmulsd %xmm1, -168(%rbp), %xmm2
    vmulsd %xmm0, %xmm8, %xmm3
    vsubsd %xmm3, %xmm2, %xmm2
    vmulsd %xmm1, %xmm0, %xmm3
    vsubsd -88(%rbp), -48(%rbp), %xmm4   # energyR - energyL
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vdivsd %xmm9, %xmm2, %xmm2
    vmovsd %xmm2, 32(%rdi,%rdx,40)
    jmp .riemann_next

.riemann_next:
    incq %rdx
    cmpq %rcx, %rdx
    jle .riemann_loop

    # ==================== Step 4: Viscosity ====================
    movsd -72(%rbp), %xmm8       # cvisc
    vcomisd const_0_0(%rip), %xmm8
    je .viscosity_done

    # Loop over faces f = 0..n
    movq -80(%rbp), %rcx         # n
    xorq %rdx, %rdx              # f = 0
    movq -88(%rbp), %rsi         # q pointer

.viscosity_loop:
    # Cell A = f-1, Cell B = f
    # q index for cell i: base = q + 56*(i+3)
    # For cell f-1: i = f-1 -> base = q + 56*(f+2)
    # For cell f:   i = f   -> base = q + 56*(f+3)
    movq %rdx, %rax
    addq $2, %rax
    imulq $56, %rax, %rax
    addq %rsi, %rax              # %rax = q + 56*(f+2) -> cell A
    movq %rdx, %rbx
    addq $3, %rbx
    imulq $56, %rbx, %rbx
    addq %rsi, %rbx              # %rbx = q + 56*(f+3) -> cell B

    # Load u_A and u_B
    vmovsd 8(%rax), %xmm0        # u_A
    vmovsd 8(%rbx), %xmm1        # u_B
    vsubsd %xmm1, %xmm0, %xmm0   # u_A - u_B
    vmaxsd const_0_0(%rip), %xmm0, %xmm0  # max(u_A - u_B, 0)
    vmulsd %xmm8, %xmm0, %xmm0   # nu = cvisc * max(u_A - u_B, 0)

    # Compute conserved vectors for A and B (same as before)
    # We'll compute UA and UB on the fly and add nu*(UA - UB) to flux
    # Flux is at %rdi + f*40

    # Load primitives for A
    vmovsd (%rax), %xmm1         # rhoA
    vmovsd 8(%rax), %xmm2        # uA
    vmovsd 16(%rax), %xmm3       # vA
    vmovsd 24(%rax), %xmm4       # wA
    vmovsd 48(%rax), %xmm5       # e_intA

    # UA = (rhoA, rhoA*uA, rhoA*vA, rhoA*wA, 0.5*rhoA*(uA^2+vA^2+wA^2) + e_intA)
    vmulsd %xmm2, %xmm1, %xmm6   # rhoA*uA
    vmulsd %xmm3, %xmm1, %xmm7   # rhoA*vA
    vmulsd %xmm4, %xmm1, %xmm8   # rhoA*wA
    vmulsd %xmm2, %xmm2, %xmm9
    vmulsd %xmm3, %xmm3, %xmm10
    vaddsd %xmm10, %xmm9, %xmm9
    vmulsd %xmm4, %xmm4, %xmm10
    vaddsd %xmm10, %xmm9, %xmm9
    vmulsd const_0_5(%rip), %xmm9, %xmm9
    vmulsd %xmm1, %xmm9, %xmm9
    vaddsd %xmm5, %xmm9, %xmm9   # energyA

    # Load primitives for B
    vmovsd (%rbx), %xmm1         # rhoB
    vmovsd 8(%rbx), %xmm2        # uB
    vmovsd 16(%rbx), %xmm3       # vB
    vmovsd 24(%rbx), %xmm4       # wB
    vmovsd 48(%rbx), %xmm5       # e_intB

    vmulsd %xmm2, %xmm1, %xmm10  # rhoB*uB
    vmulsd %xmm3, %xmm1, %xmm11  # rhoB*vB
    vmulsd %xmm4, %xmm1, %xmm12  # rhoB*wB
    vmulsd %xmm2, %xmm2, %xmm13
    vmulsd %xmm3, %xmm3, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13
    vmulsd %xmm4, %xmm4, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13
    vmulsd const_0_5(%rip), %xmm13, %xmm13
    vmulsd %xmm1, %xmm13, %xmm13
    vaddsd %xmm5, %xmm13, %xmm13 # energyB

    # Compute UA - UB
    vsubsd %xmm1, %xmm1, %xmm1? Wait, we need differences:
    # rhoA - rhoB: we have rhoA in %xmm1? No, we overwrote %xmm1 with rhoB. We saved rhoA? We have rhoA in %xmm1 originally but overwrote. Let's reload or save.
    # We'll recompute differences using saved values? We have UA components in xmm1, xmm6, xmm7, xmm8, xmm9? Actually we have:
    # UA: rhoA in xmm1 (but overwritten), rhoA*uA in xmm6, rhoA*vA in xmm7, rhoA*wA in xmm8, energyA in xmm9.
    # UB: rhoB in xmm1, rhoB*uB in xmm10, rhoB*vB in xmm11, rhoB*wB in xmm12, energyB in xmm13.
    # We lost rhoA. Let's save rhoA before overwriting.
    # We'll restructure: save UA components to stack or registers.
    # Given the register pressure, we'll spill UA to stack slots -200..-168 again.
    vmovsd (%rax), %xmm1         # rhoA (reload)
    vmovsd %xmm1, -200(%rbp)
    vmovsd %xmm6, -192(%rbp)     # rhoA*uA
    vmovsd %xmm7, -184(%rbp)     # rhoA*vA
    vmovsd %xmm8, -176(%rbp)     # rhoA*wA
    vmovsd %xmm9, -168(%rbp)     # energyA

    # Now UB components are in xmm1 (rhoB), xmm10, xmm11, xmm12, xmm13.
    # Compute differences:
    vsubsd %xmm1, -200(%rbp), %xmm1  # rhoB - rhoA? Actually we want UA - UB = rhoA - rhoB.
    vsubsd %xmm1, -200(%rbp), %xmm1? Let's do UA - UB:
    vmovsd -200(%rbp), %xmm2       # rhoA
    vsubsd %xmm1, %xmm2, %xmm2     # rhoA - rhoB
    vmovsd -192(%rbp), %xmm3       # rhoA*uA
    vsubsd %xmm10, %xmm3, %xmm3
    vmovsd -184(%rbp), %xmm4       # rhoA*vA
    vsubsd %xmm11, %xmm4, %xmm4
    vmovsd -176(%rbp), %xmm5       # rhoA*wA
    vsubsd %xmm12, %xmm5, %xmm5
    vmovsd -168(%rbp), %xmm6       # energyA
    vsubsd %xmm13, %xmm6, %xmm6

    # Multiply by nu (in xmm0)
    vmulsd %xmm0, %xmm2, %xmm2
    vmulsd %xmm0, %xmm3, %xmm3
    vmulsd %xmm0, %xmm4, %xmm4
    vmulsd %xmm0, %xmm5, %xmm5
    vmulsd %xmm0, %xmm6, %xmm6

    # Add to flux
    vaddsd %xmm2, (%rdi,%rdx,40), %xmm2
    vmovsd %xmm2, (%rdi,%rdx,40)
    vaddsd %xmm3, 8(%rdi,%rdx,40), %xmm3
    vmovsd %xmm3, 8(%rdi,%rdx,40)
    vaddsd %xmm4, 16(%rdi,%rdx,40), %xmm4
    vmovsd %xmm4, 16(%rdi,%rdx,40)
    vaddsd %xmm5, 24(%rdi,%rdx,40), %xmm5
    vmovsd %xmm5, 24(%rdi,%rdx,40)
    vaddsd %xmm6, 32(%rdi,%rdx,40), %xmm6
    vmovsd %xmm6, 32(%rdi,%rdx,40)

    incq %rdx
    cmpq %rcx, %rdx
    jle .viscosity_loop

.viscosity_done:
    # Epilogue: restore stack and return
    # Deallocate temporary arrays
    movq %r12, %rax
    imulq $120, %rax, %rax
    addq $31, %rax
    andq $-32, %rax
    addq %rax, %rsp

    addq $104, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size ni_faceflux, .-ni_faceflux
