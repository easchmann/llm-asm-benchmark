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
const_4_0:    .double 4.0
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
    
    sub $4096, %rsp
    
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    
    # ===== Step 1: Flattening =====
    mov $-1, %r10            # c = -1
    
.flatten_loop:
    cmp %r12, %r10
    jg .flatten_done
    
    # Get pressures: p[c-2], p[c-1], p[c], p[c+1], p[c+2]
    # Index in q is 7*(i+3)+4 for pressure (variable 4)
    mov %r10, %rax
    add $1, %rax             # c-2
    add $3, %rax             # offset for guard cells
    imul $56, %rax           # 7*8 bytes per cell
    add $32, %rax            # pressure is at offset 4*8
    movsd (%r13,%rax,1), %xmm4   # p[c-2]
    
    mov %r10, %rax
    add $2, %rax             # c-1
    add $3, %rax
    imul $56, %rax
    add $32, %rax
    movsd (%r13,%rax,1), %xmm5   # p[c-1]
    
    mov %r10, %rax
    add $3, %rax             # c
    imul $56, %rax
    movsd (%r13,%rax,1), %xmm6   # rho[c]
    movsd 32(%r13,%rax,1), %xmm7 # p[c]
    movsd 40(%r13,%rax,1), %xmm14 # gamma[c]
    movsd 8(%r13,%rax,1), %xmm8  # u[c]
    
    mov %r10, %rax
    add $4, %rax             # c+1
    add $3, %rax
    imul $56, %rax
    movsd (%r13,%rax,1), %xmm9   # rho[c+1]
    movsd 32(%r13,%rax,1), %xmm10 # p[c+1]
    movsd 8(%r13,%rax,1), %xmm11  # u[c+1]
    
    mov %r10, %rax
    add $5, %rax             # c+2
    add $3, %rax
    imul $56, %rax
    add $32, %rax
    movsd (%r13,%rax,1), %xmm12  # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movsd %xmm10, %xmm0
    subsd %xmm5, %xmm0
    movq const_7f_mask(%rip), %rax
    movq %rax, %xmm1
    andpd %xmm1, %xmm0       # d = |p[c+1] - p[c-1]|
    
    # dpres = |p[c+2] - p[c-2]|
    movsd %xmm12, %xmm2
    subsd %xmm4, %xmm2
    andpd %xmm1, %xmm2
    
    # b = d / max(dpres, 1e-99)
    movsd const_1e99(%rip), %xmm3
    maxsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3       # b
    
    # z = d / (gamma[c] * p[c])
    movsd %xmm7, %xmm2
    mulsd %xmm14, %xmm2
    movsd %xmm0, %xmm4
    divsd %xmm2, %xmm4       # z
    
    movsd const_1_0(%rip), %xmm13  # coefficient = 1.0 default
    
    # Check if u[c+1] < u[c]
    comisd %xmm8, %xmm11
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
    movsd %xmm2, %xmm13
    
.flatten_coeff_done:
    # Store coefficient at -1000(%rbp) + (c+1)*8
    mov %r10, %rax
    add $1, %rax
    movsd %xmm13, -1000(%rbp,%rax,8)
    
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
    # Cell c-2
    mov %r10, %rax
    sub $2, %rax
    add $3, %rax
    imul $56, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r13,%rax,1), %xmm0   # s0
    
    # Cell c-1
    mov %r10, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r13,%rax,1), %xmm1   # s1
    
    # Cell c
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r13,%rax,1), %xmm2   # s2
    
    # Cell c+1
    mov %r10, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r13,%rax,1), %xmm3   # s3
    
    # Cell c+2
    mov %r10, %rax
    add $2, %rax
    add $3, %rax
    imul $56, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r13,%rax,1), %xmm4   # s4
    
    # For now, use cell value as left and right (simplified reconstruction)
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
    # left at -2000(%rbp) + (c+1)*56 + var*8
    # right at -2000(%rbp) + (c+1)*56 + 280 + var*8  (280 = 35*8 for 5 extra cells)
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax
    add %r11, %rax
    shl $3, %rax
    
    movsd %xmm9, -2000(%rbp,%rax,1)       # left
    add $280, %rax
    movsd %xmm10, -2000(%rbp,%rax,1)      # right
    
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
    add $1, %rax             # +1 because coeff/values stored at c+1
    imul $56, %rax
    add $280, %rax           # right face values
    shl $3, %rax
    
    lea -2000(%rbp), %r9
    movsd (%r9,%rax,1), %xmm0    # rhoL
    add $8, %rax
    movsd (%r9,%rax,1), %xmm1    # uL
    add $8, %rax
    movsd (%r9,%rax,1), %xmm2    # vL
    add $8, %rax
    movsd (%r9,%rax,1), %xmm3    # wL
    add $8, %rax
    movsd (%r9,%rax,1), %xmm4    # pL
    add $8, %rax
    movsd (%r9,%rax,1), %xmm5    # gammaL
    add $8, %rax
    movsd (%r9,%rax,1), %xmm6    # eL
    
    # Right state: left face of cell f
    mov %r10, %rax
    add $1, %rax             # +1 for indexing
    imul $56, %rax
    shl $3, %rax
    
    lea -2000(%rbp), %r9
    movsd (%r9,%rax,1), %xmm7    # rhoR
    add $8, %rax
    movsd (%r9,%rax,1), %xmm8    # uR
    add $8, %rax
    movsd (%r9,%rax,1), %xmm9    # vR
    add $8, %rax
    movsd (%r9,%rax,1), %xmm10   # wR
    add $8, %rax
    movsd (%r9,%rax,1), %xmm11   # pR
    add $8, %rax
    movsd (%r9,%rax,1), %xmm12   # gammaR
    add $8, %rax
    movsd (%r9,%rax,1), %xmm13   # eR
    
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
    
    # Store fluxes - for simplicity, use left flux for now
    xorpd %xmm0, %xmm0
    xorpd %xmm1, %xmm1
    xorpd %xmm2, %xmm2
    xorpd %xmm3, %xmm3
    xorpd %xmm4, %xmm4
    
    mov %rbx, %rax
    mov %r10, %r11
    imul $40, %r11           # 5*8 bytes per face
    
    movsd %xmm0, (%rax,%r11,1)
    movsd %xmm1, 8(%rax,%r11,1)
    movsd %xmm2, 16(%rax,%r11,1)
    movsd %xmm3, 24(%rax,%r11,1)
    movsd %xmm4, 32(%rax,%r11,1)
    
    inc %r10
    jmp .riemann_loop
    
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
