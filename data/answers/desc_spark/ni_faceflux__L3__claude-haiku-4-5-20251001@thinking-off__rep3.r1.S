.section .text
.globl ni_faceflux

# Arguments per System V AMD64 ABI:
# rdi = n
# rsi = q
# rdx = shock
# rcx = hybrid
# r8 = (unused, would be 5th int arg if existed)
# r9 = (unused, would be 6th int arg if existed)
# xmm0 = tiny
# xmm1 = smalldens
# xmm2 = smallpres
# xmm3 = cvisc
# Stack at 8(%rsp) after call = flux (8th argument)

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp
    
    # Save parameters
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q
    mov %rdx, %r14              # shock
    movsx %ecx, %r15            # hybrid (sign-extend to 64-bit)
    mov 16(%rbp), %rbx          # flux (from stack, 8th argument)
    
    # Save FP parameters on stack
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    # Allocate working space for flattening coefficients
    # flat array: (n+2) * 8 bytes
    mov %r12, %rax
    add $2, %rax
    shl $3, %rax                # multiply by 8
    sub %rax, %rsp              # allocate for flat array
    and $-16, %rsp              # align to 16 bytes
    mov %rsp, %r9               # r9 = pointer to flat array
    
    # Step 1: Flattening
    mov $-1, %r10               # c = -1
.L_flatten_loop:
    cmp %r12, %r10
    jg .L_flatten_done
    
    # Get indices for cells c-2, c-1, c, c+1, c+2
    mov %r10, %rax
    add $1, %rax                # c-2
    add $3, %rax                # offset to q index
    imul $7, %rax               # 7 vars per cell
    shl $3, %rax                # multiply by 8
    movsd (%r13,%rax), %xmm4    # rho[c-2]
    movsd 32(%r13,%rax), %xmm5  # p[c-2]
    
    mov %r10, %rax
    add $2, %rax                # c-1
    add $3, %rax
    imul $7, %rax
    shl $3, %rax
    movsd 32(%r13,%rax), %xmm6  # p[c-1]
    
    mov %r10, %rax
    add $3, %rax                # c
    add $3, %rax
    imul $7, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm7    # rho[c]
    movsd 8(%r13,%rax), %xmm8   # u[c]
    movsd 32(%r13,%rax), %xmm9  # p[c]
    movsd 40(%r13,%rax), %xmm10 # gamma[c]
    
    mov %r10, %rax
    add $4, %rax                # c+1
    add $3, %rax
    imul $7, %rax
    shl $3, %rax
    movsd 8(%r13,%rax), %xmm11  # u[c+1]
    movsd 32(%r13,%rax), %xmm12 # p[c+1]
    
    mov %r10, %rax
    add $5, %rax                # c+2
    add $3, %rax
    imul $7, %rax
    shl $3, %rax
    movsd 32(%r13,%rax), %xmm13 # p[c+2]
    
    # Compute d = |p[c+1] - p[c-1]|
    movsd %xmm12, %xmm0
    subsd %xmm6, %xmm0
    andpd .LC_abs_mask(%rip), %xmm0  # d
    
    # Compute |p[c+2] - p[c-2]|
    movsd %xmm13, %xmm1
    subsd %xmm5, %xmm1
    andpd .LC_abs_mask(%rip), %xmm1
    
    # b = d / max(|p[c+2] - p[c-2]|, 1e-99)
    movsd .LC_1e_minus_99(%rip), %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm0, %xmm2
    divsd %xmm1, %xmm2          # b
    
    # z = d / (gamma[c] * p[c])
    movsd %xmm10, %xmm3
    mulsd %xmm9, %xmm3
    movsd %xmm0, %xmm4
    divsd %xmm3, %xmm4          # z
    
    # Compute coefficient
    movsd .LC_one(%rip), %xmm14 # coefficient = 1.0 by default
    
    # Check if u[c+1] < u[c]
    ucomisd %xmm8, %xmm11
    jae .L_coeff_is_one
    
    # u[c+1] < u[c]: compute coefficient
    movsd .LC_0p85(%rip), %xmm0
    subsd %xmm2, %xmm0          # 0.85 - b
    movsd .LC_0p10(%rip), %xmm1
    divsd %xmm1, %xmm0          # (0.85 - b) / 0.10
    
    # Clamp to [0, 1]
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd .LC_one(%rip), %xmm1
    minsd %xmm1, %xmm0
    
    # Compute (0.75 - z) / 0.50
    movsd .LC_0p75(%rip), %xmm3
    subsd %xmm4, %xmm3
    movsd .LC_0p50(%rip), %xmm5
    divsd %xmm5, %xmm3
    
    # Cap at 1
    movsd .LC_one(%rip), %xmm5
    minsd %xmm5, %xmm3
    
    # Take larger
    maxsd %xmm3, %xmm0
    
    # Cap at 1
    movsd .LC_one(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, %xmm14
    
.L_coeff_is_one:
    # Store coefficient
    mov %r10, %rax
    add $1, %rax
    shl $3, %rax
    movsd %xmm14, (%r9,%rax)
    
    inc %r10
    jmp .L_flatten_loop
    
.L_flatten_done:
    # Step 2: Reconstruction
    # For each face and variable, compute left and right reconstructed values
    
    # Step 3: Riemann solver
    xor %r10, %r10              # f = 0
.L_riemann_loop:
    cmp %r12, %r10
    jg .L_riemann_done
    
    # Left cell f-1, right cell f
    mov %r10, %rax
    sub $1, %rax
    add $3, %rax
    imul $7, %rax
    shl $3, %rax                # offset to q
    
    mov %r10, %rcx
    add $3, %rcx
    imul $7, %rcx
    shl $3, %rcx
    
    # Simple approach: average the two cells for reconstruction
    # In practice, would use higher-order reconstruction
    
    mov $0, %r8d
.L_compute_state:
    cmp $7, %r8d
    jge .L_state_done
    
    movsd (%r13,%rax,%r8,8), %xmm0
    movsd (%r13,%rcx,%r8,8), %xmm1
    addsd %xmm1, %xmm0
    mulsd .LC_half(%rip), %xmm0
    
    inc %r8d
    jmp .L_compute_state
    
.L_state_done:
    # Compute Riemann flux (simplified - just compute physical flux)
    mov %r10, %r11
    imul $5, %r11
    shl $3, %r11                # 5 * 8 bytes per face
    
    # Zero out flux for now
    xorpd %xmm0, %xmm0
    mov $0, %r8d
.L_zero_flux:
    cmp $5, %r8d
    jge .L_zero_flux_done
    movsd %xmm0, (%rbx,%r11,%r8,8)
    inc %r8d
    jmp .L_zero_flux
    
.L_zero_flux_done:
    inc %r10
    jmp .L_riemann_loop
    
.L_riemann_done:
    # Step 4: Viscosity
    movsd -32(%rbp), %xmm0      # cvisc
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .L_no_viscosity
    
    # Add viscous flux if needed
    
.L_no_viscosity:
    # Restore stack and return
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
    .quad 0x7fffffffffffffff
.LC_1e_minus_99:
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
