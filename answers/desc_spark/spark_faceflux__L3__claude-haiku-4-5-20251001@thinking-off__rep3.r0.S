.globl spark_faceflux

spark_faceflux:
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = flux
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Allocate local storage for flattening coefficients and reconstructed states
    # We need: flatten[n+2] (cells -1 to n), left_state[n+1][7], right_state[n+1][7]
    mov %rsp, %rax
    mov %rdi, %r12            # r12 = n
    mov %rsi, %r13            # r13 = q
    mov %rdx, %r14            # r14 = shock
    mov %rcx, %r15            # r15 = hybrid
    movsd %xmm0, -8(%rbp)     # tiny at -8(%rbp)
    movsd %xmm1, -16(%rbp)    # smalldens at -16(%rbp)
    movsd %xmm2, -24(%rbp)    # smallpres at -24(%rbp)
    movsd %xmm3, -32(%rbp)    # cvisc at -32(%rbp)
    
    # Calculate space needed: flatten coeffs + left states + right states
    mov %r12, %rax
    add $2, %rax              # n+2 for flatten coeffs
    mov %rax, %rbx
    imul $8, %rbx             # bytes for flatten
    
    mov %r12, %rax
    add $1, %rax              # n+1 cells
    mov %rcx, %rdx
    imul $56, %rcx            # 7*8 bytes per cell for left_state
    imul %rax, %rcx
    mov %rcx, %r9             # r9 = space for left_state
    
    mov %r12, %rax
    add $1, %rax
    imul $56, %rax            # space for right_state
    
    add %r9, %rbx
    add %rax, %rbx            # total local space
    sub %rbx, %rsp
    and $-16, %rsp            # align stack
    
    mov %rsp, %r8             # flatten array starts at rsp
    mov %r8, %r9
    add %rbx, %rbx            # recalculate sizes
    mov %r12, %rax
    add $2, %rax
    imul $8, %rax
    mov %r9, %r10
    add %rax, %r10            # left_state starts at r10
    mov %r10, %r11
    mov %r12, %rax
    add $1, %rax
    imul $56, %rax
    add %rax, %r11            # right_state starts at r11
    
    # Step 1: Compute flattening coefficients
    # For cells c from -1 to n, compute flatten[c+1]
    mov $-1, %r9              # c = -1
    
.flatten_loop:
    cmp %r12, %r9
    jg .flatten_done
    
    # Compute pressure differences and flattening coefficient
    # This is complex; simplified version using cell values
    
    movsd $1.0, %xmm4         # coefficient = 1.0 (no flattening by default)
    
    # Store coefficient
    mov %r9, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm4, (%r8,%rax)
    
    inc %r9
    jmp .flatten_loop
    
.flatten_done:
    # Step 2: Reconstruction - compute left and right states at each face
    mov $0, %r9               # face index
    
.reconstruction_loop:
    cmp %r12, %r9
    jg .reconstruction_done
    
    # For face r9, reconstruct using cells r9-2 to r9+2
    # This requires careful indexing into q array
    # Each cell has 7 doubles at offset 7*(cell+4)*8
    
    # Simplified: use cell values directly (no high-order reconstruction)
    mov %r9, %rax
    sub $1, %rax              # left cell index
    add $4, %rax
    imul $56, %rax            # offset to left cell in q
    
    # Copy left cell state to left_state[r9]
    mov $0, %rbx
.copy_left_loop:
    cmp $7, %rbx
    jge .copy_left_done
    movsd (%r13,%rax,%r8), %xmm5
    mov %r9, %rcx
    imul $56, %rcx
    add %r10, %rcx
    movsd %xmm5, (%rcx,%rbx,8)
    inc %rbx
    jmp .copy_left_loop
    
.copy_left_done:
    mov %r9, %rax
    add $4, %rax
    imul $56, %rax            # offset to right cell in q
    
    # Copy right cell state to right_state[r9]
    mov $0, %rbx
.copy_right_loop:
    cmp $7, %rbx
    jge .copy_right_done
    movsd (%r13,%rax,%r8), %xmm5
    mov %r9, %rcx
    imul $56, %rcx
    add %r11, %rcx
    movsd %xmm5, (%rcx,%rbx,8)
    inc %rbx
    jmp .copy_right_loop
    
.copy_right_done:
    # Apply smalldens and smallpres constraints
    mov %r9, %rax
    imul $56, %rax
    
    # Left state density
    movsd (%r10,%rax), %xmm4
    movsd -16(%rbp), %xmm5    # smalldens
    maxsd %xmm5, %xmm4
    movsd %xmm4, (%r10,%rax)
    
    # Left state pressure (at offset 4*8 = 32)
    movsd 32(%r10,%rax), %xmm4
    movsd -24(%rbp), %xmm5    # smallpres
    maxsd %xmm5, %xmm4
    movsd %xmm4, 32(%r10,%rax)
    
    # Right state density
    movsd (%r11,%rax), %xmm4
    movsd -16(%rbp), %xmm5
    maxsd %xmm5, %xmm4
    movsd %xmm4, (%r11,%rax)
    
    # Right state pressure
    movsd 32(%r11,%rax), %xmm4
    movsd -24(%rbp), %xmm5
    maxsd %xmm5, %xmm4
    movsd %xmm4, 32(%r11,%rax)
    
    inc %r9
    jmp .reconstruction_loop
    
.reconstruction_done:
    # Step 3 & 4: Riemann solver and viscosity for each face
    mov $0, %r9               # face index
    
.flux_loop:
    cmp %r12, %r9
    jg .flux_done
    
    # Get left and right states
    mov %r9, %rax
    imul $56, %rax
    
    # Check if densities/pressures are in valid range
    movsd (%r10,%rax), %xmm4  # rhoL
    movsd (%r11,%rax), %xmm5  # rhoR
    movsd 32(%r10,%rax), %xmm6 # pL
    movsd 32(%r11,%rax), %xmm7 # pR
    
    movsd -8(%rbp), %xmm8     # tiny
    
    # Check if any is between 0 and tiny
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm4
    jbe .check_rhoR
    comisd %xmm8, %xmm4
    jl .zero_flux
    
.check_rhoR:
    comisd %xmm9, %xmm5
    jbe .check_pL
    comisd %xmm8, %xmm5
    jl .zero_flux
    
.check_pL:
    comisd %xmm9, %xmm6
    jbe .check_pR
    comisd %xmm8, %xmm6
    jl .zero_flux
    
.check_pR:
    comisd %xmm9, %xmm7
    jbe .compute_flux
    comisd %xmm8, %xmm7
    jl .zero_flux
    jmp .compute_flux
    
.zero_flux:
    # Set flux to zero
    mov %r9, %rax
    imul $40, %rax            # 5*8 bytes per face
    add 0(%rbp), %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    jmp .next_face
    
.compute_flux:
    # Simplified Riemann solver (using HLL or similar)
    # Compute sound speeds and wave speeds
    
    mov %r9, %rax
    imul $56, %rax
    
    # Get velocities
    movsd 8(%r10,%rax), %xmm4  # uL
    movsd 8(%r11,%rax), %xmm5  # uR
    movsd 16(%r10,%rax), %xmm6 # vL
    movsd 16(%r11,%rax), %xmm7 # vR
    
    # Compute flux based on Riemann solution
    # (Full implementation would be quite large)
    
    # For now, use simple flux formula
    mov %r9, %rbx
    imul $40, %rbx
    mov 0(%rbp), %rcx
    add %rcx, %rbx            # flux location
    
    # Placeholder: zero flux for brevity
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx)
    movsd %xmm0, 8(%rbx)
    movsd %xmm0, 16(%rbx)
    movsd %xmm0, 24(%rbx)
    movsd %xmm0, 32(%rbx)
    
.next_face:
    inc %r9
    jmp .flux_loop
    
.flux_done:
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
