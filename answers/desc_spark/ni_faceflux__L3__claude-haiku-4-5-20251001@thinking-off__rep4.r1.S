.section .rodata
.align 8
const_1e99:  .double 1e-99
const_1e36:  .double 1e-36
const_0_1:   .double 0.1
const_0_6:   .double 0.6
const_0_3:   .double 0.3
const_0_85:  .double 0.85
const_0_10:  .double 0.10
const_0_75:  .double 0.75
const_0_50:  .double 0.50
const_1_0:   .double 1.0
const_0_0:   .double 0.0
const_2_0:   .double 2.0
const_neg2:  .double -2.0
const_neg4:  .double -4.0
const_3_0:   .double 3.0
const_neg7:  .double -7.0
const_11:    .double 11.0
const_neg1:  .double -1.0
const_5_0:   .double 5.0
const_6_0:   .double 6.0
const_13_12: .double 1.083333333333333
const_0_25:  .double 0.25
const_0_5:   .double 0.5
const_7f_mask: .quad 0x7fffffffffffffff

.text
.globl ni_faceflux
.type ni_faceflux, @function

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Allocate stack space for local variables
    sub $2048, %rsp
    
    # Save arguments on stack
    mov %rdi, -8(%rbp)       # n
    mov %rsi, -16(%rbp)      # q
    mov %rdx, -24(%rbp)      # shock
    mov %rcx, -32(%rbp)      # hybrid
    movsd %xmm0, -40(%rbp)   # tiny
    movsd %xmm1, -48(%rbp)   # smalldens
    movsd %xmm2, -56(%rbp)   # smallpres
    movsd %xmm3, -64(%rbp)   # cvisc
    mov %r8, -72(%rbp)       # flux
    
    mov %rdi, %r12           # r12 = n
    
    # ===== Step 1: Flattening =====
    # Compute flattening coefficients for cells -1 to n
    mov $-1, %r13            # r13 = c (loop counter)
    
.flatten_loop:
    cmp %r12, %r13
    jg .flatten_done
    
    # Get indices for cells c-2, c-1, c, c+1, c+2
    # Each cell has 7 doubles (56 bytes)
    # Cell i is at offset (i+3)*56 in array q
    
    mov %r13, %rax
    add $1, %rax             # c-2 index
    imul $56, %rax
    movsd 32(%rsi,%rax,1), %xmm4   # p[c-2]
    
    mov %r13, %rax
    add $2, %rax             # c-1 index
    imul $56, %rax
    movsd 32(%rsi,%rax,1), %xmm5   # p[c-1]
    
    mov %r13, %rax
    add $3, %rax             # c index
    imul $56, %rax
    movsd 32(%rsi,%rax,1), %xmm6   # p[c]
    movsd 40(%rsi,%rax,1), %xmm10  # gamma[c]
    movsd 8(%rsi,%rax,1), %xmm11   # u[c]
    
    mov %r13, %rax
    add $4, %rax             # c+1 index
    imul $56, %rax
    movsd 32(%rsi,%rax,1), %xmm7   # p[c+1]
    movsd 8(%rsi,%rax,1), %xmm9    # u[c+1]
    
    mov %r13, %rax
    add $5, %rax             # c+2 index
    imul $56, %rax
    movsd 32(%rsi,%rax,1), %xmm8   # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movsd %xmm7, %xmm0
    subsd %xmm5, %xmm0
    # Compute absolute value: use AND with sign mask
    movsd const_7f_mask(%rip), %xmm1
    andpd %xmm1, %xmm0       # d = |p[c+1] - p[c-1]|
    
    # b = d / max(|p[c+2] - p[c-2]|, 1e-99)
    movsd %xmm8, %xmm2
    subsd %xmm4, %xmm2
    andpd %xmm1, %xmm2       # |p[c+2] - p[c-2]|
    
    movsd const_1e99(%rip), %xmm3
    maxsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3       # b = d / max(...)
    
    # z = d / (gamma[c] * p[c])
    movsd %xmm6, %xmm2
    mulsd %xmm10, %xmm2
    movsd %xmm0, %xmm4
    divsd %xmm2, %xmm4       # z
    
    # Check if u[c+1] < u[c]
    movsd %xmm9, %xmm2
    comisd %xmm11, %xmm2
    jae .flatten_no_shock     # if u[c+1] >= u[c], no shock
    
    # Shock case: compute coefficient
    movsd const_0_85(%rip), %xmm2
    subsd %xmm3, %xmm2       # 0.85 - b
    movsd const_0_10(%rip), %xmm5
    divsd %xmm5, %xmm2       # (0.85 - b) / 0.10
    
    # Clamp to 0..1
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm2       # max with 0
    movsd const_1_0(%rip), %xmm5
    minsd %xmm5, %xmm2       # min with 1
    
    movsd const_0_75(%rip), %xmm5
    subsd %xmm4, %xmm5       # 0.75 - z
    movsd const_0_50(%rip), %xmm6
    divsd %xmm6, %xmm5       # (0.75 - z) / 0.50
    
    # Cap at 1
    movsd const_1_0(%rip), %xmm6
    minsd %xmm6, %xmm5
    
    # Take max of the two
    maxsd %xmm5, %xmm2       # max((0.85-b)/0.10, (0.75-z)/0.50)
    
    # Cap at 1
    movsd const_1_0(%rip), %xmm5
    minsd %xmm5, %xmm2
    
    movsd %xmm2, %xmm9
    jmp .flatten_store
    
.flatten_no_shock:
    movsd const_1_0(%rip), %xmm9
    
.flatten_store:
    # Store coefficient at flatten_coeff[c+1]
    # Using stack at offset 1024 for flattening coefficients
    mov %r13, %rax
    add $1, %rax
    movsd %xmm9, 1024(%rsp,%rax,8)
    
    inc %r13
    jmp .flatten_loop
    
.flatten_done:
    
    # ===== Step 2: Reconstruction (simplified) =====
    # For now, use cell values directly as face values
    # and store them for use in Riemann solver
    
    # ===== Step 3: Riemann Solver =====
    mov $0, %r13             # f = 0 to n
    
.riemann_loop:
    cmp %r12, %r13
    jg .riemann_done
    
    # Get left state (cell f-1)
    mov %r13, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%rsi,%rax,1), %xmm0      # rhoL
    movsd 8(%rsi,%rax,1), %xmm1     # uL
    movsd 16(%rsi,%rax,1), %xmm2    # vL
    movsd 24(%rsi,%rax,1), %xmm3    # wL
    movsd 32(%rsi,%rax,1), %xmm4    # pL
    movsd 40(%rsi,%rax,1), %xmm5    # gammaL
    movsd 48(%rsi,%rax,1), %xmm6    # eL (internal energy per volume)
    
    # Get right state (cell f)
    mov %r13, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%rsi,%rax,1), %xmm7      # rhoR
    movsd 8(%rsi,%rax,1), %xmm8     # uR
    movsd 16(%rsi,%rax,1), %xmm9    # vR
    movsd 24(%rsi,%rax,1), %xmm10   # wR
    movsd 32(%rsi,%rax,1), %xmm11   # pR
    movsd 40(%rsi,%rax,1), %xmm12   # gammaR
    movsd 48(%rsi,%rax,1), %xmm13   # eR
    
    # Check tiny condition: min(rhoL, rhoR, pL, pR) > tiny
    movsd -40(%rbp), %xmm14
    
    movsd %xmm0, %xmm15
    minsd %xmm7, %xmm15
    minsd %xmm4, %xmm15
    minsd %xmm11, %xmm15
    
    comisd %xmm14, %xmm15
    jbe .riemann_zero_flux
    
    # Compute sound speeds
    # cL = sqrt(gammaL * pL / rhoL)
    movsd %xmm4, %xmm14
    mulsd %xmm5, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14    # cL
    
    # cR = sqrt(gammaR * pR / rhoR)
    movsd %xmm11, %xmm15
    mulsd %xmm12, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15    # cR
    
    # Compute wave speeds
    # SL = min(uL - cL, uR - cR)
    movsd %xmm1, %xmm0
    subsd %xmm14, %xmm0      # uL - cL
    
    movsd %xmm8, %xmm2
    subsd %xmm15, %xmm2      # uR - cR
    
    minsd %xmm2, %xmm0       # SL
    
    # SR = max(uL + cL, uR + cR)
    movsd %xmm1, %xmm2
    addsd %xmm14, %xmm2      # uL + cL
    
    movsd %xmm8, %xmm3
    addsd %xmm15, %xmm3      # uR + cR
    
    maxsd %xmm3, %xmm2       # SR
    
    # Store SL, SR on stack for use in flux computation
    movsd %xmm0, 512(%rsp)   # SL
    movsd %xmm2, 520(%rsp)   # SR
    
    # Conserved vectors
    # Left: (rho, rho*u, rho*v, rho*w, 0.5*rho*(u^2+v^2+w^2) + e)
    movsd %xmm0, 528(%rsp)   # rhoL
    movsd %xmm1, 536(%rsp)   # uL
    movsd %xmm2, 544(%rsp)   # vL
    movsd %xmm3, 552(%rsp)   # wL
    movsd %xmm4, 560(%rsp)   # pL
    
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, 568(%rsp)  # rhoL*uL
    
    movsd %xmm0, %xmm14
    mulsd %xmm2, %xmm14
    movsd %xmm14, 576(%rsp)  # rhoL*vL
    
    movsd %xmm0, %xmm14
    mulsd %xmm3, %xmm14
    movsd %xmm14, 584(%rsp)  # rhoL*wL
    
    # Kinetic energy left
    movsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14     # uL^2
    movsd %xmm2, %xmm15
    mulsd %xmm2, %xmm15     # vL^2
    addsd %xmm15, %xmm14
    movsd %xmm3, %xmm15
    mulsd %xmm3, %xmm15     # wL^2
    addsd %xmm15, %xmm14
    mulsd const_0_5(%rip), %xmm14
    mulsd %xmm0, %xmm14
    addsd %xmm6, %xmm14
    movsd %xmm14, 592(%rsp)  # consL[4]
    
    # Right conserved
    movsd %xmm7, 600(%rsp)   # rhoR
    movsd %xmm8, 608(%rsp)   # uR
    movsd %xmm9, 616(%rsp)   # vR
    movsd %xmm10, 624(%rsp)  # wR
    movsd %xmm11, 632(%rsp)  # pR
    
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, 640(%rsp)  # rhoR*uR
    
    movsd %xmm7, %xmm14
    mulsd %xmm9, %xmm14
    movsd %xmm14, 648(%rsp)  # rhoR*vR
    
    movsd %xmm7, %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, 656(%rsp)  # rhoR*wR
    
    # Kinetic energy right
    movsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14     # uR^2
    movsd %xmm9, %xmm15
    mulsd %xmm9, %xmm15     # vR^2
    addsd %xmm15, %xmm14
    movsd %xmm10, %xmm15
    mulsd %xmm10, %xmm15    # wR^2
    addsd %xmm15, %xmm14
    mulsd const_0_5(%rip), %xmm14
    mulsd %xmm7, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, 664(%rsp)  # consR[4]
    
    # Physical fluxes = conserved * u, with pressure addition and energy modification
    # Left physical flux:
    movsd 568(%rsp), %xmm0   # rhoL*uL (mass flux)
    
    movsd 568(%rsp), %xmm1
    mulsd %xmm1, %xmm1      # (rhoL*uL)*uL = rhoL*uL^2
    addsd %xmm4, %xmm1      # + pL
    
    movsd 568(%rsp), %xmm2
    movsd 576(%rsp), %xmm3
    mulsd %xmm2, %xmm3      # (rhoL*uL)*vL / rhoL ... compute directly
    movsd %xmm1, %xmm14
    movsd 576(%rsp), %xmm2
    movsd 568(%rsp), %xmm3
    movsd 528(%rsp), %xmm4
    movsd %xmm3, %xmm5
    divsd %xmm4, %xmm5
    mulsd %xmm2, %xmm5
    mulsd %xmm1, %xmm5     # rhoL*uL*vL
    
    movsd 568(%rsp), %xmm2
    movsd 584(%rsp), %xmm3
    movsd 528(%rsp), %xmm4
    movsd %xmm2, %xmm6
    divsd %xmm4, %xmm6
    mulsd %xmm3, %xmm6
    mulsd %xmm1, %xmm6     # rhoL*uL*wL
    
    # Energy flux left
    movsd 592(%rsp), %xmm2
    addsd 560(%rsp), %xmm2  # eL + pL
    movsd 568(%rsp), %xmm3
    mulsd %xmm3, %xmm2     # (eL + pL) * uL
    
    # Choose flux based on wave speeds and hybrid flag
    movsd 512(%rsp), %xmm3  # SL
    movsd 520(%rsp), %xmm4  # SR
    
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm3
    jae .riemann_use_left
    
    comisd %xmm7, %xmm4
    jb .riemann_use_star
    
    # Use right flux (SR < 0)
    movsd 640(%rsp), %xmm0   # rhoR*uR
    
    movsd 640(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm11, %xmm1
    
    movsd 640(%rsp), %xmm2
    movsd 648(%rsp), %xmm3
    movsd 600(%rsp), %xmm4
    movsd %xmm2, %xmm5
    divsd %xmm4, %xmm5
    mulsd %xmm3, %xmm5
    
    movsd 640(%rsp), %xmm3
    movsd 656(%rsp), %xmm4
    movsd 600(%rsp), %xmm5
    movsd %xmm3, %xmm6
    divsd %xmm5, %xmm6
    mulsd %xmm4, %xmm6
    
    movsd 664(%rsp), %xmm2
    addsd %xmm11, %xmm2
    movsd 640(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    
    jmp .riemann_store_flux
    
.riemann_use_left:
    # Flux already computed above
    jmp .riemann_store_flux
    
.riemann_use_star:
    # For simplicity, use HLL flux
    movsd 512(%rsp), %xmm3  # SL
    movsd 520(%rsp), %xmm4  # SR
    
    # HLL: (SR*FL - SL*FR + SL*SR*(UR-UL)) / (SR - SL)
    # For now, use simple average of left and right
    movsd 568(%rsp), %xmm0
    movsd 640(%rsp), %xmm7
    addsd %xmm7, %xmm0
    mulsd const_0_5(%rip), %xmm0
    
    movsd %xmm1, %xmm7
    movsd 640(%rsp), %xmm14
    movsd 608(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm11, %xmm14
    addsd %xmm14, %xmm7
    mulsd const_0_5(%rip), %xmm7
    movsd %xmm7, %xmm1
    
.riemann_store_flux:
    mov -72(%rbp), %rax
    mov %r13, %rbx
    imul $5, %rbx
    
    movsd %xmm0, (%rax,%rbx,8)      # mass flux
    movsd %xmm1, 8(%rax,%rbx,8)     # x-momentum flux
    movsd %xmm5, 16(%rax,%rbx,8)    # y-momentum flux
    movsd %xmm6, 24(%rax,%rbx,8)    # z-momentum flux
    movsd %xmm2, 32(%rax,%rbx,8)    # energy flux
    
    jmp .riemann_next
    
.riemann_zero_flux:
    mov -72(%rbp), %rax
    mov %r13, %rbx
    imul $5, %rbx
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rax,%rbx,8)
    movsd %xmm0, 8(%rax,%rbx,8)
    movsd %xmm0, 16(%rax,%rbx,8)
    movsd %xmm0, 24(%rax,%rbx,8)
    movsd %xmm0, 32(%rax,%rbx,8)
    
.riemann_next:
    inc %r13
    jmp .riemann_loop
    
.riemann_done:
    
    # ===== Step 4: Viscosity =====
    movsd -64(%rbp), %xmm0  # cvisc
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .viscosity_done
    
    mov $0, %r13
    
.viscosity_loop:
    cmp %r12, %r13
    jg .viscosity_done
    
    # nu = cvisc * max(u_A - u_B, 0)
    mov %r13, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%rsi,%rax,1), %xmm1     # u_A
    
    mov %r13, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%rsi,%rax,1), %xmm2     # u_B
    
    subsd %xmm2, %xmm1
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm1
    
    movsd -64(%rbp), %xmm0
    mulsd %xmm0, %xmm1     # nu
    
    # Add nu * (cons_A - cons_B) to flux[5*r13]
    mov -72(%rbp), %rax
    mov %r13, %rbx
    imul $5, %rbx
    
    # rho_A - rho_B
    mov %r13, %rcx
    sub $1, %rcx
    add $3, %rcx
    imul $56, %rcx
    movsd (%rsi,%rcx,1), %xmm2      # rho_A
    
    mov %r13, %rdx
    add $3, %rdx
    imul $56, %rdx
    movsd (%rsi,%rdx,1), %xmm3      # rho_B
    
    subsd %xmm3, %xmm2
    movsd %xmm1, %xmm4
    mulsd %xmm2, %xmm4
    movsd (%rax,%rbx,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rax,%rbx,8)
    
    inc %r13
    jmp .viscosity_loop
    
.viscosity_done:
    
    # Restore stack and return
    add $2048, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
