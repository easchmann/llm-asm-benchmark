.section .rodata
.align 8
const_1e99:   .double 1e-99
const_1e36:   .double 1e-36
const_0_1:    .double 0.1
const_0_6:    .double 0.6
const_0_3:    .double 0.3
const_0_85:   .double 0.85
const_0_10:   .double 0.10
const_0_75:   .double 0.75
const_0_50:   .double 0.50
const_1_0:    .double 1.0
const_0_0:    .double 0.0
const_2_0:    .double 2.0
const_neg2:   .double -2.0
const_neg4:   .double -4.0
const_3_0:    .double 3.0
const_neg7:   .double -7.0
const_11:     .double 11.0
const_neg1:   .double -1.0
const_5_0:    .double 5.0
const_6_0:    .double 6.0
const_13_12:  .double 1.083333333333333
const_1_12:   .double 0.083333333333333
const_0_25:   .double 0.25
const_0_5:    .double 0.5
const_7f_mask: .quad 0x7fffffffffffffff

.text
.globl ni_faceflux
.type ni_faceflux, @function

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Allocate stack space for temporary arrays
    sub $8192, %rsp
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r14           # r14 = q
    mov %rdx, %r15           # r15 = shock
    mov %rcx, %r13           # r13 = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # r8 = flux
    
    movsd %xmm0, -80(%rbp)   # tiny
    movsd %xmm1, -88(%rbp)   # smalldens
    movsd %xmm2, -96(%rbp)   # smallpres
    movsd %xmm3, -104(%rbp)  # cvisc
    mov %r8, -112(%rbp)      # flux
    
    # ===== Step 1: Flattening =====
    # Compute flattening coefficients for cells -1 to n
    mov $-1, %r10            # c = -1
    
.flatten_loop:
    cmp %r12, %r10
    jg .flatten_done
    
    # Get pressure values at cells c-2, c-1, c, c+1, c+2
    mov %r10, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r14,%rax,1), %xmm4   # p[c-2]
    
    mov %r10, %rax
    add $2, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r14,%rax,1), %xmm5   # p[c-1]
    
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r14,%rax,1), %xmm6   # p[c]
    movsd 40(%r14,%rax,1), %xmm7   # gamma[c]
    movsd 8(%r14,%rax,1), %xmm8    # u[c]
    
    mov %r10, %rax
    add $4, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r14,%rax,1), %xmm9   # p[c+1]
    movsd 8(%r14,%rax,1), %xmm10   # u[c+1]
    
    mov %r10, %rax
    add $5, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r14,%rax,1), %xmm11  # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movsd %xmm9, %xmm0
    subsd %xmm5, %xmm0
    movq const_7f_mask(%rip), %xmm1
    andpd %xmm1, %xmm0       # d = |p[c+1] - p[c-1]|
    
    # dpres = |p[c+2] - p[c-2]|
    movsd %xmm11, %xmm2
    subsd %xmm4, %xmm2
    andpd %xmm1, %xmm2
    
    # b = d / max(dpres, 1e-99)
    movsd const_1e99(%rip), %xmm3
    maxsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3       # b
    
    # z = d / (gamma[c] * p[c])
    movsd %xmm6, %xmm2
    mulsd %xmm7, %xmm2
    movsd %xmm0, %xmm4
    divsd %xmm2, %xmm4       # z
    
    # Check if u[c+1] < u[c]
    movsd const_1_0(%rip), %xmm11   # default coefficient = 1.0
    
    comisd %xmm8, %xmm10     # compare u[c+1] with u[c]
    jae .flatten_no_shock     # if u[c+1] >= u[c], no shock
    
    # Shock case
    movsd const_0_85(%rip), %xmm2
    subsd %xmm3, %xmm2       # 0.85 - b
    movsd const_0_10(%rip), %xmm5
    divsd %xmm5, %xmm2       # (0.85 - b) / 0.10
    
    # Clamp to 0..1
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm2
    movsd const_1_0(%rip), %xmm5
    minsd %xmm5, %xmm2
    
    movsd const_0_75(%rip), %xmm5
    subsd %xmm4, %xmm5       # 0.75 - z
    movsd const_0_50(%rip), %xmm6
    divsd %xmm6, %xmm5       # (0.75 - z) / 0.50
    
    # Cap at 1
    movsd const_1_0(%rip), %xmm6
    minsd %xmm6, %xmm5
    
    # Take max
    maxsd %xmm5, %xmm2
    
    # Cap at 1
    movsd const_1_0(%rip), %xmm5
    minsd %xmm5, %xmm2
    
    movsd %xmm2, %xmm11
    
.flatten_no_shock:
    # Store coefficient
    mov %r10, %rax
    add $1, %rax
    movsd %xmm11, -2048(%rbp,%rax,8)
    
    inc %r10
    jmp .flatten_loop
    
.flatten_done:
    
    # ===== Step 2: Reconstruction (simplified - skip for now) =====
    # Use cell values directly for now
    
    # ===== Step 3: Riemann Solver =====
    mov $0, %r10             # f = 0
    
.riemann_loop:
    cmp %r12, %r10
    jg .riemann_done
    
    # Left state (cell f-1)
    mov %r10, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r14,%rax,1), %xmm0      # rhoL
    movsd 8(%r14,%rax,1), %xmm1     # uL
    movsd 16(%r14,%rax,1), %xmm2    # vL
    movsd 24(%r14,%rax,1), %xmm3    # wL
    movsd 32(%r14,%rax,1), %xmm4    # pL
    movsd 40(%r14,%rax,1), %xmm5    # gammaL
    movsd 48(%r14,%rax,1), %xmm6    # eL
    
    # Right state (cell f)
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r14,%rax,1), %xmm7      # rhoR
    movsd 8(%r14,%rax,1), %xmm8     # uR
    movsd 16(%r14,%rax,1), %xmm9    # vR
    movsd 24(%r14,%rax,1), %xmm10   # wR
    movsd 32(%r14,%rax,1), %xmm11   # pR
    movsd 40(%r14,%rax,1), %xmm12   # gammaR
    movsd 48(%r14,%rax,1), %xmm13   # eR
    
    # Save values to stack temporarily for later use
    movsd %xmm0, -120(%rbp)  # rhoL
    movsd %xmm1, -128(%rbp)  # uL
    movsd %xmm2, -136(%rbp)  # vL
    movsd %xmm3, -144(%rbp)  # wL
    movsd %xmm4, -152(%rbp)  # pL
    movsd %xmm5, -160(%rbp)  # gammaL
    movsd %xmm6, -168(%rbp)  # eL
    movsd %xmm7, -176(%rbp)  # rhoR
    movsd %xmm8, -184(%rbp)  # uR
    movsd %xmm9, -192(%rbp)  # vR
    movsd %xmm10, -200(%rbp) # wR
    movsd %xmm11, -208(%rbp) # pR
    movsd %xmm12, -216(%rbp) # gammaR
    movsd %xmm13, -224(%rbp) # eR
    
    # Check if densities and pressures are above tiny
    movsd -80(%rbp), %xmm14
    
    movsd %xmm0, %xmm15
    minsd %xmm7, %xmm15
    minsd %xmm4, %xmm15
    minsd %xmm11, %xmm15
    
    comisd %xmm14, %xmm15
    jbe .riemann_zero_flux
    
    # Compute sound speeds
    movsd %xmm4, %xmm14
    mulsd %xmm5, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14    # cL
    
    movsd %xmm11, %xmm15
    mulsd %xmm12, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15    # cR
    
    movsd %xmm14, -232(%rbp) # cL
    movsd %xmm15, -240(%rbp) # cR
    
    # Compute wave speeds: SL, SR
    movsd %xmm1, %xmm2       # uL
    subsd %xmm14, %xmm2      # uL - cL
    
    movsd %xmm8, %xmm3       # uR
    subsd %xmm15, %xmm3      # uR - cR
    
    # SL = min(uL-cL, uR-cR)
    movsd %xmm2, %xmm4
    minsd %xmm3, %xmm4       # SL
    
    # SR = max(uL+cL, uR+cR)
    movsd %xmm1, %xmm2
    addsd %xmm14, %xmm2      # uL + cL
    
    movsd %xmm8, %xmm3
    addsd %xmm15, %xmm3      # uR + cR
    
    movsd %xmm2, %xmm5
    maxsd %xmm3, %xmm5       # SR
    
    movsd %xmm4, -248(%rbp)  # SL
    movsd %xmm5, -256(%rbp)  # SR
    
    # Check hybrid condition
    cmp $0, %r13
    je .riemann_no_hybrid
    
    # Check shock flags
    mov %r10, %rax
    sub $1, %rax
    mov (%r15,%rax,8), %rbx  # shock[f-1]
    
    mov %r10, %rax
    mov (%r15,%rax,8), %rcx  # shock[f]
    
    or %rcx, %rbx
    cmp $0, %rbx
    je .riemann_no_hybrid
    
    # Hybrid case with shock
    movsd -248(%rbp), %xmm4  # SL
    movsd -256(%rbp), %xmm5  # SR
    
    xorpd %xmm0, %xmm0
    
    comisd %xmm0, %xmm4
    jbe .riemann_hybrid_not_left  # if SL <= 0
    
    # SL > 0: use left flux
    jmp .riemann_use_left
    
.riemann_hybrid_not_left:
    comisd %xmm0, %xmm5
    jl .riemann_hybrid_center    # if SR < 0
    
    # SR >= 0: center computation
    jmp .riemann_hybrid_center
    
.riemann_use_left:
    # Use left state
    movsd -120(%rbp), %xmm0  # rhoL
    movsd -128(%rbp), %xmm1  # uL
    movsd -152(%rbp), %xmm4  # pL
    
    movsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2
    movsd -136(%rbp), %xmm3
    mulsd %xmm3, %xmm3
    movsd -144(%rbp), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm3, %xmm2
    addsd %xmm6, %xmm2       # u^2 + v^2 + w^2
    
    movsd %xmm0, %xmm3
    mulsd const_0_5(%rip), %xmm2
    mulsd %xmm3, %xmm2
    movsd -168(%rbp), %xmm6
    addsd %xmm6, %xmm2       # E_L
    
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3       # rho*u for mass flux
    
    movsd %xmm3, -264(%rbp)  # mass flux component
    
    movsd %xmm3, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm4, %xmm6       # x-momentum flux = rho*u*u + p
    movsd %xmm6, -272(%rbp)  # x-momentum flux
    
    jmp .riemann_store_flux
    
.riemann_hybrid_center:
    # Center computation (Roe-type solver)
    xorpd %xmm0, %xmm0
    movsd %xmm0, -264(%rbp)
    movsd %xmm0, -272(%rbp)
    jmp .riemann_store_flux
    
.riemann_no_hybrid:
    # Non-hybrid case
    movsd -248(%rbp), %xmm4  # SL
    movsd -256(%rbp), %xmm5  # SR
    
    xorpd %xmm0, %xmm0
    
    comisd %xmm0, %xmm4
    jl .riemann_check_right  # if SL < 0
    
    # SL >= 0: use left flux
    jmp .riemann_use_left
    
.riemann_check_right:
    comisd %xmm0, %xmm5
    jge .riemann_center_non_hybrid  # if SR >= 0
    
    # SR < 0: use right flux
    movsd -176(%rbp), %xmm0  # rhoR
    movsd -184(%rbp), %xmm1  # uR
    movsd -208(%rbp), %xmm4  # pR
    
    movsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2
    movsd -192(%rbp), %xmm3
    mulsd %xmm3, %xmm3
    movsd -200(%rbp), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm3, %xmm2
    addsd %xmm6, %xmm2       # u^2 + v^2 + w^2
    
    movsd %xmm0, %xmm3
    mulsd const_0_5(%rip), %xmm2
    mulsd %xmm3, %xmm2
    movsd -224(%rbp), %xmm6
    addsd %xmm6, %xmm2       # E_R
    
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3       # rho*u for mass flux
    
    movsd %xmm3, -264(%rbp)  # mass flux component
    
    movsd %xmm3, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm4, %xmm6       # x-momentum flux = rho*u*u + p
    movsd %xmm6, -272(%rbp)  # x-momentum flux
    
    jmp .riemann_store_flux
    
.riemann_center_non_hybrid:
    # Center computation for non-hybrid
    xorpd %xmm0, %xmm0
    movsd %xmm0, -264(%rbp)
    movsd %xmm0, -272(%rbp)
    
.riemann_store_flux:
    # Store 5 flux components
    mov -112(%rbp), %rax
    mov %r10, %rbx
    imul $5, %rbx
    
    movsd -264(%rbp), %xmm0  # mass flux
    movsd -272(%rbp), %xmm1  # x-momentum flux
    
    movsd %xmm0, (%rax,%rbx,8)      # mass
    movsd %xmm1, 8(%rax,%rbx,8)     # x-momentum
    xorpd %xmm0, %xmm0
    movsd %xmm0, 16(%rax,%rbx,8)    # y-momentum
    movsd %xmm0, 24(%rax,%rbx,8)    # z-momentum
    movsd %xmm0, 32(%rax,%rbx,8)    # energy
    
    jmp .riemann_next
    
.riemann_zero_flux:
    mov -112(%rbp), %rax
    mov %r10, %rbx
    imul $5, %rbx
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rax,%rbx,8)
    movsd %xmm0, 8(%rax,%rbx,8)
    movsd %xmm0, 16(%rax,%rbx,8)
    movsd %xmm0, 24(%rax,%rbx,8)
    movsd %xmm0, 32(%rax,%rbx,8)
    
.riemann_next:
    inc %r10
    jmp .riemann_loop
    
.riemann_done:
    
    # ===== Step 4: Viscosity =====
    movsd -104(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .viscosity_done       # if cvisc == 0, skip
    
    mov $0, %r10             # f = 0
    
.visc_loop:
    cmp %r12, %r10
    jg .viscosity_done
    
    # Get cell values A (f-1) and B (f)
    mov %r10, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r14,%rax,1), %xmm1      # rhoA
    movsd 8(%r14,%rax,1), %xmm2     # uA
    movsd 16(%r14,%rax,1), %xmm3    # vA
    movsd 24(%r14,%rax,1), %xmm4    # wA
    movsd 48(%r14,%rax,1), %xmm5    # eA
    
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r14,%rax,1), %xmm6      # rhoB
    movsd 8(%r14,%rax,1), %xmm7     # uB
    movsd 16(%r14,%rax,1), %xmm8    # vB
    movsd 24(%r14,%rax,1), %xmm9    # wB
    movsd 48(%r14,%rax,1), %xmm10   # eB
    
    # nu = cvisc * max(uA - uB, 0)
    movsd %xmm2, %xmm11
    subsd %xmm7, %xmm11
    xorpd %xmm12, %xmm12
    maxsd %xmm12, %xmm11
    
    movsd -104(%rbp), %xmm13
    mulsd %xmm11, %xmm13     # nu
    
    # Build conserved vectors
    # ConsA = (rhoA, rhoA*uA, rhoA*vA, rhoA*wA, ke_A + eA)
    movsd %xmm1, %xmm11
    mulsd %xmm2, %xmm11     # rhoA*uA
    
    movsd %xmm2, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm3, %xmm14
    mulsd %xmm3, %xmm14
    addsd %xmm14, %xmm12
    movsd %xmm4, %xmm14
    mulsd %xmm4, %xmm14
    addsd %xmm14, %xmm12     # u^2 + v^2 + w^2
    
    movsd %xmm1, %xmm14
    mulsd const_0_5(%rip), %xmm12
    mulsd %xmm14, %xmm12
    addsd %xmm5, %xmm12      # E_A = ke + e
    
    # Store to stack for easier access
    movsd %xmm1, -280(%rbp)   # rhoA
    movsd %xmm11, -288(%rbp)  # rhoA*uA
    movsd %xmm1, %xmm14
    mulsd %xmm3, %xmm14
    movsd %xmm14, -296(%rbp)  # rhoA*vA
    movsd %xmm1, %xmm14
    mulsd %xmm4, %xmm14
    movsd %xmm14, -304(%rbp)  # rhoA*wA
    movsd %xmm12, -312(%rbp)  # E_A
    
    # ConsB
    movsd %xmm6, %xmm11
    mulsd %xmm7, %xmm11     # rhoB*uB
    
    movsd %xmm7, %xmm12
    mulsd %xmm7, %xmm12
    movsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    addsd %xmm14, %xmm12
    movsd %xmm9, %xmm14
    mulsd %xmm9, %xmm14
    addsd %xmm14, %xmm12     # u^2 + v^2 + w^2
    
    movsd %xmm6, %xmm14
    mulsd const_0_5(%rip), %xmm12
    mulsd %xmm14, %xmm12
    addsd %xmm10, %xmm12     # E_B
    
    # Store to stack
    movsd %xmm6, -320(%rbp)   # rhoB
    movsd %xmm11, -328(%rbp)  # rhoB*uB
    movsd %xmm6, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -336(%rbp)  # rhoB*vB
    movsd %xmm6, %xmm14
    mulsd %xmm9, %xmm14
    movsd %xmm14, -344(%rbp)  # rhoB*wB
    movsd %xmm12, -352(%rbp)  # E_B
    
    # Add nu * (ConsA - ConsB) to flux
    mov -112(%rbp), %rax
    mov %r10, %rbx
    imul $5, %rbx
    
    movsd (%rax,%rbx,8), %xmm0      # current mass flux
    movsd -280(%rbp), %xmm1
    subsd -320(%rbp), %xmm1
    mulsd %xmm13, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rax,%rbx,8)
    
    movsd 8(%rax,%rbx,8), %xmm0     # current x-momentum flux
    movsd -288(%rbp), %xmm1
    subsd -328(%rbp), %xmm1
    mulsd %xmm13, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%rax,%rbx,8)
    
    movsd 16(%rax,%rbx,8), %xmm0    # current y-momentum flux
    movsd -296(%rbp), %xmm1
    subsd -336(%rbp), %xmm1
    mulsd %xmm13, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%rax,%rbx,8)
    
    movsd 24(%rax,%rbx,8), %xmm0    # current z-momentum flux
    movsd -304(%rbp), %xmm1
    subsd -344(%rbp), %xmm1
    mulsd %xmm13, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%rax,%rbx,8)
    
    movsd 32(%rax,%rbx,8), %xmm0    # current energy flux
    movsd -312(%rbp), %xmm1
    subsd -352(%rbp), %xmm1
    mulsd %xmm13, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%rax,%rbx,8)
    
    inc %r10
    jmp .visc_loop
    
.viscosity_done:
    
    # Restore registers
    add $8192, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
