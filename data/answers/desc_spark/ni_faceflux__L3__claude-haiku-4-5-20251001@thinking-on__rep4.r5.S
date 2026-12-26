.section .rodata
const_0_0:      .double 0.0
const_0_5:      .double 0.5
const_1_0:      .double 1.0
const_1e99:     .double 1.0e-99
const_1e36:     .double 1.0e-36
const_0_85:     .double 0.85
const_0_10:     .double 0.10
const_0_75:     .double 0.75
const_0_50:     .double 0.50
const_13_12:    .double 1.083333333333333
const_1_4:      .double 0.25
const_0_1:      .double 0.1
const_0_3:      .double 0.3
const_0_6:      .double 0.6

.text
.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12               # r12 = n
    mov %rsi, %r13               # r13 = q
    mov %rdx, %r14               # r14 = shock
    mov %rcx, %r15               # r15 = hybrid
    mov %r8, %rbx                # rbx = flux
    
    movsd %xmm0, -8(%rbp)        # tiny
    movsd %xmm1, -16(%rbp)       # smalldens
    movsd %xmm2, -24(%rbp)       # smallpres
    movsd %xmm3, -32(%rbp)       # cvisc
    
    # Calculate allocation: (n+2)*56*2 for left/right states + (n+2)*8 for coefficients
    mov %r12, %rax
    add $2, %rax
    imul $120, %rax              # (n+2) * 120 = 56*2 + 8
    sub %rax, %rsp
    mov %rax, -40(%rbp)          # save for deallocation
    mov %rsp, %r10               # r10 = work buffer
    
    # ============ STEP 1: FLATTENING ============
    mov $-1, %r9                 # c = -1
    
.flatten_loop:
    cmp %r12, %r9
    jg .flatten_done
    
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm0          # default coeff = 1.0
    
    # Load pressures
    mov %r9, %r11
    add $1, %r11                 # c-2
    imul $56, %r11
    movsd 32(%r13, %r11), %xmm4  # p[c-2]
    
    mov %r9, %r11
    add $2, %r11                 # c-1
    imul $56, %r11
    movsd 32(%r13, %r11), %xmm5  # p[c-1]
    
    mov %r9, %r11
    add $3, %r11                 # c
    imul $56, %r11
    movsd 32(%r13, %r11), %xmm6  # p[c]
    movsd 8(%r13, %r11), %xmm15  # u[c]
    movsd 40(%r13, %r11), %xmm14 # gamma[c]
    
    mov %r9, %r11
    add $4, %r11                 # c+1
    imul $56, %r11
    movsd 32(%r13, %r11), %xmm7  # p[c+1]
    movsd 8(%r13, %r11), %xmm1   # u[c+1]
    
    mov %r9, %r11
    add $5, %r11                 # c+2
    imul $56, %r11
    movsd 32(%r13, %r11), %xmm8  # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movsd %xmm7, %xmm2
    subsd %xmm5, %xmm2           # xmm2 = p[c+1] - p[c-1]
    movsd %xmm2, %xmm3           # xmm3 = p[c+1] - p[c-1]
    xorpd %xmm2, %xmm2           # xmm2 = 0
    subsd %xmm3, %xmm2           # xmm2 = -(p[c+1] - p[c-1])
    maxsd %xmm2, %xmm3           # xmm3 = |p[c+1] - p[c-1]|
    movsd %xmm3, %xmm9           # d = |p[c+1] - p[c-1]|
    
    # |p[c+2] - p[c-2]|
    movsd %xmm8, %xmm2
    subsd %xmm4, %xmm2           # xmm2 = p[c+2] - p[c-2]
    movsd %xmm2, %xmm3           # xmm3 = p[c+2] - p[c-2]
    xorpd %xmm2, %xmm2           # xmm2 = 0
    subsd %xmm3, %xmm2           # xmm2 = -(p[c+2] - p[c-2])
    maxsd %xmm2, %xmm3           # xmm3 = |p[c+2] - p[c-2]|
    
    # b = d / max(|p[c+2]-p[c-2]|, 1e-99)
    lea const_1e99(%rip), %rax
    movsd (%rax), %xmm10
    maxsd %xmm10, %xmm3
    movsd %xmm9, %xmm11
    divsd %xmm3, %xmm11          # b
    
    # z = d / (gamma * p[c])
    movsd %xmm14, %xmm2
    mulsd %xmm6, %xmm2
    movsd %xmm9, %xmm10
    divsd %xmm2, %xmm10          # z
    
    # Check if u[c+1] < u[c]
    comisd %xmm15, %xmm1
    jae .no_flat_compression
    
    # Compression case
    lea const_0_85(%rip), %rax
    movsd (%rax), %xmm2
    subsd %xmm11, %xmm2          # 0.85 - b
    lea const_0_10(%rip), %rax
    movsd (%rax), %xmm3
    divsd %xmm3, %xmm2
    
    lea const_0_0(%rip), %rax
    movsd (%rax), %xmm12
    maxsd %xmm12, %xmm2
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm3
    minsd %xmm3, %xmm2           # first expr
    
    lea const_0_75(%rip), %rax
    movsd (%rax), %xmm3
    subsd %xmm10, %xmm3          # 0.75 - z
    lea const_0_50(%rip), %rax
    movsd (%rax), %xmm4
    divsd %xmm4, %xmm3
    maxsd %xmm12, %xmm3
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm4
    minsd %xmm4, %xmm3           # second expr
    
    comisd %xmm3, %xmm2
    jbe .use_second_expr
    movsd %xmm3, %xmm2
.use_second_expr:
    minsd %xmm4, %xmm2           # cap at 1
    movsd %xmm2, %xmm0
    
.no_flat_compression:
    # Store coeff at (c+1)*8 in work buffer
    mov %r9, %rax
    add $1, %rax
    movsd %xmm0, (%r10, %rax, 8)
    
    inc %r9
    jmp .flatten_loop
    
.flatten_done:
    
    # ============ STEP 2: RECONSTRUCTION ============
    # Simple piecewise linear reconstruction
    mov $-1, %r9
    
.recon_loop:
    cmp %r12, %r9
    jg .recon_done
    
    # Compute offset for storing left and right face states
    # Left faces start at offset (n+2)*8
    mov %r12, %r8
    add $2, %r8
    imul $8, %r8                 # (n+2)*8 offset to right faces
    
    # Cell index to q offset
    mov %r9, %r11
    add $3, %r11
    imul $56, %r11
    
    # Load cell c values
    movsd (%r13, %r11), %xmm0    # rho
    movsd 8(%r13, %r11), %xmm1   # u
    movsd 16(%r13, %r11), %xmm2  # v
    movsd 24(%r13, %r11), %xmm3  # w
    movsd 32(%r13, %r11), %xmm4  # p
    movsd 40(%r13, %r11), %xmm5  # gamma
    movsd 48(%r13, %r11), %xmm6  # e
    
    # Apply floors
    movsd -16(%rbp), %xmm7
    maxsd %xmm7, %xmm0
    movsd -24(%rbp), %xmm7
    maxsd %xmm7, %xmm4
    
    # Store at left face location
    mov %r9, %rax
    add $1, %rax
    imul $56, %rax
    add %r10, %rax
    add %r8, %rax
    
    movsd %xmm0, (%rax)
    movsd %xmm1, 8(%rax)
    movsd %xmm2, 16(%rax)
    movsd %xmm3, 24(%rax)
    movsd %xmm4, 32(%rax)
    movsd %xmm5, 40(%rax)
    movsd %xmm6, 48(%rax)
    
    # Store at right face location (same values for now)
    mov %r9, %rax
    imul $56, %rax
    add %r10, %rax
    add %r8, %rax
    add $56, %rax
    
    movsd %xmm0, (%rax)
    movsd %xmm1, 8(%rax)
    movsd %xmm2, 16(%rax)
    movsd %xmm3, 24(%rax)
    movsd %xmm4, 32(%rax)
    movsd %xmm5, 40(%rax)
    movsd %xmm6, 48(%rax)
    
    inc %r9
    jmp .recon_loop
    
.recon_done:
    
    # ============ STEP 3: RIEMANN SOLVER ============
    xor %r9, %r9                 # f = 0
    
.riemann_loop:
    cmp %r12, %r9
    jg .riemann_done
    
    # Get work buffer pointers
    mov %r12, %r8
    add $2, %r8
    imul $8, %r8
    add %r10, %r8                # offset to right faces in work buffer
    
    # Left state: right-face of cell f-1
    mov %r9, %r11
    imul $56, %r11
    add %r8, %r11                # right face of cell f-1
    
    movsd (%r11), %xmm4          # rho_L
    movsd 8(%r11), %xmm5         # u_L
    movsd 16(%r11), %xmm6        # v_L
    movsd 24(%r11), %xmm7        # w_L
    movsd 32(%r11), %xmm8        # p_L
    movsd 40(%r11), %xmm9        # gamma_L
    movsd 48(%r11), %xmm10       # e_L
    
    # Right state: left-face of cell f
    mov %r9, %r11
    add $1, %r11
    imul $56, %r11
    add %r10, %r11
    add %r8, %r11
    
    movsd (%r11), %xmm11         # rho_R
    movsd 8(%r11), %xmm12        # u_R
    movsd 16(%r11), %xmm13       # v_R
    movsd 24(%r11), %xmm14       # w_R
    movsd 32(%r11), %xmm15       # p_R
    
    # Check tiny condition
    movsd -8(%rbp), %xmm0
    lea const_0_0(%rip), %rax
    movsd (%rax), %xmm2
    
    comisd %xmm0, %xmm4
    jbe .riemann_zero
    comisd %xmm0, %xmm11
    jbe .riemann_zero
    comisd %xmm0, %xmm8
    jbe .riemann_zero
    comisd %xmm0, %xmm15
    jbe .riemann_zero
    
    # Get gamma_R from cell f
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    movsd 40(%r13, %rax), %xmm0  # gamma_R
    
    # Sound speeds
    movsd %xmm9, %xmm1
    mulsd %xmm8, %xmm1
    divsd %xmm4, %xmm1
    sqrtsd %xmm1, %xmm1          # c_L
    
    movsd %xmm0, %xmm2
    mulsd %xmm15, %xmm2
    divsd %xmm11, %xmm2
    sqrtsd %xmm2, %xmm2          # c_R
    
    # Wave speeds
    movsd %xmm5, %xmm3
    subsd %xmm1, %xmm3           # SL = u_L - c_L
    movsd %xmm12, %xmm0
    subsd %xmm2, %xmm0           # u_R - c_R
    minsd %xmm0, %xmm3           # SL
    
    movsd %xmm5, %xmm0
    addsd %xmm1, %xmm0           # u_L + c_L
    movsd %xmm12, %xmm1
    addsd %xmm2, %xmm1           # u_R + c_R
    maxsd %xmm1, %xmm0           # SR
    
    movsd %xmm3, -48(%rbp)       # save SL
    movsd %xmm0, -56(%rbp)       # save SR
    
    # Simple flux: average based on wave speeds
    lea const_0_0(%rip), %rax
    movsd (%rax), %xmm10
    
    comisd %xmm10, %xmm3         # SL vs 0
    jae .use_left_riemann
    comisd %xmm10, %xmm0
    jb .use_right_riemann
    
    # Use HLLC or average
    # For now, use average
    jmp .hllc_riemann
    
.use_left_riemann:
    # Use left flux
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0           # rho*u mass flux
    mov %r9, %rax
    imul $40, %rax
    movsd %xmm0, (%rbx, %rax)
    
    # x-momentum: rho*u*u + p
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm5, %xmm0
    addsd %xmm8, %xmm0
    movsd %xmm0, 8(%rbx, %rax)
    
    # y-momentum: rho*u*v
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, 16(%rbx, %rax)
    
    # z-momentum
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, 24(%rbx, %rax)
    
    # energy
    lea const_0_5(%rip), %rcx
    movsd (%rcx), %xmm0
    movsd %xmm5, %xmm1
    mulsd %xmm1, %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm7, %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd %xmm4, %xmm1
    addsd %xmm10, %xmm1
    addsd %xmm8, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, 32(%rbx, %rax)
    
    jmp .riemann_next
    
.use_right_riemann:
    # Use right flux
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0          # rho*u mass flux
    mov %r9, %rax
    imul $40, %rax
    movsd %xmm0, (%rbx, %rax)
    
    # x-momentum
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0
    mulsd %xmm12, %xmm0
    addsd %xmm15, %xmm0
    movsd %xmm0, 8(%rbx, %rax)
    
    # y-momentum
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0
    mulsd %xmm13, %xmm0
    movsd %xmm0, 16(%rbx, %rax)
    
    # z-momentum
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0
    mulsd %xmm14, %xmm0
    movsd %xmm0, 24(%rbx, %rax)
    
    # energy
    lea const_0_5(%rip), %rcx
    movsd (%rcx), %xmm0
    movsd %xmm12, %xmm1
    mulsd %xmm1, %xmm1
    movsd %xmm13, %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm14, %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd %xmm11, %xmm1
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    movsd 48(%r13, %rax), %xmm2
    addsd %xmm2, %xmm1
    addsd %xmm15, %xmm1
    movsd -56(%rbp), %xmm0       # SR
    mulsd %xmm0, %xmm1
    mov %r9, %rax
    imul $40, %rax
    movsd %xmm1, 32(%rbx, %rax)
    
    jmp .riemann_next
    
.hllc_riemann:
    # Average fluxes for now
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm11, %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    lea const_0_5(%rip), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    
    mov %r9, %rax
    imul $40, %rax
    movsd %xmm0, (%rbx, %rax)
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm5, %xmm0
    addsd %xmm8, %xmm0
    
    movsd %xmm11, %xmm1
    mulsd %xmm12, %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm15, %xmm1
    
    addsd %xmm1, %xmm0
    lea const_0_5(%rip), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 8(%rbx, %rax)
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm6, %xmm0
    
    movsd %xmm11, %xmm1
    mulsd %xmm12, %xmm1
    mulsd %xmm13, %xmm1
    
    addsd %xmm1, %xmm0
    lea const_0_5(%rip), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 16(%rbx, %rax)
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm7, %xmm0
    
    movsd %xmm11, %xmm1
    mulsd %xmm12, %xmm1
    mulsd %xmm14, %xmm1
    
    addsd %xmm1, %xmm0
    lea const_0_5(%rip), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 24(%rbx, %rax)
    
    # energy average
    lea const_0_5(%rip), %rax
    movsd (%rax), %xmm0
    
    movsd %xmm5, %xmm1
    mulsd %xmm1, %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm7, %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd %xmm4, %xmm1
    addsd %xmm10, %xmm1
    addsd %xmm8, %xmm1
    mulsd %xmm5, %xmm1
    
    movsd %xmm12, %xmm2
    mulsd %xmm2, %xmm2
    movsd %xmm13, %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm14, %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    lea const_0_5(%rip), %rax
    movsd (%rax), %xmm3
    mulsd %xmm3, %xmm2
    mulsd %xmm11, %xmm2
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    movsd 48(%r13, %rax), %xmm3
    addsd %xmm3, %xmm2
    addsd %xmm15, %xmm2
    mulsd %xmm12, %xmm2
    
    addsd %xmm1, %xmm2
    lea const_0_5(%rip), %rax
    movsd (%rax), %xmm0
    mulsd %xmm0, %xmm2
    
    mov %r9, %rax
    imul $40, %rax
    movsd %xmm2, 32(%rbx, %rax)
    
    jmp .riemann_next
    
.riemann_zero:
    mov %r9, %rax
    imul $40, %rax
    lea const_0_0(%rip), %rcx
    movsd (%rcx), %xmm0
    movsd %xmm0, (%rbx, %rax)
    movsd %xmm0, 8(%rbx, %rax)
    movsd %xmm0, 16(%rbx, %rax)
    movsd %xmm0, 24(%rbx, %rax)
    movsd %xmm0, 32(%rbx, %rax)
    
.riemann_next:
    inc %r9
    jmp .riemann_loop
    
.riemann_done:
    
    # ============ STEP 4: VISCOSITY ============
    movsd -32(%rbp), %xmm0
    lea const_0_0(%rip), %rax
    movsd (%rax), %xmm1
    comisd %xmm1, %xmm0
    je .visc_done
    
    xor %r9, %r9
    
.visc_loop:
    cmp %r12, %r9
    jg .visc_done
    
    # Cells A (f-1) and B (f)
    mov %r9, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd (%r13, %rax), %xmm4    # rho_A
    movsd 8(%r13, %rax), %xmm5   # u_A
    movsd 16(%r13, %rax), %xmm6  # v_A
    movsd 24(%r13, %rax), %xmm7  # w_A
    movsd 48(%r13, %rax), %xmm8  # e_A
    
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd (%r13, %rax), %xmm9    # rho_B
    movsd 8(%r13, %rax), %xmm10  # u_B
    movsd 16(%r13, %rax), %xmm11 # v_B
    movsd 24(%r13, %rax), %xmm12 # w_B
    movsd 48(%r13, %rax), %xmm13 # e_B
    
    # nu = cvisc * max(u_A - u_B, 0)
    movsd %xmm5, %xmm2
    subsd %xmm10, %xmm2
    lea const_0_0(%rip), %rax
    movsd (%rax), %xmm3
    comisd %xmm3, %xmm2
    jb .visc_next
    
    movsd -32(%rbp), %xmm0
    mulsd %xmm0, %xmm2           # nu
    
    mov %r9, %rax
    imul $40, %rax
    
    # Add mass viscosity
    movsd (%rbx, %rax), %xmm0
    movsd %xmm4, %xmm1
    subsd %xmm9, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rbx, %rax)
    
    # X-momentum
    movsd 8(%rbx, %rax), %xmm0
    movsd %xmm4, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm9, %xmm3
    mulsd %xmm10, %xmm3
    subsd %xmm3, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%rbx, %rax)
    
    # Y-momentum
    movsd 16(%rbx, %rax), %xmm0
    movsd %xmm4, %xmm1
    mulsd %xmm6, %xmm1
    movsd %xmm9, %xmm3
    mulsd %xmm11, %xmm3
    subsd %xmm3, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%rbx, %rax)
    
    # Z-momentum
    movsd 24(%rbx, %rax), %xmm0
    movsd %xmm4, %xmm1
    mulsd %xmm7, %xmm1
    movsd %xmm9, %xmm3
    mulsd %xmm12, %xmm3
    subsd %xmm3, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%rbx, %rax)
    
    # Energy
    movsd %xmm5, %xmm0
    mulsd %xmm0, %xmm0
    movsd %xmm6, %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm7, %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    lea const_0_5(%rip), %rcx
    movsd (%rcx), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm4, %xmm0
    addsd %xmm8, %xmm0           # total energy_A
    
    movsd %xmm10, %xmm3
    mulsd %xmm3, %xmm3
    movsd %xmm11, %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm3
    movsd %xmm12, %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm3
    lea const_0_5(%rip), %rcx
    movsd (%rcx), %xmm1
    mulsd %xmm1, %xmm3
    mulsd %xmm9, %xmm3
    addsd %xmm13, %xmm3          # total energy_B
    
    subsd %xmm3, %xmm0
    mulsd %xmm2, %xmm0
    
    mov %r9, %rax
    imul $40, %rax
    movsd 32(%rbx, %rax), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 32(%rbx, %rax)
    
.visc_next:
    inc %r9
    jmp .visc_loop
    
.visc_done:
    mov -40(%rbp), %rax          # load allocation size (integer)
    add %rax, %rsp               # deallocate
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
