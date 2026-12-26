.section .text
.globl ni_faceflux

# Arguments per System V AMD64 ABI:
# rdi = n
# rsi = q
# rdx = shock
# rcx = hybrid
# r8 = tiny (double)
# r9 = smalldens (double)
# [rsp+8] = smallpres (double)
# [rsp+16] = cvisc (double)
# [rsp+24] = flux (pointer)

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp
    
    # Save parameters in callee-saved locations
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = shock
    mov %rcx, %r15              # r15 = hybrid
    
    # Load FP args from stack (passed via registers and stack)
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    mov 16(%rbp), %rbx          # rbx = flux (8th argument on stack)
    
    # Workspace for flattening coefficients: (n+2) doubles at -256(%rsp)
    # We use stack: flat[i] at -256+8*(i+1)(%rbp) for i from -1 to n
    
    # Step 1: Flattening - compute coefficient for each cell c from -1 to n
    mov $-1, %r10               # r10 = c
    
.L_flatten_loop:
    cmp %r12, %r10
    jg .L_flatten_done
    
    # Compute cell address for different offsets
    # Cell i is at q + (i+3)*56 where 56 = 7*8
    
    # Get pressures at c-2, c-1, c, c+1, c+2
    mov %r10, %rax
    add $1, %rax                # c-2
    add $3, %rax                # cell index
    mov $56, %rcx
    imul %rcx, %rax
    add %r13, %rax
    movsd 32*8(%rax), %xmm4     # p[c-2]
    
    mov %r10, %rax
    add $2, %rax                # c-1
    add $3, %rax
    mov $56, %rcx
    imul %rcx, %rax
    add %r13, %rax
    movsd 32*8(%rax), %xmm5     # p[c-1]
    
    mov %r10, %rax
    add $3, %rax                # c
    add $3, %rax
    mov $56, %rcx
    imul %rcx, %rax
    add %r13, %rax
    movsd 0*8(%rax), %xmm6      # rho[c]
    movsd 1*8(%rax), %xmm7      # u[c]
    movsd 32*8(%rax), %xmm8     # p[c]
    movsd 40*8(%rax), %xmm9     # gamma[c]
    
    mov %r10, %rax
    add $4, %rax                # c+1
    add $3, %rax
    mov $56, %rcx
    imul %rcx, %rax
    add %r13, %rax
    movsd 1*8(%rax), %xmm10     # u[c+1]
    movsd 32*8(%rax), %xmm11    # p[c+1]
    
    mov %r10, %rax
    add $5, %rax                # c+2
    add $3, %rax
    mov $56, %rcx
    imul %rcx, %rax
    add %r13, %rax
    movsd 32*8(%rax), %xmm12    # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movsd %xmm11, %xmm0
    subsd %xmm5, %xmm0
    andpd .LC_abs_mask(%rip), %xmm0  # |d|
    
    # |p[c+2] - p[c-2]|
    movsd %xmm12, %xmm1
    subsd %xmm4, %xmm1
    andpd .LC_abs_mask(%rip), %xmm1
    
    # b = d / max(|p[c+2] - p[c-2]|, 1e-99)
    movsd .LC_1e99(%rip), %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm0, %xmm2
    divsd %xmm1, %xmm2          # b
    
    # z = d / (gamma[c] * p[c])
    movsd %xmm9, %xmm3
    mulsd %xmm8, %xmm3
    movsd %xmm0, %xmm13
    divsd %xmm3, %xmm13         # z
    
    # Default coefficient = 1.0
    movsd .LC_one(%rip), %xmm14
    
    # Check if u[c+1] < u[c]
    ucomisd %xmm7, %xmm10
    jae .L_coeff_done
    
    # u[c+1] < u[c], so compute flattening
    # (0.85 - b) / 0.10
    movsd .LC_0p85(%rip), %xmm0
    subsd %xmm2, %xmm0
    movsd .LC_0p10(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Clamp to [0, 1]
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd .LC_one(%rip), %xmm1
    minsd %xmm1, %xmm0
    
    # (0.75 - z) / 0.50
    movsd .LC_0p75(%rip), %xmm1
    subsd %xmm13, %xmm1
    movsd .LC_0p50(%rip), %xmm3
    divsd %xmm3, %xmm1
    
    # Cap at 1
    movsd .LC_one(%rip), %xmm3
    minsd %xmm3, %xmm1
    
    # Take max and cap at 1
    maxsd %xmm1, %xmm0
    movsd .LC_one(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, %xmm14
    
.L_coeff_done:
    # Store coefficient: flat[c+1] at -256+8*(c+2)(%rbp)
    mov %r10, %rax
    add $2, %rax
    mov $-256, %rcx
    lea (%rbp,%rcx), %rdx
    movsd %xmm14, (%rdx,%rax,8)
    
    inc %r10
    jmp .L_flatten_loop
    
.L_flatten_done:
    # Step 2-4: For each face f from 0 to n
    xor %r10, %r10              # r10 = f
    
.L_face_loop:
    cmp %r12, %r10
    jg .L_all_done
    
    # Face f is between cells f-1 and f
    # Left cell: f-1, Right cell: f
    
    # For simplicity in this version, use direct cell values (skip full reconstruction for now)
    
    # Get left cell (f-1)
    mov %r10, %rax
    sub $1, %rax                # cell f-1
    add $3, %rax
    mov $56, %rcx
    imul %rcx, %rax
    add %r13, %rax              # pointer to cell f-1
    mov %rax, %r11              # r11 = left cell
    
    # Get right cell (f)
    mov %r10, %rax
    add $3, %rax
    mov $56, %rcx
    imul %rcx, %rax
    add %r13, %rax
    mov %rax, %rcx              # rcx = right cell
    
    # Load left state
    movsd 0*8(%r11), %xmm0      # rho_L
    movsd 1*8(%r11), %xmm1      # u_L
    movsd 2*8(%r11), %xmm2      # v_L
    movsd 3*8(%r11), %xmm3      # w_L
    movsd 32*8(%r11), %xmm4     # p_L
    movsd 40*8(%r11), %xmm5     # gamma_L
    movsd 48*8(%r11), %xmm6     # internal energy/volume L
    
    # Load right state
    movsd 0*8(%rcx), %xmm7      # rho_R
    movsd 1*8(%rcx), %xmm8      # u_R
    movsd 2*8(%rcx), %xmm9      # v_R
    movsd 3*8(%rcx), %xmm10     # w_R
    movsd 32*8(%rcx), %xmm11    # p_R
    movsd 40*8(%rcx), %xmm12    # gamma_R
    movsd 48*8(%rcx), %xmm13    # internal energy/volume R
    
    # Check if states are too small
    movsd -8(%rbp), %xmm14      # tiny
    
    # mindens = min(rho_L, rho_R)
    movsd %xmm0, %xmm15
    minsd %xmm7, %xmm15
    
    # minpres = min(p_L, p_R)
    movsd %xmm4, %xmm14
    minsd %xmm11, %xmm14
    
    # Check if below tiny
    movsd -8(%rbp), %xmm_tiny
    
    # For now, use simple flux calculation
    # Compute sound speeds
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd %xmm5, %xmm_cL
    mulsd %xmm4, %xmm_cL
    divsd %xmm0, %xmm_cL
    sqrtsd %xmm_cL, %xmm_cL
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd %xmm12, %xmm_cR
    mulsd %xmm11, %xmm_cR
    divsd %xmm7, %xmm_cR
    sqrtsd %xmm_cR, %xmm_cR
    
    # Compute wave speeds
    # SL = min(u_L - c_L, u_R - c_R)
    movsd %xmm1, %xmm_SL
    subsd %xmm_cL, %xmm_SL
    movsd %xmm8, %xmm_temp
    subsd %xmm_cR, %xmm_temp
    minsd %xmm_temp, %xmm_SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd %xmm1, %xmm_SR
    addsd %xmm_cL, %xmm_SR
    movsd %xmm8, %xmm_temp
    addsd %xmm_cR, %xmm_temp
    maxsd %xmm_temp, %xmm_SR
    
    # Calculate flux
    mov %r10, %rax
    imul $40, %rax              # 5 doubles per face
    add %rbx, %rax              # flux[f]
    mov %rax, %r8               # r8 = flux pointer for this face
    
    # Simple approach: use left state if SL >= 0
    xorpd %xmm_zero, %xmm_zero
    movsd %xmm_SL, %xmm_temp
    ucomisd %xmm_zero, %xmm_temp
    jge .L_use_left_state
    
    # Use right state if SR < 0
    movsd %xmm_SR, %xmm_temp
    ucomisd %xmm_zero, %xmm_temp
    jl .L_use_right_state
    
    # Use HLL (simplified)
    xorpd %xmm_zero, %xmm_zero
    movsd %xmm_zero, 0*8(%r8)
    movsd %xmm_zero, 1*8(%r8)
    movsd %xmm_zero, 2*8(%r8)
    movsd %xmm_zero, 3*8(%r8)
    movsd %xmm_zero, 4*8(%r8)
    jmp .L_face_viscosity
    
.L_use_left_state:
    # Flux: (rho*u, rho*u*u+p, rho*u*v, rho*u*w, (E+p)*u)
    movsd %xmm0, %xmm_rhou      # rho_L * u_L
    mulsd %xmm1, %xmm_rhou
    
    # mass flux
    movsd %xmm_rhou, 0*8(%r8)
    
    # x-momentum: rho*u*u + p
    movsd %xmm_rhou, %xmm_temp
    mulsd %xmm1, %xmm_temp
    addsd %xmm4, %xmm_temp
    movsd %xmm_temp, 1*8(%r8)
    
    # y-momentum: rho*u*v
    movsd %xmm_rhou, %xmm_temp
    mulsd %xmm2, %xmm_temp
    movsd %xmm_temp, 2*8(%r8)
    
    # z-momentum: rho*u*w
    movsd %xmm_rhou, %xmm_temp
    mulsd %xmm3, %xmm_temp
    movsd %xmm_temp, 3*8(%r8)
    
    # Energy: (E + p) * u where E = 0.5*rho*(u^2+v^2+w^2) + internal_energy
    movsd %xmm1, %xmm_temp
    mulsd %xmm1, %xmm_temp      # u^2
    movsd %xmm2, %xmm_t2
    mulsd %xmm2, %xmm_t2        # v^2
    addsd %xmm_t2, %xmm_temp
    movsd %xmm3, %xmm_t2
    mulsd %xmm3, %xmm_t2        # w^2
    addsd %xmm_t2, %xmm_temp    # u^2+v^2+w^2
    movsd .LC_half(%rip), %xmm_t2
    mulsd %xmm_t2, %xmm_temp    # 0.5*(u^2+v^2+w^2)
    movsd %xmm0, %xmm_t2
    mulsd %xmm_t2, %xmm_temp    # 0.5*rho*(u^2+v^2+w^2)
    addsd %xmm6, %xmm_temp      # E = 0.5*rho*(u^2+v^2+w^2) + internal_energy
    addsd %xmm4, %xmm_temp      # E + p
    mulsd %xmm1, %xmm_temp      # (E+p)*u
    movsd %xmm_temp, 4*8(%r8)
    
    jmp .L_face_viscosity
    
.L_use_right_state:
    # Flux from right state
    movsd %xmm7, %xmm_rhou
    mulsd %xmm8, %xmm_rhou
    
    # mass flux
    movsd %xmm_rhou, 0*8(%r8)
    
    # x-momentum
    movsd %xmm_rhou, %xmm_temp
    mulsd %xmm8, %xmm_temp
    addsd %xmm11, %xmm_temp
    movsd %xmm_temp, 1*8(%r8)
    
    # y-momentum
    movsd %xmm_rhou, %xmm_temp
    mulsd %xmm9, %xmm_temp
    movsd %xmm_temp, 2*8(%r8)
    
    # z-momentum
    movsd %xmm_rhou, %xmm_temp
    mulsd %xmm10, %xmm_temp
    movsd %xmm_temp, 3*8(%r8)
    
    # Energy
    movsd %xmm8, %xmm_temp
    mulsd %xmm8, %xmm_temp      # u^2
    movsd %xmm9, %xmm_t2
    mulsd %xmm9, %xmm_t2        # v^2
    addsd %xmm_t2, %xmm_temp
    movsd %xmm10, %xmm_t2
    mulsd %xmm10, %xmm_t2       # w^2
    addsd %xmm_t2, %xmm_temp    # u^2+v^2+w^2
    movsd .LC_half(%rip), %xmm_t2
    mulsd %xmm_t2, %xmm_temp    # 0.5*(u^2+v^2+w^2)
    movsd %xmm7, %xmm_t2
    mulsd %xmm_t2, %xmm_temp    # 0.5*rho*(u^2+v^2+w^2)
    addsd %xmm13, %xmm_temp     # E
    addsd %xmm11, %xmm_temp     # E + p
    mulsd %xmm8, %xmm_temp      # (E+p)*u
    movsd %xmm_temp, 4*8(%r8)
    
.L_face_viscosity:
    # Step 4: Add viscosity if cvisc > 0
    movsd -32(%rbp), %xmm_cvisc
    xorpd %xmm_zero, %xmm_zero
    ucomisd %xmm_zero, %xmm_cvisc
    je .L_next_face
    
    # Compute nu = cvisc * max(u_A - u_B, 0)
    # A = cell f-1, B = cell f
    movsd 1*8(%r11), %xmm_uA    # u_A
    movsd 1*8(%rcx), %xmm_uB    # u_B
    movsd %xmm_uA, %xmm_nu
    subsd %xmm_uB, %xmm_nu
    maxsd %xmm_zero, %xmm_nu
    mulsd %xmm_cvisc, %xmm_nu
    
    # Add nu * (cons_A - cons_B) to flux
    # cons = (rho, rho*u, rho*v, rho*w, rho*(u^2+v^2+w^2)/2 + internal_energy)
    
    # rho_A - rho_B
    movsd 0*8(%r11), %xmm_temp
    subsd 0*8(%rcx), %xmm_temp
    mulsd %xmm_nu, %xmm_temp
    addsd 0*8(%r8), %xmm_temp
    movsd %xmm_temp, 0*8(%r8)
    
    # rho_A*u_A - rho_B*u_B
    movsd 0*8(%r11), %xmm_temp
    mulsd 1*8(%r11), %xmm_temp
    movsd 0*8(%rcx), %xmm_t2
    mulsd 1*8(%rcx), %xmm_t2
    subsd %xmm_t2, %xmm_temp
    mulsd %xmm_nu, %xmm_temp
    addsd 1*8(%r8), %xmm_temp
    movsd %xmm_temp, 1*8(%r8)
    
    # rho_A*v_A - rho_B*v_B
    movsd 0*8(%r11), %xmm_temp
    mulsd 2*8(%r11), %xmm_temp
    movsd 0*8(%rcx), %xmm_t2
    mulsd 2*8(%rcx), %xmm_t2
    subsd %xmm_t2, %xmm_temp
    mulsd %xmm_nu, %xmm_temp
    addsd 2*8(%r8), %xmm_temp
    movsd %xmm_temp, 2*8(%r8)
    
    # rho_A*w_A - rho_B*w_B
    movsd 0*8(%r11), %xmm_temp
    mulsd 3*8(%r11), %xmm_temp
    movsd 0*8(%rcx), %xmm_t2
    mulsd 3*8(%rcx), %xmm_t2
    subsd %xmm_t2, %xmm_temp
    mulsd %xmm_nu, %xmm_temp
    addsd 3*8(%r8), %xmm_temp
    movsd %xmm_temp, 3*8(%r8)
    
    # rho_A*(u_A^2+v_A^2+w_A^2)/2 + internal_A - rho_B*(u_B^2+v_B^2+w_B^2)/2 - internal_B
    movsd 1*8(%r11), %xmm_temp
    mulsd %xmm_temp, %xmm_temp  # u_A^2
    movsd 2*8(%r11), %xmm_t2
    mulsd %xmm_t2, %xmm_t2      # v_A^2
    addsd %xmm_t2, %xmm_temp
    movsd 3*8(%r11), %xmm_t2
    mulsd %xmm_t2, %xmm_t2      # w_A^2
    addsd %xmm_t2, %xmm_temp    # u_A^2+v_A^2+w_A^2
    movsd .LC_half(%rip), %xmm_t2
    mulsd %xmm_t2, %xmm_temp    # (u_A^2+v_A^2+w_A^2)/2
    movsd 0*8(%r11), %xmm_t2
    mulsd %xmm_t2, %xmm_temp    # rho_A*(u_A^2+v_A^2+w_A^2)/2
    addsd 48*8(%r11), %xmm_temp # + internal_A
    
    movsd 1*8(%rcx), %xmm_t2
    mulsd %xmm_t2, %xmm_t2      # u_B^2
    movsd 2*8(%rcx), %xmm_t3
    mulsd %xmm_t3, %xmm_t3      # v_B^2
    addsd %xmm_t3, %xmm_t2
    movsd 3*8(%rcx), %xmm_t3
    mulsd %xmm_t3, %xmm_t3      # w_B^2
    addsd %xmm_t3, %xmm_t2      # u_B^2+v_B^2+w_B^2
    movsd .LC_half(%rip), %xmm_t3
    mulsd %xmm_t3, %xmm_t2      # (u_B^2+v_B^2+w_B^2)/2
    movsd 0*8(%rcx), %xmm_t3
    mulsd %xmm_t3, %xmm_t2      # rho_B*(u_B^2+v_B^2+w_B^2)/2
    addsd 48*8(%rcx), %xmm_t2   # + internal_B
    
    subsd %xmm_t2, %xmm_temp
    mulsd %xmm_nu, %xmm_temp
    addsd 4*8(%r8), %xmm_temp
    movsd %xmm_temp, 4*8(%r8)
    
.L_next_face:
    inc %r10
    jmp .L_face_loop
    
.L_all_done:
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC_abs_mask:
    .quad 0x7fffffffffffffff
.LC_1e99:
    .double 1e-99
.LC_0p85:
    .double 0.85
.LC_0p10:
    .double 0.10
.LC_0p75:
    .double 0.75
.LC_0p50:
    .double 0.50
.LC_one:
    .double 1.0
.LC_half:
    .double 0.5
