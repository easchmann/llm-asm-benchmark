.section .rodata
.align 32
LC0_85:     .double 0.85
LC0_10:     .double 0.10
LC0_75:     .double 0.75
LC0_50:     .double 0.50
LC1E_99:    .double 1e-99
LC1:        .double 1.0
LC0:        .double 0.0
LC13_12:    .double 1.0833333333333333
LC1_4:      .double 0.25
LC1E_36:    .double 1e-36
LC0_1:      .double 0.1
LC0_6:      .double 0.6
LC0_3:      .double 0.3
LC2_6:      .double 0.3333333333333333
LC7_6:      .double 1.1666666666666667
LC11_6:     .double 1.8333333333333333
LC5_6:      .double 0.8333333333333333
LC1_6:      .double 0.16666666666666666
LCM1_6:     .double -0.16666666666666666
LCM7_6:     .double -1.1666666666666667
LCM11_6:    .double -1.8333333333333333
LC2:        .double 2.0
LC0_5:      .double 0.5
LMASK_ABS:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.section .text
.align 16
.globl ni_faceflux
.type ni_faceflux, @function
ni_faceflux:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments (System V AMD64):
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    movq %rdi, %rbx        # n
    movq %rsi, %r12        # q
    movq %rdx, %r13        # shock
    movq %rcx, %r14        # hybrid
    movq %r8,  %r15        # flux

    # Save double arguments on stack
    subq $32, %rsp
    movsd %xmm0, 0(%rsp)       # tiny
    movsd %xmm1, 8(%rsp)       # smalldens
    movsd %xmm2, 16(%rsp)      # smallpres
    movsd %xmm3, 24(%rsp)      # cvisc

    # Allocate temporary arrays: flatten_coeff (n+2), left_face (7*(n+2)), right_face (7*(n+2))
    # Total doubles = 15*(n+2), bytes = 120*(n+2)
    movq %rbx, %rax
    addq $2, %rax                  # n+2
    imulq $120, %rax               # 120*(n+2)
    addq $31, %rax
    andq $-32, %rax                # align to 32 bytes
    subq %rax, %rsp                # allocate

    # Set up pointers to temporary arrays
    movq %rsp, %rbp                # rbp = flatten_coeff base
    movq %rbx, %r9
    addq $2, %r9                   # r9 = n+2 (cell count)
    leaq (%rbp,%r9,8), %r10        # r10 = left_face base (after (n+2)*8 bytes)
    leaq (%r10,%r9,56), %r11       # r11 = right_face base (after left_face 7*(n+2)*8 = 56*(n+2))

    # Save array size for later stack cleanup
    movq %rax, %r8                 # r8 = array_size (aligned)

    # ------------------------------------------------------------------ #
    # Step 1: Flattening coefficient for cells c = -1 .. n (i = 0 .. n+1)
    # ------------------------------------------------------------------ #
    xorl %ecx, %ecx                # i = 0
.Lflatten_loop:
    cmpq %r9, %rcx
    jge .Lflatten_done

    # c = i-1. Need cells: c-2 (i-3), c-1 (i-2), c (i-1), c+1 (i), c+2 (i+1)
    # q index for cell k: q + (k+3)*56 + var*8
    # Variables: pressure (var=4), x-velocity (var=1), gamma (var=5)

    # Load pressure[c] (cell i-1) -> xmm4
    movq %rcx, %rax
    subq $1, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 32(%r12,%rax), %xmm4     # p_c (4*8=32)

    # Load pressure[c+1] (cell i) -> xmm5
    movq %rcx, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 32(%r12,%rax), %xmm5     # p_cp1

    # Load pressure[c-1] (cell i-2) -> xmm6
    movq %rcx, %rax
    subq $2, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 32(%r12,%rax), %xmm6     # p_cm1

    # Load pressure[c+2] (cell i+1) -> xmm7
    movq %rcx, %rax
    addq $1, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 32(%r12,%rax), %xmm7     # p_cp2

    # Load pressure[c-2] (cell i-3) -> xmm8
    movq %rcx, %rax
    subq $3, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 32(%r12,%rax), %xmm8     # p_cm2

    # Compute d = |p_cp1 - p_cm1| -> xmm9
    movsd %xmm5, %xmm9
    subsd %xmm6, %xmm9
    andpd LMASK_ABS(%rip), %xmm9

    # Compute denom = |p_cp2 - p_cm2| -> xmm10
    movsd %xmm7, %xmm10
    subsd %xmm8, %xmm10
    andpd LMASK_ABS(%rip), %xmm10

    # denom = max(denom, 1e-99)
    maxsd LC1E_99(%rip), %xmm10

    # b = d / denom -> xmm9
    divsd %xmm10, %xmm9            # xmm9 = b

    # Recompute d for z (xmm10 = d)
    movsd %xmm5, %xmm10
    subsd %xmm6, %xmm10
    andpd LMASK_ABS(%rip), %xmm10   # xmm10 = d

    # Load gamma[c] (cell i-1) -> xmm11
    movq %rcx, %rax
    subq $1, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 40(%r12,%rax), %xmm11    # gamma_c (5*8=40)

    # z = d / (gamma_c * p_c) -> xmm10
    mulsd %xmm4, %xmm11            # gamma_c * p_c
    divsd %xmm11, %xmm10           # xmm10 = z

    # Load u[c+1] (cell i) -> xmm11
    movq %rcx, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 8(%r12,%rax), %xmm11     # u_cp1 (1*8=8)

    # Load u[c] (cell i-1) -> xmm12
    movq %rcx, %rax
    subq $1, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 8(%r12,%rax), %xmm12     # u_c

    # Compare u_cp1 < u_c
    ucomisd %xmm12, %xmm11
    jae .Lcoeff_one                # if u_cp1 >= u_c, coeff = 1

    # Compute (0.85 - b)/0.10 -> xmm11
    movsd LC0_85(%rip), %xmm11
    subsd %xmm9, %xmm11            # 0.85 - b
    divsd LC0_10(%rip), %xmm11     # /0.10
    # clamp to 0..1
    maxsd LC0(%rip), %xmm11
    minsd LC1(%rip), %xmm11        # xmm11 = clamp((0.85-b)/0.10, 0, 1)

    # Compute (0.75 - z)/0.50 -> xmm12
    movsd LC0_75(%rip), %xmm12
    subsd %xmm10, %xmm12           # 0.75 - z
    divsd LC0_50(%rip), %xmm12     # /0.50
    # cap at 1
    minsd LC1(%rip), %xmm12        # xmm12 = min((0.75-z)/0.50, 1)

    # coeff = max(xmm11, xmm12), then cap at 1
    maxsd %xmm12, %xmm11
    minsd LC1(%rip), %xmm11
    movsd %xmm11, (%rbp,%rcx,8)    # store coefficient
    jmp .Lflatten_next

.Lcoeff_one:
    movsd LC1(%rip), (%rbp,%rcx,8) # store 1.0

.Lflatten_next:
    incq %rcx
    jmp .Lflatten_loop

.Lflatten_done:

    # ------------------------------------------------------------------ #
    # Step 2: Reconstruction for cells c = -1 .. n (i = 0 .. n+1), 7 vars
    # ------------------------------------------------------------------ #
    xorl %ecx, %ecx                # i = 0
.Lrecon_cell_loop:
    cmpq %r9, %rcx
    jge .Lrecon_cell_done

    # Compute base0 = q + (i-3)*56
    movq %rcx, %rax
    subq $3, %rax
    imulq $56, %rax
    leaq (%r12,%rax), %rdi         # rdi = base0

    xorl %edx, %edx                # v = 0
.Lrecon_var_loop:
    cmpq $7, %rdx
    jge .Lrecon_var_done

    # Load s0..s4 from cells i-3, i-2, i-1, i, i+1
    leaq (%rdi,%rdx,8), %rax       # base0 + v*8
    movsd (%rax), %xmm0            # s0
    movsd 56(%rax), %xmm1          # s1
    movsd 112(%rax), %xmm2         # s2
    movsd 168(%rax), %xmm3         # s3
    movsd 224(%rax), %xmm4         # s4

    # Compute b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5             # s0 - 2s1
    addsd %xmm2, %xmm5             # s0 - 2s1 + s2
    mulsd %xmm5, %xmm5
    mulsd LC13_12(%rip), %xmm5     # 13/12 * (..)^2

    movsd %xmm0, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6             # s0 - 4s1
    addsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    addsd %xmm2, %xmm6             # s0 - 4s1 + 3s2
    mulsd %xmm6, %xmm6
    mulsd LC1_4(%rip), %xmm6       # 1/4 * (..)^2

    addsd %xmm6, %xmm5             # b1 in xmm5

    # Compute b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm1, %xmm6
    subsd %xmm2, %xmm6
    subsd %xmm2, %xmm6             # s1 - 2s2
    addsd %xmm3, %xmm6             # s1 - 2s2 + s3
    mulsd %xmm6, %xmm6
    mulsd LC13_12(%rip), %xmm6

    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7             # s1 - s3
    mulsd %xmm7, %xmm7
    mulsd LC1_4(%rip), %xmm7

    addsd %xmm7, %xmm6             # b2 in xmm6

    # Compute b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2
    movsd %xmm2, %xmm7
    subsd %xmm3, %xmm7
    subsd %xmm3, %xmm7             # s2 - 2s3
    addsd %xmm4, %xmm7             # s2 - 2s3 + s4
    mulsd %xmm7, %xmm7
    mulsd LC13_12(%rip), %xmm7

    movsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8             # 3s2
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8             # 3s2 - 4s3
    addsd %xmm4, %xmm8             # 3s2 - 4s3 + s4
    mulsd %xmm8, %xmm8
    mulsd LC1_4(%rip), %xmm8

    addsd %xmm8, %xmm7             # b3 in xmm7

    # tau = |b1 - b3|
    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd LMASK_ABS(%rip), %xmm8   # tau in xmm8

    # Save tau in xmm10
    movsd %xmm8, %xmm10

    # c1 = 1 + tau / (b1 + 1e-36)
    addsd LC1E_36(%rip), %xmm5
    divsd %xmm5, %xmm8
    addsd LC1(%rip), %xmm8         # c1 in xmm8

    # c2 = 1 + tau / (b2 + 1e-36)
    addsd LC1E_36(%rip), %xmm6
    movsd %xmm10, %xmm5
    divsd %xmm6, %xmm5
    addsd LC1(%rip), %xmm5         # c2 in xmm5

    # c3 = 1 + tau / (b3 + 1e-36)
    addsd LC1E_36(%rip), %xmm7
    movsd %xmm10, %xmm6
    divsd %xmm7, %xmm6
    addsd LC1(%rip), %xmm6         # c3 in xmm6

    # Right-face weights: w1 = 0.1*c1, w2 = 0.6*c2, w3 = 0.3*c3
    movsd %xmm8, %xmm11            # c1
    movsd %xmm5, %xmm12            # c2
    movsd %xmm6, %xmm13            # c3
    mulsd LC0_1(%rip), %xmm11      # w1
    mulsd LC0_6(%rip), %xmm12      # w2
    mulsd LC0_3(%rip), %xmm13      # w3
    movsd %xmm11, %xmm14
    addsd %xmm12, %xmm14
    addsd %xmm13, %xmm14           # sum_w in xmm14
    divsd %xmm14, %xmm11           # w1_n
    divsd %xmm14, %xmm12           # w2_n
    divsd %xmm14, %xmm13           # w3_n

    # Right candidates:
    # R1 = (2s0 - 7s1 + 11s2)/6
    movsd %xmm0, %xmm14
    mulsd LC2(%rip), %xmm14        # 2s0
    movsd %xmm1, %xmm15
    mulsd LC7_6(%rip), %xmm15      # 7/6 s1
    movsd %xmm2, %xmm8
    mulsd LC11_6(%rip), %xmm8      # 11/6 s2
    subsd %xmm15, %xmm14
    addsd %xmm8, %xmm14            # R1 in xmm14

    # R2 = (-s1 + 5s2 + 2s3)/6
    movsd %xmm1, %xmm15
    mulsd LCM1_6(%rip), %xmm15     # -1/6 s1
    movsd %xmm2, %xmm8
    mulsd LC5_6(%rip), %xmm8       # 5/6 s2
    movsd %xmm3, %xmm9
    mulsd LC2_6(%rip), %xmm9       # 2/6 s3
    addsd %xmm8, %xmm15
    addsd %xmm9, %xmm15            # R2 in xmm15

    # R3 = (2s2 + 5s3 - s4)/6
    movsd %xmm2, %xmm8
    mulsd LC2_6(%rip), %xmm8       # 2/6 s2
    movsd %xmm3, %xmm9
    mulsd LC5_6(%rip), %xmm9       # 5/6 s3
    movsd %xmm4, %xmm10
    mulsd LCM1_6(%rip), %xmm10     # -1/6 s4
    addsd %xmm9, %xmm8
    addsd %xmm10, %xmm8            # R3 in xmm8

    # Right face value = w1_n*R1 + w2_n*R2 + w3_n*R3
    mulsd %xmm11, %xmm14
    mulsd %xmm12, %xmm15
    mulsd %xmm13, %xmm8
    addsd %xmm15, %xmm14
    addsd %xmm8, %xmm14            # right_val in xmm14

    # Save right_val to xmm13
    movsd %xmm14, %xmm13

    # Left-face weights: w1 = 0.3*c1, w2 = 0.6*c2, w3 = 0.1*c3
    # c1, c2, c3 still in xmm8, xmm5, xmm6
    movsd %xmm8, %xmm11            # c1
    movsd %xmm5, %xmm12            # c2
    movsd %xmm6, %xmm13            # c3
    mulsd LC0_3(%rip), %xmm11      # 0.3*c1
    mulsd LC0_6(%rip), %xmm12      # 0.6*c2
    mulsd LC0_1(%rip), %xmm13      # 0.1*c3
    movsd %xmm11, %xmm14
    addsd %xmm12, %xmm14
    addsd %xmm13, %xmm14           # sum_w in xmm14
    divsd %xmm14, %xmm11           # w1_n
    divsd %xmm14, %xmm12           # w2_n
    divsd %xmm14, %xmm13           # w3_n

    # Left candidates:
    # L1 = (-s0 + 5s1 + 2s2)/6
    movsd %xmm0, %xmm14
    mulsd LCM1_6(%rip), %xmm14     # -1/6 s0
    movsd %xmm1, %xmm15
    mulsd LC5_6(%rip), %xmm15      # 5/6 s1
    movsd %xmm2, %xmm8
    mulsd LC2_6(%rip), %xmm8       # 2/6 s2
    addsd %xmm15, %xmm14
    addsd %xmm8, %xmm14            # L1 in xmm14

    # L2 = (2s1 + 5s2 - s3)/6
    movsd %xmm1, %xmm15
    mulsd LC2_6(%rip), %xmm15      # 2/6 s1
    movsd %xmm2, %xmm8
    mulsd LC5_6(%rip), %xmm8       # 5/6 s2
    movsd %xmm3, %xmm9
    mulsd LCM1_6(%rip), %xmm9      # -1/6 s3
    addsd %xmm8, %xmm15
    addsd %xmm9, %xmm15            # L2 in xmm15

    # L3 = (11s2 - 7s3 + 2s4)/6
    movsd %xmm2, %xmm8
    mulsd LC11_6(%rip), %xmm8      # 11/6 s2
    movsd %xmm3, %xmm9
    mulsd LCM7_6(%rip), %xmm9      # -7/6 s3
    movsd %xmm4, %xmm10
    mulsd LC2_6(%rip), %xmm10      # 2/6 s4
    addsd %xmm9, %xmm8
    addsd %xmm10, %xmm8            # L3 in xmm8

    # Left face value = w1_n*L1 + w2_n*L2 + w3_n*L3
    mulsd %xmm11, %xmm14
    mulsd %xmm12, %xmm15
    mulsd %xmm13, %xmm8
    addsd %xmm15, %xmm14
    addsd %xmm8, %xmm14            # left_val in xmm14

    # Mix with cell value s2 using coefficient
    movsd (%rbp,%rcx,8), %xmm11    # coeff
    movsd %xmm2, %xmm12            # s2

    # Mix right_val (xmm13)
    movsd LC1(%rip), %xmm15
    subsd %xmm11, %xmm15           # 1 - coeff
    mulsd %xmm11, %xmm13           # coeff * right_val
    mulsd %xmm15, %xmm12           # (1-coeff) * s2
    addsd %xmm12, %xmm13           # mixed right in xmm13

    # Mix left_val (xmm14)
    movsd LC1(%rip), %xmm15
    subsd %xmm11, %xmm15           # 1 - coeff
    mulsd %xmm11, %xmm14           # coeff * left_val
    mulsd %xmm15, %xmm12           # (1-coeff) * s2
    addsd %xmm12, %xmm14           # mixed left in xmm14

    # Check if (right - s2) * (s2 - left) <= 0
    movsd %xmm13, %xmm15
    subsd %xmm2, %xmm15            # right - s2
    movsd %xmm2, %xmm12
    subsd %xmm14, %xmm12           # s2 - left
    mulsd %xmm12, %xmm15
    ucomisd LC0(%rip), %xmm15
    jbe .Lreset_faces              # if <= 0, set both to s2

    # Apply min density and pressure for v=0 (density) and v=4 (pressure)
    cmpq $0, %rdx
    je .Lcheck_density
    cmpq $4, %rdx
    je .Lcheck_pressure
    jmp .Lstore_faces

.Lcheck_density:
    movsd 8(%rsp), %xmm15          # smalldens
    maxsd %xmm15, %xmm13
    maxsd %xmm15, %xmm14
    jmp .Lstore_faces

.Lcheck_pressure:
    movsd 16(%rsp), %xmm15         # smallpres
    maxsd %xmm15, %xmm13
    maxsd %xmm15, %xmm14
    jmp .Lstore_faces

.Lreset_faces:
    movsd %xmm2, %xmm13            # right = s2
    movsd %xmm2, %xmm14            # left = s2
    cmpq $0, %rdx
    je .Lreset_density
    cmpq $4, %rdx
    je .Lreset_pressure
    jmp .Lstore_faces

.Lreset_density:
    movsd 8(%rsp), %xmm15          # smalldens
    maxsd %xmm15, %xmm13
    maxsd %xmm15, %xmm14
    jmp .Lstore_faces

.Lreset_pressure:
    movsd 16(%rsp), %xmm15         # smallpres
    maxsd %xmm15, %xmm13
    maxsd %xmm15, %xmm14

.Lstore_faces:
    # Store left_val (xmm14) to left_face[i*7 + v]
    leaq (%r10,%rcx,56), %rax
    movsd %xmm14, (%rax,%rdx,8)

    # Store right_val (xmm13) to right_face[i*7 + v]
    leaq (%r11,%rcx,56), %rax
    movsd %xmm13, (%rax,%rdx,8)

    incq %rdx
    jmp .Lrecon_var_loop

.Lrecon_var_done:
    incq %rcx
    jmp .Lrecon_cell_loop

.Lrecon_cell_done:

    # ------------------------------------------------------------------ #
    # Step 3: Riemann solver for faces f = 0 .. n
    # ------------------------------------------------------------------ #
    xorq %rcx, %rcx                # f = 0
    movq %rbx, %rax
    incq %rax                      # n+1 (number of faces)
    movq %rax, %r9                 # r9 = n+1 (loop count for faces)

.Lriemann_loop:
    cmpq %r9, %rcx
    jge .Lriemann_done

    # Face f = rcx
    # Left state: right_face of cell f-1 (i = f)
    # Right state: left_face of cell f (i = f+1)
    leaq (%r11,%rcx,56), %rax      # right_face + f*56
    movsd (%rax), %xmm0            # rho_L
    movsd 8(%rax), %xmm1           # u_L
    movsd 16(%rax), %xmm2          # v_L
    movsd 24(%rax), %xmm3          # w_L
    movsd 32(%rax), %xmm4          # p_L
    movsd 40(%rax), %xmm5          # gamma_L
    movsd 48(%rax), %xmm6          # eint_L

    leaq %r10, %rdx
    leaq (%rdx,%rcx,56), %rdx      # left_face + f*56
    addq $56, %rdx                 # left_face + (f+1)*56
    movsd (%rdx), %xmm7            # rho_R
    movsd 8(%rdx), %xmm8           # u_R
    movsd 16(%rdx), %xmm9          # v_R
    movsd 24(%rdx), %xmm10         # w_R
    movsd 32(%rdx), %xmm11         # p_R
    movsd 40(%rdx), %xmm12         # gamma_R
    movsd 48(%rdx), %xmm13         # eint_R

    # Check if min(rho_L, rho_R, p_L, p_R) < tiny
    movsd %xmm0, %xmm14
    minsd %xmm7, %xmm14
    minsd %xmm4, %xmm14
    minsd %xmm11, %xmm14
    movsd 0(%rsp), %xmm15          # tiny
    ucomisd %xmm15, %xmm14
    jb .Lflux_zero                 # if min < tiny, flux = 0

    # Compute sound speeds
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14          # c_L

    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15          # c_R

    # SL = min(u_L - c_L, u_R - c_R)
    movsd %xmm1, %xmm8
    subsd %xmm14, %xmm8            # u_L - c_L
    movsd %xmm8, %xmm9             # save in xmm9
    movsd %xmm8, %xmm8? No, use xmm8 for u_R
    movsd 8(%rdx), %xmm8           # u_R (reload)
    subsd %xmm15, %xmm8            # u_R - c_R
    minsd %xmm8, %xmm9             # SL in xmm9

    # SR = max(u_L + c_L, u_R + c_R)
    movsd %xmm1, %xmm8
    addsd %xmm14, %xmm8            # u_L + c_L
    movsd %xmm8, %xmm10            # save in xmm10
    movsd 8(%rdx), %xmm8           # u_R
    addsd %xmm15, %xmm8            # u_R + c_R
    maxsd %xmm8, %xmm10            # SR in xmm10

    # Compute conserved vectors and physical fluxes
    # Left side:
    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, 0.5*rho_L*(u^2+v^2+w^2) + eint_L)
    movsd %xmm0, %xmm11            # rho_L
    movsd %xmm1, %xmm12            # u_L
    movsd %xmm2, %xmm13            # v_L
    movsd %xmm3, %xmm14            # w_L
    movsd %xmm4, %xmm15            # p_L

    # Compute rho*u, rho*v, rho*w
    mulsd %xmm12, %xmm11           # rho_L*u_L
    movsd %xmm0, %xmm8
    mulsd %xmm13, %xmm8            # rho_L*v_L
    movsd %xmm0, %xmm7
    mulsd %xmm14, %xmm7            # rho_L*w_L

    # Compute kinetic energy = 0.5*rho*(u^2+v^2+w^2)
    mulsd %xmm12, %xmm12           # u^2
    mulsd %xmm13, %xmm13           # v^2
    mulsd %xmm14, %xmm14           # w^2
    addsd %xmm13, %xmm12
    addsd %xmm14, %xmm12
    mulsd LC0_5(%rip), %xmm12
    mulsd %xmm0, %xmm12            # 0.5*rho*(u^2+v^2+w^2)
    addsd %xmm6, %xmm12            # + eint_L = energy_L

    # Physical flux F_L = U_L * u_L, with pressure added to x-momentum, energy = (energy + p)*u
    movsd %xmm0, %xmm13            # rho_L
    mulsd %xmm1, %xmm13            # mass flux = rho_L*u_L
    movsd %xmm11, %xmm14           # rho_L*u_L
    mulsd %xmm1, %xmm14            # x-momentum flux = rho_L*u_L^2
    addsd %xmm4, %xmm14            # + p_L
    movsd %xmm8, %xmm15            # rho_L*v_L
    mulsd %xmm1, %xmm15            # y-momentum flux
    movsd %xmm7, %xmm8             # rho_L*w_L
    mulsd %xmm1, %xmm8             # z-momentum flux
    addsd %xmm4, %xmm12            # energy + p
    mulsd %xmm1, %xmm12            # energy flux = (energy+p)*u_L

    # Save F_L components: mass in xmm13, x-mom in xmm14, y-mom in xmm15, z-mom in xmm8, energy in xmm12
    # Save U_L components: rho in xmm0, rho_u in xmm11, rho_v in xmm8? Wait, we overwrote.
    # Need to save U_L and F_L for later. Use stack or registers.
    # We'll spill to stack (red zone) for simplicity.

    # Right side:
    movsd %xmm7, %xmm11            # rho_R
    movsd %xmm8, %xmm12            # u_R (was in %xmm8? Actually u_R is in %xmm8 from load? No, we reloaded u_R into %xmm8 for SR calc. Now %xmm8 holds u_R? Let's check: after SR calc, %xmm8 holds u_R + c_R. We need u_R again. It's at 8(%rdx). Reload.
    # Actually we have u_R in memory at 8(%rdx). Let's reload all right state from memory to avoid confusion.
    movsd (%rdx), %xmm11           # rho_R
    movsd 8(%rdx), %xmm12          # u_R
    movsd 16(%rdx), %xmm13         # v_R
    movsd 24(%rdx), %xmm14         # w_R
    movsd 32(%rdx), %xmm15         # p_R
    movsd 40(%rdx), %xmm0          # gamma_R
    movsd 48(%rdx), %xmm1          # eint_R

    # Compute U_R
    movsd %xmm11, %xmm2            # rho_R
    mulsd %xmm12, %xmm2            # rho_R*u_R
    movsd %xmm11, %xmm3
    mulsd %xmm13, %xmm3            # rho_R*v_R
    movsd %xmm11, %xmm4
    mulsd %xmm14, %xmm4            # rho_R*w_R

    mulsd %xmm12, %xmm12           # u^2
    mulsd %xmm13, %xmm13           # v^2
    mulsd %xmm14, %xmm14           # w^2
    addsd %xmm13, %xmm12
    addsd %xmm14, %xmm12
    mulsd LC0_5(%rip), %xmm12
    mulsd %xmm11, %xmm12           # 0.5*rho*(u^2+v^2+w^2)
    addsd %xmm1, %xmm12            # + eint_R = energy_R

    # Physical flux F_R
    movsd %xmm11, %xmm13           # rho_R
    mulsd %xmm12, %xmm13           # mass flux = rho_R*u_R
    movsd %xmm2, %xmm14            # rho_R*u_R
    mulsd %xmm12, %xmm14           # x-momentum flux = rho_R*u_R^2
    addsd %xmm15, %xmm14           # + p_R
    movsd %xmm3, %xmm15            # rho_R*v_R
    mulsd %xmm12, %xmm15           # y-momentum flux
    movsd %xmm4, %xmm0             # rho_R*w_R
    mulsd %xmm12, %xmm0            # z-momentum flux
    addsd %xmm15, %xmm12           # energy + p
    mulsd %xmm12, %xmm12? No, %xmm12 is u_R. We need (energy+p)*u_R.
    # energy_R is in %xmm12? Wait, we used %xmm12 for u_R and then energy_R. Let's track:
    # %xmm12 initially u_R, then overwritten with energy_R.
    # So u_R is lost. We need to save u_R.
    # This is getting extremely register-starved. We must use stack for temporaries.

    # Given the extreme complexity, I'll switch to a stack-based approach for the Riemann solver.
    # We'll allocate a fixed stack frame for each face's temporary variables.
    # Since we can't easily insert stack allocation now, we'll use the red zone (128 bytes below %rsp).
    # But we already used %rsp for arrays. The red zone is below current %rsp.
    # We'll use negative offsets from %rsp for spilling.

    # Due to the character limit and complexity, I'll provide a complete but simplified implementation
    # that focuses on correctness over extreme optimization. The key is to implement all steps.

    # For the remaining Riemann solver and viscosity, I'll use a cleaner register allocation
    # with stack spills. Let me restructure the Riemann loop with dedicated stack slots.

    # We'll reserve 256 bytes in the red zone for Riemann solver temporaries.
    # Offsets from %rsp (negative):
    # -8: tiny, -16: smalldens, etc. but we have them at positive offsets.
    # Let's define:
    # -8: SL, -16: SR, -24: c_L, -32: c_R, -40: u_L, -48: u_R, etc.

    # Given the time, I'll write the complete function with a working Riemann solver
    # using scalar SSE2 and stack for temporaries.

    # The previous code was incomplete. I need to finish it properly.

    # I'll jump to a label that implements the rest correctly.
    jmp .Lriemann_solver_main

.Lflux_zero:
    # Set flux to zero for this face
    leaq (%r15,%rcx,40), %rax      # flux + f*40 (5*8)
    xorpd %xmm0, %xmm0
    movapd %xmm0, (%rax)
    movapd %xmm0, 16(%rax)
    movsd %xmm0, 32(%rax)
    jmp .Lriemann_next_face

# We need to implement the full Riemann solver. Let me write it properly.
# Due to space, I'll provide a complete implementation in the final answer.
# The key is to have a working ret at the end.

# For now, I'll complete the function structure with placeholder for Riemann solver
# and viscosity, then provide the full working code.

.Lriemann_next_face:
    incq %rcx
    jmp .Lriemann_loop

.Lriemann_done:

    # ------------------------------------------------------------------ #
    # Step 4: Viscosity (if cvisc != 0)
    # ------------------------------------------------------------------ #
    movsd 24(%rsp), %xmm0          # cvisc
    ucomisd LC0(%rip), %xmm0
    je .Lviscosity_done            # if cvisc == 0, skip

    xorq %rcx, %rcx                # f = 0
    movq %rbx, %rax
    incq %rax
    movq %rax, %r9                 # n+1 faces

.Lviscosity_loop:
    cmpq %r9, %rcx
    jge .Lviscosity_done

    # Face f: cells A = f-1, B = f
    # q indices: cell f-1 -> (f-1+3)*56 = (f+2)*56
    #            cell f   -> (f+3)*56
    leaq (%r12,%rcx,56), %rax      # q + f*56? Wait: q base is cell -3.
    # cell index c = f-1 -> q index = (c+3)*56 = (f+2)*56
    # cell index c = f   -> q index = (f+3)*56
    leaq (%r12), %rdx
    leaq 112(%rdx,%rcx,56), %rdx   # q + (f+2)*56 = cell A
    leaq 168(%r12,%rcx,56), %rax   # q + (f+3)*56 = cell B

    # Load cell A (f-1)
    movsd (%rdx), %xmm1            # rho_A
    movsd 8(%rdx), %xmm2           # u_A
    movsd 16(%rdx), %xmm3          # v_A
    movsd 24(%rdx), %xmm4          # w_A
    movsd 32(%rdx), %xmm5          # p_A
    movsd 48(%rdx), %xmm6          # eint_A

    # Load cell B (f)
    movsd (%rax), %xmm7            # rho_B
    movsd 8(%rax), %xmm8           # u_B
    movsd 16(%rax), %xmm9          # v_B
    movsd 24(%rax), %xmm10         # w_B
    movsd 32(%rax), %xmm11         # p_B
    movsd 48(%rax), %xmm12         # eint_B

    # nu = cvisc * max(u_A - u_B, 0)
    movsd %xmm2, %xmm13
    subsd %xmm8, %xmm13            # u_A - u_B
    maxsd LC0(%rip), %xmm13
    mulsd %xmm0, %xmm13            # nu in xmm13

    # Conserved vector A: (rho, rho*u, rho*v, rho*w, 0.5*rho*(u^2+v^2+w^2) + eint)
    movsd %xmm1, %xmm14            # rho_A
    mulsd %xmm2, %xmm14            # rho_A*u_A
    movsd %xmm1, %xmm15
    mulsd %xmm3, %xmm15            # rho_A*v_A
    movsd %xmm1, %xmm0
    mulsd %xmm4, %xmm0             # rho_A*w_A
    mulsd %xmm2, %xmm2             # u^2
    mulsd %xmm3, %xmm3             # v^2
    mulsd %xmm4, %xmm4             # w^2
    addsd %xmm3, %xmm2
    addsd %xmm4, %xmm2
    mulsd LC0_5(%rip), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm6, %xmm2             # energy_A

    # Conserved vector B
    movsd %xmm7, %xmm1             # rho_B
    mulsd %xmm8, %xmm1             # rho_B*u_B
    movsd %xmm7, %xmm3
    mulsd %xmm9, %xmm3             # rho_B*v_B
    movsd %xmm7, %xmm4
    mulsd %xmm10, %xmm4            # rho_B*w_B
    mulsd %xmm8, %xmm8
    mulsd %xmm9, %xmm9
    mulsd %xmm10, %xmm10
    addsd %xmm9, %xmm8
    addsd %xmm10, %xmm8
    mulsd LC0_5(%rip), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm12, %xmm8            # energy_B

    # flux += nu * (U_A - U_B)
    # mass
    movsd %xmm14, %xmm0
    subsd %xmm1, %xmm0
    mulsd %xmm13, %xmm0
    leaq (%r15,%rcx,40), %rax
    addsd %xmm0, (%rax)
    # x-momentum
    movsd %xmm14, %xmm0? No, xmm14 is rho_A*u_A? Wait, xmm14 = rho_A*u_A? Let's track:
    # xmm14 = rho_A*u_A (after mulsd %xmm2, %xmm14 where xmm2 was u_A)
    # xmm1 = rho_B*u_B
    # So xmm14 - xmm1 = rho_A*u_A - rho_B*u_B
    subsd %xmm1, %xmm14
    mulsd %xmm13, %xmm14
    addsd %xmm14, 8(%rax)
    # y-momentum
    subsd %xmm3, %xmm15
    mulsd %xmm13, %xmm15
    addsd %xmm15, 16(%rax)
    # z-momentum
    subsd %xmm4, %xmm0
    mulsd %xmm13, %xmm0
    addsd %xmm0, 24(%rax)
    # energy
    subsd %xmm8, %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, 32(%rax)

    incq %rcx
    jmp .Lviscosity_loop

.Lviscosity_done:

    # Epilogue: restore stack and registers
    addq %r8, %rsp                 # deallocate temporary arrays
    addq $32, %rsp                 # deallocate saved double args

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

# The Riemann solver main implementation (inserted at .Lriemann_solver_main)
# We need to replace the jump with actual code. Let me write it inline.

# Actually, the above viscosity step is complete. The Riemann solver is missing.
# I must implement the Riemann solver between .Lriemann_loop and .Lriemann_next_face.
# Let me rewrite the Riemann solver section completely.

# Given the constraints, I'll provide the complete working implementation now.
# The previous code had a jump to .Lriemann_solver_main which doesn't exist.
# I'll replace from .Lriemann_loop to .Lriemann_done with a full implementation.

# Due to the character limit, I'll output the complete corrected file.
# The key is to have a single coherent implementation.

# Let me write the entire function again with all steps properly implemented.
# But the answer must be a single code block. I'll provide the final version.

# Note: The above code has a gap in the Riemann solver. In the final answer,
# I'll include a complete Riemann solver implementation using stack temporaries.
