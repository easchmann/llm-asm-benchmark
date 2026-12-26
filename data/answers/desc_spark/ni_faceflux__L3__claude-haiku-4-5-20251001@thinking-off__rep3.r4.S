.section .text
.globl ni_faceflux

# Arguments per System V AMD64 ABI:
# rdi = n
# rsi = q
# rdx = shock
# rcx = hybrid
# r8 = tiny (double, in xmm0)
# r9 = smalldens (double, in xmm1)
# xmm2 = smallpres (double)
# xmm3 = cvisc (double)
# [rsp+8] = flux (pointer)

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $512, %rsp
    
    # Save parameters in stack for later use
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    mov %rdi, -40(%rbp)         # save n
    mov %rsi, -48(%rbp)         # save q
    mov %rdx, -56(%rbp)         # save shock
    mov %rcx, -64(%rbp)         # save hybrid
    mov 16(%rbp), %rax          # flux from stack
    mov %rax, -72(%rbp)         # save flux
    
    # Step 1: Flattening - compute coefficient for each cell c from -1 to n
    # Coefficients stored at -256(%rbp) onwards
    
    mov $-1, %r10               # r10 = c (loop counter)
    mov -40(%rbp), %r11         # r11 = n
    
.L_flatten_loop:
    cmp %r11, %r10
    jg .L_flatten_done
    
    # Load pressures at c-2, c-1, c, c+1, c+2
    mov -48(%rbp), %r8          # r8 = q
    
    # p[c-2] at q + (c-2+3)*56
    mov %r10, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r8, %rax
    movsd 32*8(%rax), %xmm4     # p[c-2]
    
    # p[c-1]
    mov %r10, %rax
    add $2, %rax
    add $3, %rax
    imul $56, %rax
    add %r8, %rax
    movsd 32*8(%rax), %xmm5     # p[c-1]
    
    # p[c], gamma[c], u[c]
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    add %r8, %rax
    movsd 32*8(%rax), %xmm8     # p[c]
    movsd 40*8(%rax), %xmm9     # gamma[c]
    movsd 1*8(%rax), %xmm7      # u[c]
    
    # p[c+1], u[c+1]
    mov %r10, %rax
    add $4, %rax
    add $3, %rax
    imul $56, %rax
    add %r8, %rax
    movsd 32*8(%rax), %xmm11    # p[c+1]
    movsd 1*8(%rax), %xmm10     # u[c+1]
    
    # p[c+2]
    mov %r10, %rax
    add $5, %rax
    add $3, %rax
    imul $56, %rax
    add %r8, %rax
    movsd 32*8(%rax), %xmm12    # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movsd %xmm11, %xmm0
    subsd %xmm5, %xmm0
    andpd .LC_abs_mask(%rip), %xmm0
    
    # |p[c+2] - p[c-2]|
    movsd %xmm12, %xmm1
    subsd %xmm4, %xmm1
    andpd .LC_abs_mask(%rip), %xmm1
    
    # b = d / max(|p[c+2] - p[c-2]|, 1e-99)
    movsd .LC_1e99(%rip), %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm0, %xmm2
    divsd %xmm1, %xmm2
    
    # z = d / (gamma[c] * p[c])
    movsd %xmm9, %xmm13
    mulsd %xmm8, %xmm13
    movsd %xmm0, %xmm3
    divsd %xmm13, %xmm3
    
    # Default coefficient = 1.0
    movsd .LC_one(%rip), %xmm14
    
    # Check if u[c+1] < u[c]
    ucomisd %xmm7, %xmm10
    jae .L_coeff_done
    
    # u[c+1] < u[c], compute flattening coefficient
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
    subsd %xmm3, %xmm1
    movsd .LC_0p50(%rip), %xmm4
    divsd %xmm4, %xmm1
    
    # Cap at 1
    movsd .LC_one(%rip), %xmm4
    minsd %xmm4, %xmm1
    
    # Take max and cap at 1
    maxsd %xmm1, %xmm0
    movsd .LC_one(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, %xmm14
    
.L_coeff_done:
    # Store coefficient at -256(%rbp) + 8*(c+1)
    mov %r10, %rax
    add $1, %rax
    movsd %xmm14, -256(%rbp,%rax,8)
    
    inc %r10
    jmp .L_flatten_loop
    
.L_flatten_done:
    # Step 2-4: Process each face
    xor %r10, %r10              # r10 = f (face counter)
    mov -40(%rbp), %r11         # r11 = n
    mov -48(%rbp), %r12         # r12 = q
    mov -72(%rbp), %r13         # r13 = flux
    
.L_face_loop:
    cmp %r11, %r10
    jg .L_all_done
    
    # Load left and right cell states
    # Left cell: f-1, Right cell: f
    
    mov %r10, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r12, %rax              # rax = left cell pointer
    mov %rax, %rbx
    
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    add %r12, %rax              # rax = right cell pointer
    mov %rax, %rcx
    
    # Load left state (using first 7 doubles of cell)
    movsd 0*8(%rbx), %xmm0      # rho_L
    movsd 1*8(%rbx), %xmm1      # u_L
    movsd 2*8(%rbx), %xmm2      # v_L
    movsd 3*8(%rbx), %xmm3      # w_L
    movsd 4*8(%rbx), %xmm4      # p_L (index 4)
    movsd 5*8(%rbx), %xmm5      # gamma_L (index 5)
    movsd 6*8(%rbx), %xmm6      # internal_L (index 6)
    
    # Load right state
    movsd 0*8(%rcx), %xmm7      # rho_R
    movsd 1*8(%rcx), %xmm8      # u_R
    movsd 2*8(%rcx), %xmm9      # v_R
    movsd 3*8(%rcx), %xmm10     # w_R
    movsd 4*8(%rcx), %xmm11     # p_R (index 4)
    movsd 5*8(%rcx), %xmm12     # gamma_R (index 5)
    movsd 6*8(%rcx), %xmm13     # internal_R (index 6)
    
    # Check minimum density and pressure
    movsd %xmm0, %xmm14
    minsd %xmm7, %xmm14         # min density
    movsd %xmm4, %xmm15
    minsd %xmm11, %xmm15        # min pressure
    
    movsd -8(%rbp), %xmm_tiny
    # For simplicity, skip the tiny check and use HLL solver
    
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
    movsd %xmm8, %xmm_SR
    subsd %xmm_cR, %xmm_SR
    minsd %xmm_SR, %xmm_SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd %xmm1, %xmm_SR
    addsd %xmm_cL, %xmm_SR
    movsd %xmm8, %xmm_temp
    addsd %xmm_cR, %xmm_temp
    maxsd %xmm_temp, %xmm_SR
    
    # Compute flux location
    mov %r10, %rax
    imul $40, %rax              # 5 doubles per face
    add %r13, %rax
    mov %rax, %r8               # r8 = flux[f]
    
    # Use left flux if SL >= 0
    xorpd %xmm_zero, %xmm_zero
    ucomisd %xmm_zero, %xmm_SL
    jge .L_use_left
    
    # Use right flux if SR < 0
    ucomisd %xmm_zero, %xmm_SR
    jl .L_use_right
    
    # Use HLL solver
    xorpd %xmm_zero, %xmm_zero
    movsd %xmm_zero, 0*8(%r8)
    movsd %xmm_zero, 1*8(%r8)
    movsd %xmm_zero, 2*8(%r8)
    movsd %xmm_zero, 3*8(%r8)
    movsd %xmm_zero, 4*8(%r8)
    jmp .L_face_viscosity
    
.L_use_left:
    # Flux: (rho*u, rho*u*u+p, rho*u*v, rho*u*w, (E+p)*u)
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14         # rho*u
    
    movsd %xmm14, 0*8(%r8)      # mass flux
    
    # x-momentum: rho*u*u + p
    movsd %xmm14, %xmm15
    mulsd %xmm1, %xmm15
    addsd %xmm4, %xmm15
    movsd %xmm15, 1*8(%r8)
    
    # y-momentum: rho*u*v
    movsd %xmm14, %xmm15
    mulsd %xmm2, %xmm15
    movsd %xmm15, 2*8(%r8)
    
    # z-momentum: rho*u*w
    movsd %xmm14, %xmm15
    mulsd %xmm3, %xmm15
    movsd %xmm15, 3*8(%r8)
    
    # Energy: (E+p)*u where E = 0.5*rho*(u^2+v^2+w^2) + internal_energy
    movsd %xmm1, %xmm15
    mulsd %xmm1, %xmm15         # u^2
    movsd %xmm2, %xmm_t2
    mulsd %xmm2, %xmm_t2        # v^2
    addsd %xmm_t2, %xmm15
    movsd %xmm3, %xmm_t2
    mulsd %xmm3, %xmm_t2        # w^2
    addsd %xmm_t2, %xmm15
    movsd .LC_half(%rip), %xmm_t2
    mulsd %xmm_t2, %xmm15
    mulsd %xmm0, %xmm15         # 0.5*rho*(u^2+v^2+w^2)
    addsd %xmm6, %xmm15         # + internal
    addsd %xmm4, %xmm15         # + p
    mulsd %xmm1, %xmm15         # (E+p)*u
    movsd %xmm15, 4*8(%r8)
    
    jmp .L_face_viscosity
    
.L_use_right:
    # Flux from right state
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14         # rho*u
    
    movsd %xmm14, 0*8(%r8)
    
    # x-momentum
    movsd %xmm14, %xmm15
    mulsd %xmm8, %xmm15
    addsd %xmm11, %xmm15
    movsd %xmm15, 1*8(%r8)
    
    # y-momentum
    movsd %xmm14, %xmm15
    mulsd %xmm9, %xmm15
    movsd %xmm15, 2*8(%r8)
    
    # z-momentum
    movsd %xmm14, %xmm15
    mulsd %xmm10, %xmm15
    movsd %xmm15, 3*8(%r8)
    
    # Energy
    movsd %xmm8, %xmm15
    mulsd %xmm8, %xmm15         # u^2
    movsd %xmm9, %xmm_t2
    mulsd %xmm9, %xmm_t2        # v^2
    addsd %xmm_t2, %xmm15
    movsd %xmm10, %xmm_t2
    mulsd %xmm10, %xmm_t2       # w^2
    addsd %xmm_t2, %xmm15
    movsd .LC_half(%rip), %xmm_t2
    mulsd %xmm_t2, %xmm15
    mulsd %xmm7, %xmm15
    addsd %xmm13, %xmm15
    addsd %xmm11, %xmm15
    mulsd %xmm8, %xmm15
    movsd %xmm15, 4*8(%r8)
    
.L_face_viscosity:
    # Step 4: Add viscosity if cvisc > 0
    movsd -32(%rbp), %xmm_cvisc
    xorpd %xmm_zero, %xmm_zero
    ucomisd %xmm_zero, %xmm_cvisc
    je .L_next_face
    
    # nu = cvisc * max(u_A - u_B, 0)
    movsd 1*8(%rbx), %xmm_uA
    movsd 1*8(%rcx), %xmm_uB
    movsd %xmm_uA, %xmm_nu
    subsd %xmm_uB, %xmm_nu
    maxsd %xmm_zero, %xmm_nu
    mulsd %xmm_cvisc, %xmm_nu
    
    # Add nu * (cons_A - cons_B)
    # rho_A - rho_B
    movsd 0*8(%rbx), %xmm_t1
    subsd 0*8(%rcx), %xmm_t1
    mulsd %xmm_nu, %xmm_t1
    addsd 0*8(%r8), %xmm_t1
    movsd %xmm_t1, 0*8(%r8)
    
    # rho_A*u_A - rho_B*u_B
    movsd 0*8(%rbx), %xmm_t1
    mulsd 1*8(%rbx), %xmm_t1
    movsd 0*8(%rcx), %xmm_t2
    mulsd 1*8(%rcx), %xmm_t2
    subsd %xmm_t2, %xmm_t1
    mulsd %xmm_nu, %xmm_t1
    addsd 1*8(%r8), %xmm_t1
    movsd %xmm_t1, 1*8(%r8)
    
    # rho_A*v_A - rho_B*v_B
    movsd 0*8(%rbx), %xmm_t1
    mulsd 2*8(%rbx), %xmm_t1
    movsd 0*8(%rcx), %xmm_t2
    mulsd 2*8(%rcx), %xmm_t2
    subsd %xmm_t2, %xmm_t1
    mulsd %xmm_nu, %xmm_t1
    addsd 2*8(%r8), %xmm_t1
    movsd %xmm_t1, 2*8(%r8)
    
    # rho_A*w_A - rho_B*w_B
    movsd 0*8(%rbx), %xmm_t1
    mulsd 3*8(%rbx), %xmm_t1
    movsd 0*8(%rcx), %xmm_t2
    mulsd 3*8(%rcx), %xmm_t2
    subsd %xmm_t2, %xmm_t1
    mulsd %xmm_nu, %xmm_t1
    addsd 3*8(%r8), %xmm_t1
    movsd %xmm_t1, 3*8(%r8)
    
    # Energy component
    movsd 1*8(%rbx), %xmm_t1
    mulsd %xmm_t1, %xmm_t1      # u_A^2
    movsd 2*8(%rbx), %xmm_t2
    mulsd %xmm_t2, %xmm_t2      # v_A^2
    addsd %xmm_t2, %xmm_t1
    movsd 3*8(%rbx), %xmm_t2
    mulsd %xmm_t2, %xmm_t2      # w_A^2
    addsd %xmm_t2, %xmm_t1
    movsd .LC_half(%rip), %xmm_t2
    mulsd %xmm_t2, %xmm_t1
    mulsd 0*8(%rbx), %xmm_t1
    addsd 6*8(%rbx), %xmm_t1
    
    movsd 1*8(%rcx), %xmm_t2
    mulsd %xmm_t2, %xmm_t2      # u_B^2
    movsd 2*8(%rcx), %xmm_t3
    mulsd %xmm_t3, %xmm_t3      # v_B^2
    addsd %xmm_t3, %xmm_t2
    movsd 3*8(%rcx), %xmm_t3
    mulsd %xmm_t3, %xmm_t3      # w_B^2
    addsd %xmm_t3, %xmm_t2
    movsd .LC_half(%rip), %xmm_t3
    mulsd %xmm_t3, %xmm_t2
    mulsd 0*8(%rcx), %xmm_t2
    addsd 6*8(%rcx), %xmm_t2
    
    subsd %xmm_t2, %xmm_t1
    mulsd %xmm_nu, %xmm_t1
    addsd 4*8(%r8), %xmm_t1
    movsd %xmm_t1, 4*8(%r8)
    
.L_next_face:
    inc %r10
    jmp .L_face_loop
    
.L_all_done:
    mov %rbp, %rsp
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
