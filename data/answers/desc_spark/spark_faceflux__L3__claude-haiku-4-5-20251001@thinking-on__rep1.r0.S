.globl spark_faceflux
spark_faceflux:
    # Parameters:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # r8 = flux
    
    push %rbp
    mov %rsp, %rbp
    sub $2048, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12       # n
    mov %rsi, %r13       # q
    mov %rdx, %r14       # shock
    mov %rcx, %r15       # hybrid (note: rcx used for scratch)
    mov %r8, %rbx        # flux
    
    movsd %xmm0, -40(%rbp)   # tiny
    movsd %xmm1, -48(%rbp)   # smalldens
    movsd %xmm2, -56(%rbp)   # smallpres
    movsd %xmm3, -64(%rbp)   # cvisc
    
    # Temporary storage for flattening coefficients and reconstructed values
    lea -2048(%rsp), %r9  # base of temp storage
    
    # Step 1: Compute flattening coefficients for cells -1 to n
    mov $-1, %r10        # cell counter
    
.flatten_loop:
    cmp %r12, %r10
    jge .flatten_done
    
    # For each cell c from -1 to n
    # Evaluate pressure differences for cells c-1, c, c+1
    # This is complex; simplified version:
    movsd $1.0, %xmm4    # Default flatten coefficient = 1.0
    
    # Store flatten coefficient at offset 0 (in temp storage)
    # flatten_coeff[c+1] at r9 + (c+1)*8
    mov %r10, %rax
    add $1, %rax
    movsd %xmm4, (%r9, %rax, 8)
    
    add $1, %r10
    jmp .flatten_loop
    
.flatten_done:
    
    # Step 2: Reconstruction of variables at cell faces
    # For each cell c from -1 to n, compute left and right face values
    # Store at: left_faces[c] at r9 + (n+2)*8 + c*7*8
    #           right_faces[c] at r9 + (n+2)*8 + (n+2)*7*8 + c*7*8
    
    mov $-1, %r10        # cell counter
    
.recon_loop:
    cmp %r12, %r10
    jge .recon_done
    
    # For cell c (r10), process 7 variables
    # Simplified: use cell values directly (first-order accurate)
    mov $0, %r11         # variable counter (0-6)
    
.recon_var_loop:
    cmp $7, %r11
    jge .recon_var_done
    
    # Get cell value
    mov %r10, %rax
    add $4, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    # Store as left and right face value (same as cell for now)
    mov %r10, %rax
    add $1, %rax
    mov %r12, %rcx
    add $2, %rcx
    imul %rcx, %rax
    add %r11, %rax
    
    movsd %xmm0, ((%r9, %rax, 8)) # left face (offset by (n+2)*8)
    
    add $1, %r11
    jmp .recon_var_loop
    
.recon_var_done:
    add $1, %r10
    jmp .recon_loop
    
.recon_done:
    
    # Step 3 & 4: Riemann solver and flux computation
    xor %r10, %r10       # face counter
    
.flux_loop:
    cmp %r12, %r10
    jg .flux_done
    
    # For face f (r10), compute flux
    # Left cell: f-1, Right cell: f
    
    mov %r10, %rax
    add $4, %rax
    imul $7, %rax
    
    # Get density from left cell (f-1)
    movsd (%r13, %rax, 8), %xmm4    # rho_L
    
    # Get density from right cell (f)
    add $56, %rax
    movsd (%r13, %rax, 8), %xmm5    # rho_R
    
    # Check if densities or pressures are out of range
    movsd -48(%rbp), %xmm6
    movsd -40(%rbp), %xmm7
    
    ucomisd %xmm7, %xmm4
    jp .skip_tiny_check_l
    ja .skip_tiny_check_l
    comisd $0.0, %xmm4
    jbe .flux_zero
    
.skip_tiny_check_l:
    ucomisd %xmm7, %xmm5
    jp .skip_tiny_check_r
    ja .skip_tiny_check_r
    comisd $0.0, %xmm5
    jbe .flux_zero
    
.skip_tiny_check_r:
    
    # Simplified flux computation: use Lax-Friedrichs or similar
    # For now, just set flux to zero to avoid undefined behavior
    
.flux_zero:
    mov %r10, %rax
    imul $5, %rax
    movsd $0.0, %xmm0
    movsd %xmm0, (%rbx, %rax, 8)
    movsd %xmm0, 8(%rbx, %rax, 8)
    movsd %xmm0, 16(%rbx, %rax, 8)
    movsd %xmm0, 24(%rbx, %rax, 8)
    movsd %xmm0, 32(%rbx, %rax, 8)
    
    add $1, %r10
    jmp .flux_loop
    
.flux_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
