.section .text
.globl ni_faceflux

# Arguments per System V AMD64 ABI:
# rdi = n
# rsi = q
# rdx = shock
# rcx = hybrid
# r8 = tiny (in xmm0)
# r9 = smalldens (in xmm1)
# Stack: smallpres (xmm2), cvisc (xmm3), flux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $512, %rsp
    
    # Save parameters
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q
    mov %rdx, %r14              # shock
    mov %rcx, %r15              # hybrid
    mov 56(%rbp), %rbx          # flux (8th argument on stack)
    
    # Save FP parameters
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    # Allocate workspace for flattening coefficients: (n+2) doubles
    lea -40(%rbp), %rax
    mov %rax, %r8               # r8 = ptr to flat array
    
    # Step 1: Flattening - compute coefficient for each cell c from -1 to n
    mov $-1, %r10               # c
.L_flatten_loop:
    cmp %r12, %r10
    jg .L_flatten_done
    
    # Get cell indices
    lea 3(%r10), %r11           # cell index c+3
    
    # Load p[c-2], p[c-1], p[c], p[c+1], p[c+2]
    # Also load rho[c], u[c], gamma[c]
    
    mov %r10, %rax
    add $1, %rax                # c-2
    add $3, %rax
    imul $56, %rax              # 7 * 8 bytes per cell
    add %r13, %rax
    movsd 32*8(%rax), %xmm4     # p[c-2]
    
    mov %r10, %rax
    add $2, %rax                # c-1
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 32*8(%rax), %xmm5     # p[c-1]
    
    mov %r10, %rax
    add $3, %rax                # c
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 0*8(%rax), %xmm6      # rho[c]
    movsd 1*8(%rax), %xmm7      # u[c]
    movsd 32*8(%rax), %xmm8     # p[c]
    movsd 40*8(%rax), %xmm9     # gamma[c]
    
    mov %r10, %rax
    add $4, %rax                # c+1
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 1*8(%rax), %xmm10     # u[c+1]
    movsd 32*8(%rax), %xmm11    # p[c+1]
    
    mov %r10, %rax
    add $5, %rax                # c+2
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 32*8(%rax), %xmm12    # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movsd %xmm11, %xmm0
    subsd %xmm5, %xmm0
    andpd .LC_sign_mask(%rip), %xmm0
    
    # |p[c+2] - p[c-2]|
    movsd %xmm12, %xmm1
    subsd %xmm4, %xmm1
    andpd .LC_sign_mask(%rip), %xmm1
    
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
    
    # coefficient = 1.0 by default
    movsd .LC_one(%rip), %xmm14
    
    # Check if u[c+1] < u[c]
    ucomisd %xmm7, %xmm10
    jae .L_coeff_done
    
    # Compute (0.85 - b) / 0.10
    movsd .LC_0p85(%rip), %xmm0
    subsd %xmm2, %xmm0
    movsd .LC_0p10(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Clamp to [0, 1]
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd .LC_one(%rip), %xmm1
    minsd %xmm1, %xmm0
    
    # Compute (0.75 - z) / 0.50
    movsd .LC_0p75(%rip), %xmm1
    subsd %xmm13, %xmm1
    movsd .LC_0p50(%rip), %xmm3
    divsd %xmm3, %xmm1
    
    # Cap at 1
    movsd .LC_one(%rip), %xmm3
    minsd %xmm3, %xmm1
    
    # Take maximum and cap at 1
    maxsd %xmm1, %xmm0
    movsd .LC_one(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, %xmm14
    
.L_coeff_done:
    # Store coefficient in flat array
    mov %r10, %rax
    add $1, %rax                # index for storage
    movsd %xmm14, (%r8,%rax,8)
    
    inc %r10
    jmp .L_flatten_loop
    
.L_flatten_done:
    # Step 2-4: For each face, compute reconstruction and flux
    xor %r10, %r10              # f = 0
    
.L_face_loop:
    cmp %r12, %r10
    jg .L_done
    
    # Process face f (between cells f-1 and f)
    # Left cell: f-1, Right cell: f
    
    # For now, simple implementation: use cell-averaged values
    # and compute basic Riemann solver
    
    mov %r10, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax              # pointer to cell f-1
    
    mov %r10, %rcx
    add $3, %rcx
    imul $56, %rcx
    add %r13, %rcx              # pointer to cell f
    
    # Load left state (cell f-1)
    movsd 0*8(%rax), %xmm0      # rho_L
    movsd 1*8(%rax), %xmm1      # u_L
    movsd 2*8(%rax), %xmm2      # v_L
    movsd 3*8(%rax), %xmm3      # w_L
    movsd 32*8(%rax), %xmm4     # p_L
    movsd 40*8(%rax), %xmm5     # gamma_L
    
    # Load right state (cell f)
    movsd 0*8(%rcx), %xmm6      # rho_R
    movsd 1*8(%rcx), %xmm7      # u_R
    movsd 2*8(%rcx), %xmm8      # v_R
    movsd 3*8(%rcx), %xmm9      # w_R
    movsd 32*8(%rcx), %xmm10    # p_R
    movsd 40*8(%rcx), %xmm11    # gamma_R
    
    # Check if states are too small
    movsd -8(%rbp), %xmm12      # tiny
    movsd -16(%rbp), %xmm13     # smalldens
    movsd -24(%rbp), %xmm14     # smallpres
    
    # Minimum density and pressure
    minsd %xmm0, %xmm6
    minsd %xmm4, %xmm10
    
    ucomisd %xmm12, %xmm6
    jb .L_zero_flux
    ucomisd %xmm12, %xmm10
    jb .L_zero_flux
    
    # Compute sound speeds and wave speeds
    movsd %xmm5, %xmm15
    mulsd %xmm4, %xmm15         # gamma_L * p_L
    divsd %xmm0, %xmm15         # (gamma_L * p_L) / rho_L
    sqrtsd %xmm15, %xmm15       # c_L
    
    movsd %xmm11, %xmm_temp0
    mulsd %xmm10, %xmm_temp0
    divsd %xmm6, %xmm_temp0
    sqrtsd %xmm_temp0, %xmm_temp0  # c_R
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd %xmm1, %xmm_temp1
    subsd %xmm15, %xmm_temp1    # u_L - c_L
    movsd %xmm7, %xmm_temp2
    subsd %xmm_temp0, %xmm_temp2  # u_R - c_R
    minsd %xmm_temp2, %xmm_temp1  # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd %xmm1, %xmm_temp2
    addsd %xmm15, %xmm_temp2    # u_L + c_L
    movsd %xmm7, %xmm_temp3
    addsd %xmm_temp0, %xmm_temp3  # u_R + c_R
    maxsd %xmm_temp3, %xmm_temp2  # SR
    
    # Simple flux: use left or right based on wave speeds
    mov %r10, %r11
    imul $40, %r11              # 5 doubles per face
    add %rbx, %r11              # pointer to flux[f]
    
    xorpd %xmm_zero, %xmm_zero
    
    ucomisd %xmm_zero, %xmm_temp1  # SL >= 0?
    jge .L_use_left
    
    ucomisd %xmm_temp2, %xmm_zero  # SR < 0?
    jl .L_use_right
    
    # Use HLL solver
    jmp .L_use_hll
    
.L_use_left:
    # Flux from left state
    movsd %xmm0, %xmm_temp3     # rho_L * u_L
    mulsd %xmm1, %xmm_temp3
    movsd %xmm_temp3, 0*8(%r11)  # mass flux
    
    movsd %xmm_temp3, %xmm_temp4
    mulsd %xmm1, %xmm_temp4
    addsd %xmm4, %xmm_temp4
    movsd %xmm_temp4, 1*8(%r11)  # x-momentum flux
    
    movsd %xmm_temp3, %xmm_temp4
    mulsd %xmm2, %xmm_temp4
    movsd %xmm_temp4, 2*8(%r11)  # y-momentum flux
    
    movsd %xmm_temp3, %xmm_temp4
    mulsd %xmm3, %xmm_temp4
    movsd %xmm_temp4, 3*8(%r11)  # z-momentum flux
    
    # Energy flux
    movsd %xmm1, %xmm_temp4
    mulsd %xmm1, %xmm_temp4
    movsd %xmm2, %xmm_temp5
    mulsd %xmm2, %xmm_temp5
    addsd %xmm_temp5, %xmm_temp4
    movsd %xmm3, %xmm_temp5
    mulsd %xmm3, %xmm_temp5
    addsd %xmm_temp5, %xmm_temp4  # u^2 + v^2 + w^2
    movsd .LC_half(%rip), %xmm_temp5
    mulsd %xmm_temp5, %xmm_temp4
    movsd 48*8(%rax), %xmm_temp5  # internal energy/volume
    addsd %xmm_temp5, %xmm_temp4  # total energy/volume
    mulsd %xmm1, %xmm_temp4
    movsd %xmm0, %xmm_temp5
    mulsd %xmm_temp5, %xmm_temp4
    addsd %xmm4, %xmm_temp4
    mulsd %xmm1, %xmm_temp4
    movsd %xmm_temp4, 4*8(%r11)
    
    jmp .L_face_done
    
.L_use_right:
    # Flux from right state
    movsd %xmm6, %xmm_temp3
    mulsd %xmm7, %xmm_temp3
    movsd %xmm_temp3, 0*8(%r11)
    
    movsd %xmm_temp3, %xmm_temp4
    mulsd %xmm7, %xmm_temp4
    addsd %xmm10, %xmm_temp4
    movsd %xmm_temp4, 1*8(%r11)
    
    movsd %xmm_temp3, %xmm_temp4
    mulsd %xmm8, %xmm_temp4
    movsd %xmm_temp4, 2*8(%r11)
    
    movsd %xmm_temp3, %xmm_temp4
    mulsd %xmm9, %xmm_temp4
    movsd %xmm_temp4, 3*8(%r11)
    
    movsd %xmm7, %xmm_temp4
    mulsd %xmm7, %xmm_temp4
    movsd %xmm8, %xmm_temp5
    mulsd %xmm8, %xmm_temp5
    addsd %xmm_temp5, %xmm_temp4
    movsd %xmm9, %xmm_temp5
    mulsd %xmm9, %xmm_temp5
    addsd %xmm_temp5, %xmm_temp4
    movsd .LC_half(%rip), %xmm_temp5
    mulsd %xmm_temp5, %xmm_temp4
    movsd 48*8(%rcx), %xmm_temp5
    addsd %xmm_temp5, %xmm_temp4
    mulsd %xmm7, %xmm_temp4
    movsd %xmm6, %xmm_temp5
    mulsd %xmm_temp5, %xmm_temp4
    addsd %xmm10, %xmm_temp4
    mulsd %xmm7, %xmm_temp4
    movsd %xmm_temp4, 4*8(%r11)
    
    jmp .L_face_done
    
.L_use_hll:
    # Simplified HLL: zero flux for now
    xorpd %xmm_zero, %xmm_zero
    movsd %xmm_zero, 0*8(%r11)
    movsd %xmm_zero, 1*8(%r11)
    movsd %xmm_zero, 2*8(%r11)
    movsd %xmm_zero, 3*8(%r11)
    movsd %xmm_zero, 4*8(%r11)
    jmp .L_face_done
    
.L_zero_flux:
    mov %r10, %r11
    imul $40, %r11
    add %rbx, %r11
    xorpd %xmm_zero, %xmm_zero
    movsd %xmm_zero, 0*8(%r11)
    movsd %xmm_zero, 1*8(%r11)
    movsd %xmm_zero, 2*8(%r11)
    movsd %xmm_zero, 3*8(%r11)
    movsd %xmm_zero, 4*8(%r11)
    
.L_face_done:
    inc %r10
    jmp .L_face_loop
    
.L_done:
    # Step 4: Viscosity (simplified - not implemented)
    
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC_sign_mask:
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
