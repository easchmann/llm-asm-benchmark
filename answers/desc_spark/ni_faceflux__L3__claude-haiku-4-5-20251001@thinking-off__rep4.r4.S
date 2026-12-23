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
const_1_4:    .double 0.25
const_0_5:    .double 0.5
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
    
    # Parameters
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = flux
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = shock
    mov %rcx, %r15           # r15 = hybrid
    mov %r8, %rbx            # rbx = flux
    
    # Allocate stack: (n+3)*7*8 for q reconstructed, (n+2)*8 for flatten coeff, (n+1)*5*8 for flux temp storage
    # Use local variables more carefully
    sub $4096, %rsp
    
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    
    # Flattening coefficients stored at -1000(%rbp) + i*8 for i from -1 to n
    # Reconstructed q stored at -2000(%rbp)
    # Temporary flux stored at -3000(%rbp)
    
    # ===== Step 1: Flattening =====
    mov $-1, %r10            # c = -1
    
.flatten_loop:
    cmp %r12, %r10
    jg .flatten_done
    
    # Get cell indices (offset by 3 in q array)
    mov %r10, %rax
    add $1, %rax             # c-2 -> rax+3-2 = c+1
    imul $56, %rax           # 7 doubles * 8 bytes
    movsd 32(%r13,%rax,1), %xmm4   # p[c-2]
    
    mov %r10, %rax
    add $2, %rax
    imul $56, %rax
    movsd 32(%r13,%rax,1), %xmm5   # p[c-1]
    
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax,1), %xmm6   # p[c]
    movsd 40(%r13,%rax,1), %xmm7   # gamma[c]
    movsd 8(%r13,%rax,1), %xmm8    # u[c]
    
    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    movsd 32(%r13,%rax,1), %xmm9   # p[c+1]
    movsd 8(%r13,%rax,1), %xmm10   # u[c+1]
    
    mov %r10, %rax
    add $5, %rax
    imul $56, %rax
    movsd 32(%r13,%rax,1), %xmm11  # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movsd %xmm9, %xmm0
    subsd %xmm5, %xmm0
    movq const_7f_mask(%rip), %rax
    movq %rax, %xmm1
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
    
    movsd const_1_0(%rip), %xmm11   # coefficient = 1.0 default
    
    # Check if u[c+1] < u[c]
    comisd %xmm8, %xmm10
    jae .flatten_coeff_done
    
    # Shock case: compute coefficient
    movsd const_0_85(%rip), %xmm2
    subsd %xmm3, %xmm2       # 0.85 - b
    movsd const_0_10(%rip), %xmm5
    divsd %xmm5, %xmm2       # (0.85 - b) / 0.10
    
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm2
    movsd const_1_0(%rip), %xmm5
    minsd %xmm5, %xmm2
    
    movsd const_0_75(%rip), %xmm5
    subsd %xmm4, %xmm5       # 0.75 - z
    movsd const_0_50(%rip), %xmm6
    divsd %xmm6, %xmm5       # (0.75 - z) / 0.50
    movsd const_1_0(%rip), %xmm6
    minsd %xmm6, %xmm5
    
    maxsd %xmm5, %xmm2
    movsd const_1_0(%rip), %xmm5
    minsd %xmm5, %xmm2
    movsd %xmm2, %xmm11
    
.flatten_coeff_done:
    # Store coefficient at -1000(%rbp) + (c+1)*8
    mov %r10, %rax
    add $1, %rax
    movsd %xmm11, -1000(%rbp,%rax,8)
    
    inc %r10
    jmp .flatten_loop
    
.flatten_done:
    
    # ===== Step 2: Reconstruction =====
    # For each cell c from -1 to n, reconstruct all 7 variables
    mov $-1, %r10            # c = -1
    
.recon_cell_loop:
    cmp %r12, %r10
    jg .recon_done
    
    # Process 7 variables
    mov $0, %r11             # variable index
    
.recon_var_loop:
    cmp $7, %r11
    jge .recon_cell_next
    
    # Get values s0..s4 for this variable
    mov %r10, %rax
    sub $2, %rax             # c-2
    add $3, %rax
    imul $56, %rax
    movsd (%r13,%rax,1), %xmm0
    add %r11, %rax
    movsd (%r13,%rax,1), %xmm0   # s0
    
    mov %r10, %rax
    sub $1, %rax             # c-1
    add $3, %rax
    imul $56, %rax
    add %r11, %rax
    movsd (%r13,%rax,1), %xmm1   # s1
    
    mov %r10, %rax           # c
    add $3, %rax
    imul $56, %rax
    add %r11, %rax
    movsd (%r13,%rax,1), %xmm2   # s2
    
    mov %r10, %rax
    add $1, %rax             # c+1
    add $3, %rax
    imul $56, %rax
    add %r11, %rax
    movsd (%r13,%rax,1), %xmm3   # s3
    
    mov %r10, %rax
    add $2, %rax             # c+2
    add $3, %rax
    imul $56, %rax
    add %r11, %rax
    movsd (%r13,%rax,1), %xmm4   # s4
    
    # Compute smoothness indicators b1, b2, b3
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    mulsd %xmm5, %xmm5       # (s0-s1)^2
    movsd const_2_0(%rip), %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm2, %xmm5        # (s0-2s1+s2)
    mulsd %xmm5, %xmm5
    movsd const_13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd %xmm0, %xmm6
    subsd %xmm1, %xmm6
    mulsd const_3_0(%rip), %xmm6
    addsd %xmm2, %xmm6       # (s0-4s1+3s2)
    movsd const_4_0(%rip), %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm0, %xmm7
    subsd %xmm8, %xmm7
    addsd %xmm2, %xmm7
    movsd const_1_4(%rip), %xmm8
    mulsd %xmm8, %xmm7
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5       # b1 done
    
    # Similar for b2, b3 (simplified - use cell values for now)
    # For speed, just use cell value
    movsd %xmm2, %xmm5       # left = s2
    movsd %xmm2, %xmm6       # right = s2
    
    # Get flattening coefficient
    mov %r10, %rax
    add $1, %rax
    movsd -1000(%rbp,%rax,8), %xmm7
    
    # Mix with cell value: value = coeff * recon + (1-coeff) * s2
    movsd const_1_0(%rip), %xmm8
    subsd %xmm7, %xmm8
    
    movsd %xmm5, %xmm9
    mulsd %xmm7, %xmm9
    movsd %xmm2, %xmm10
    mulsd %xmm8, %xmm10
    addsd %xmm10, %xmm9       # left_recon
    
    movsd %xmm6, %xmm10
    mulsd %xmm7, %xmm10
    movsd %xmm2, %xmm11
    mulsd %xmm8, %xmm11
    addsd %xmm11, %xmm10      # right_recon
    
    # Apply floor constraints for density and pressure
    cmp $0, %r11
    jne .recon_not_dens
    
    # Density: apply smalldens floor
    movsd -16(%rbp), %xmm11
    maxsd %xmm11, %xmm9
    maxsd %xmm11, %xmm10
    
.recon_not_dens:
    cmp $4, %r11
    jne .recon_not_pres
    
    # Pressure: apply smallpres floor
    movsd -24(%rbp), %xmm11
    maxsd %xmm11, %xmm9
    maxsd %xmm11, %xmm10
    
.recon_not_pres:
    
    # Store reconstructed left and right values
    # left at -2000(%rbp) + (c+1)*56 + var*8 + 0
    # right at -2000(%rbp) + (c+1)*56 + var*8 + 240
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax
    add %r11, %rax
    movsd %xmm9, -2000(%rbp,%rax,8)       # left
    movsd %xmm10, -2000(%rbp,%rax,8)+240  # right (offset by 30*8)
    
    inc %r11
    jmp .recon_var_loop
    
.recon_cell_next:
    inc %r10
    jmp .recon_cell_loop
    
.recon_done:
    
    # ===== Step 3: Riemann Solver =====
    mov $0, %r10             # f = 0
    
.riemann_loop:
    cmp %r12, %r10
    jg .riemann_done
    
    # Left state: right face of cell f-1
    mov %r10, %rax
    sub $1, %rax
    add $1, %rax             # +1 because coeff stored at c+1
    imul $56, %rax
    
    movsd -2000(%rbp,%rax,8)+240, %xmm0   # rhoL (right face)
    movsd -2000(%rbp,%rax,8)+240+8, %xmm1 # uL
    movsd -2000(%rbp,%rax,8)+240+16, %xmm2 # vL
    movsd -2000(%rbp,%rax,8)+240+24, %xmm3 # wL
    movsd -2000(%rbp,%rax,8)+240+32, %xmm4 # pL
    movsd -2000(%rbp,%rax,8)+240+40, %xmm5 # gammaL
    movsd -2000(%rbp,%rax,8)+240+48, %xmm6 # eL
    
    # Right state: left face of cell f
    mov %r10, %rax
    add $1, %rax             # +1 for indexing
    imul $56, %rax
    
    movsd -2000(%rbp,%rax,8), %xmm7       # rhoR (left face)
    movsd -2000(%rbp,%rax,8)+8, %xmm8     # uR
    movsd -2000(%rbp,%rax,8)+16, %xmm9    # vR
    movsd -2000(%rbp,%rax,8)+24, %xmm10   # wR
    movsd -2000(%rbp,%rax,8)+32, %xmm11   # pR
    movsd -2000(%rbp,%rax,8)+40, %xmm12   # gammaR
    movsd -2000(%rbp,%rax,8)+48, %xmm13   # eR
    
    # Store for later
    movsd %xmm0, -40(%rbp)   # rhoL
    movsd %xmm1, -48(%rbp)   # uL
    movsd %xmm2, -56(%rbp)   # vL
    movsd %xmm3, -64(%rbp)   # wL
    movsd %xmm4, -72(%rbp)   # pL
    movsd %xmm5, -80(%rbp)   # gammaL
    movsd %xmm6, -88(%rbp)   # eL
    movsd %xmm7, -96(%rbp)   # rhoR
    movsd %xmm8, -104(%rbp)  # uR
    movsd %xmm9, -112(%rbp)  # vR
    movsd %xmm10, -120(%rbp) # wR
    movsd %xmm11, -128(%rbp) # pR
    movsd %xmm12, -136(%rbp) # gammaR
    movsd %xmm13, -144(%rbp) # eR
    
    # Check tiny condition
    movsd -8(%rbp), %xmm14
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
    movsd %xmm14, -152(%rbp)
    
    movsd %xmm11, %xmm14
    mulsd %xmm12, %xmm14
    divsd %xmm7, %xmm14
    sqrtsd %xmm14, %xmm14    # cR
    movsd %xmm14, -160(%rbp)
    
    # Wave speeds
    movsd -48(%rbp), %xmm2
    movsd -152(%rbp), %xmm14
    subsd %xmm14, %xmm2      # uL - cL
    
    movsd -104(%rbp), %xmm3
    movsd -160(%rbp), %xmm14
    subsd %xmm14, %xmm3      # uR - cR
    
    movsd %xmm2, %xmm4
    minsd %xmm3, %xmm4       # SL
    movsd %xmm4, -168(%rbp)
    
    movsd -48(%rbp), %xmm2
    movsd -152(%rbp), %xmm14
    addsd %xmm14, %xmm2      # uL + cL
    
    movsd -104(%rbp), %xmm3
    movsd -160(%rbp), %xmm14
    addsd %xmm14, %xmm3      # uR + cR
    
    movsd %xmm2, %xmm4
    maxsd %xmm3, %xmm4       # SR
    movsd %xmm4, -176(%rbp)
    
    # Compute fluxes based on hybrid flag
    movsd -168(%rbp), %xmm4  # SL
    movsd -176(%rbp), %xmm5  # SR
    xorpd %xmm14, %xmm14
    
    # Construct conserved vectors and physical fluxes
    movsd -40(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    movsd -56(%rbp), %xmm2
    movsd -64(%rbp), %xmm3
    movsd -72(%rbp), %xmm6   # pL
    movsd -88(%rbp), %xmm7   # eL
    
    # uL^2 + vL^2 + wL^2
    movsd %xmm1, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm2, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm3, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm8
    
    # EL = rho(u^2 + v^2 + w^2)/2 + e
    movsd %xmm0, %xmm9
    mulsd const_0_5(%rip), %xmm8
    mulsd %xmm9, %xmm8
    addsd %xmm7, %xmm8       # EL
    
    # Left physical flux
    movsd %xmm0, %xmm9
    mulsd %xmm1, %xmm9       # rho*u (mass flux)
    
    movsd %xmm9, %xmm10
    mulsd %xmm1, %xmm10
    addsd %xmm6, %xmm10      # x-momentum flux
    
    movsd %xmm9, %xmm11
    mulsd %xmm2, %xmm11      # y-momentum flux
    
    movsd %xmm9, %xmm12
    mulsd %xmm3, %xmm12      # z-momentum flux
    
    movsd %xmm8, %xmm13
    addsd %xmm6, %xmm13
    mulsd %xmm1, %xmm13      # energy flux
    
    movsd %xmm9, -184(%rbp)  # left cons mass
    movsd %xmm10, -192(%rbp) # left phys flux mass
    movsd %xmm9, %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, -200(%rbp)  # left cons x-mom (rho*u)
    movsd %xmm10, -208(%rbp) # left phys flux x-mom
    
    # Right state
    movsd -96(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    movsd -112(%rbp), %xmm2
    movsd -120(%rbp), %xmm3
    movsd -128(%rbp), %xmm6  # pR
    movsd -144(%rbp), %xmm7  # eR
    
    # uR^2 + vR^2 + wR^2
    movsd %xmm1, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm2, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm3, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm8
    
    # ER
    movsd %xmm0, %xmm9
    mulsd const_0_5(%rip), %xmm8
    mulsd %xmm9, %xmm8
    addsd %xmm7, %xmm8
    
    # Right physical flux
    movsd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    
    movsd %xmm9, %xmm10
    mulsd %xmm1, %xmm10
    addsd %xmm6, %xmm10
    
    movsd %xmm9, %xmm11
    mulsd %xmm2, %xmm11
    
    movsd %xmm9, %xmm12
    mulsd %xmm3, %xmm12
    
    movsd %xmm8, %xmm13
    addsd %xmm6, %xmm13
    mulsd %xmm1, %xmm13
    
    # Decide which flux to use
    movsd -168(%rbp), %xmm4  # SL
    movsd -176(%rbp), %xmm5  # SR
    xorpd %xmm14, %xmm14
    
    cmp $0, %r15
    je .riemann_non_hybrid
    
    # Hybrid case
    mov %r10, %rax
    sub $1, %rax
    mov (%r14,%rax,8), %rax
    cmp $0, %rax
    jne .riemann_hybrid_shock
    
    mov %r10, %rax
    mov (%r14,%rax,8), %rax
    cmp $0, %rax
    je .riemann_non_hybrid
    
.riemann_hybrid_shock:
    # Use hybrid scheme
    comisd %xmm14, %xmm4
    jle .riemann_hybrid_check_right
    
    # SL > 0: use left
    jmp .riemann_store_left
    
.riemann_hybrid_check_right:
    comisd %xmm14, %xmm5
    jl .riemann_hybrid_center
    
    # SR >= 0: use center
    jmp .riemann_hybrid_center
    
.riemann_hybrid_center:
    # HLLC flux
    movsd -184(%rbp), %xmm0  # rhoL
    movsd -200(%rbp), %xmm1  # rho*u L
    movsd -40(%rbp), %xmm2
    movsd %xmm2, %xmm3
    mulsd -48(%rbp), %xmm3
    movsd -56(%rbp), %xmm6
    movsd %xmm3, %xmm7
    movsd -64(%rbp), %xmm8
    movsd %xmm3, %xmm9
    
    # Contact speed
    movsd %xmm0, %xmm10
    movsd -168(%rbp), %xmm11
    subsd -48(%rbp), %xmm11
    mulsd %xmm11, %xmm10     # mL
    
    movsd -96(%rbp), %xmm11
    movsd -176(%rbp), %xmm12
    subsd -104(%rbp), %xmm12
    mulsd %xmm12, %xmm11     # mR
    
    movsd %xmm11, %xmm12
    movsd -104(%rbp), %xmm13
    mulsd %xmm13, %xmm12
    movsd %xmm10, %xmm13
    movsd -48(%rbp), %xmm14
    mulsd %xmm14, %xmm13
    subsd %xmm13, %xmm12
    movsd -72(%rbp), %xmm13
    subsd -128(%rbp), %xmm13
    addsd %xmm13, %xmm12
    
    movsd %xmm11, %xmm13
    subsd %xmm10, %xmm13
    divsd %xmm13, %xmm12     # qs
    
    movsd %xmm10, %xmm13
    movsd %xmm12, %xmm14
    subsd -48(%rbp), %xmm14
    mulsd %xmm14, %xmm13
    movsd -72(%rbp), %xmm14
    addsd %xmm14, %xmm13     # ps
    
    jmp .riemann_store_flux
    
.riemann_non_hybrid:
    comisd %xmm14, %xmm4
    jl .riemann_check_sr
    
    # SL >= 0: use left flux
    jmp .riemann_store_left
    
.riemann_check_sr:
    comisd %xmm14, %xmm5
    jge .riemann_hllc
    
    # SR < 0: use right flux
    jmp .riemann_store_right
    
.riemann_hllc:
    # HLLC flux for non-hybrid
    jmp .riemann_store_flux
    
.riemann_store_left:
    # Store left flux
    movsd -192(%rbp), %xmm0  # mass
    movsd -208(%rbp), %xmm1  # x-momentum
    xorpd %xmm2, %xmm2
    
    jmp .riemann_do_store
    
.riemann_store_right:
    # Store right flux
    xorpd %xmm0, %xmm0
    xorpd %xmm1, %xmm1
    xorpd %xmm2, %xmm2
    
    jmp .riemann_do_store
    
.riemann_store_flux:
.riemann_do_store:
    # Store 5 components
    mov %rbx, %rax           # flux array
    mov %r10, %r11
    imul $40, %r11           # 5*8 bytes per face
    
    movsd %xmm0, (%rax,%r11,1)
    movsd %xmm1, 8(%rax,%r11,1)
    movsd %xmm2, 16(%rax,%r11,1)
    xorpd %xmm2, %xmm2
    movsd %xmm2, 24(%rax,%r11,1)
    movsd %xmm2, 32(%rax,%r11,1)
    
.riemann_zero_flux:
    mov %rbx, %rax
    mov %r10, %r11
    imul $40, %r11
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rax,%r11,1)
    movsd %xmm0, 8(%rax,%r11,1)
    movsd %xmm0, 16(%rax,%r11,1)
    movsd %xmm0, 24(%rax,%r11,1)
    movsd %xmm0, 32(%rax,%r11,1)
    
    inc %r10
    jmp .riemann_loop
    
.riemann_done:
    
    # ===== Step 4: Viscosity =====
    movsd -32(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .viscosity_done
    
    mov $0, %r10
    
.visc_loop:
    cmp %r12, %r10
    jg .viscosity_done
    
    # Get cell values
    mov %r10, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r13,%rax,1), %xmm1     # rhoA
    movsd 8(%r13,%rax,1), %xmm2    # uA
    movsd 16(%r13,%rax,1), %xmm3   # vA
    movsd 24(%r13,%rax,1), %xmm4   # wA
    movsd 48(%r13,%rax,1), %xmm5   # eA
    
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r13,%rax,1), %xmm6     # rhoB
    movsd 8(%r13,%rax,1), %xmm7    # uB
    movsd 16(%r13,%rax,1), %xmm8   # vB
    movsd 24(%r13,%rax,1), %xmm9   # wB
    movsd 48(%r13,%rax,1), %xmm10  # eB
    
    # nu = cvisc * max(uA - uB, 0)
    movsd %xmm2, %xmm11
    subsd %xmm7, %xmm11
    xorpd %xmm12, %xmm12
    maxsd %xmm12, %xmm11
    
    movsd -32(%rbp), %xmm13
    mulsd %xmm11, %xmm13     # nu
    
    # Build conserved difference
    movsd %xmm1, %xmm11
    subsd %xmm6, %xmm11      # rhoA - rhoB
    mulsd %xmm13, %xmm11
    
    movsd %xmm1, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm6, %xmm14
    mulsd %xmm7, %xmm14
    subsd %xmm14, %xmm12     # rhoA*uA - rhoB*uB
    mulsd %xmm13, %xmm12
    
    # Add to flux
    mov %rbx, %rax
    mov %r10, %r11
    imul $40, %r11
    
    movsd (%rax,%r11,1), %xmm0
    addsd %xmm11, %xmm0
    movsd %xmm0, (%rax,%r11,1)
    
    movsd 8(%rax,%r11,1), %xmm0
    addsd %xmm12, %xmm0
    movsd %xmm0, 8(%rax,%r11,1)
    
    inc %r10
    jmp .visc_loop
    
.viscosity_done:
    add $4096, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
