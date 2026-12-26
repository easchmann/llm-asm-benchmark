.globl spark_faceflux
.type spark_faceflux, @function

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Allocate stack space: 
    # flat: (n+2)*8 bytes at offset 0
    # left: (n+2)*7*8 bytes at offset flat_end
    # right: (n+2)*7*8 bytes at offset left_end
    # temps: remaining space
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q
    mov %rdx, %r14              # shock
    mov %rcx, %r15              # hybrid
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    mov %r8, %rbx               # flux
    
    # Calculate stack space needed
    mov %r12, %rax
    add $2, %rax                # n+2
    mov $56, %rcx               # 7*8
    imul %rcx, %rax             # (n+2)*7*8
    mov %rax, %r10              # space for one state array
    mov %rax, %r11
    add %r10, %r11              # space for two state arrays
    add $16, %r11               # space for flat array (padded) + temps
    
    sub %r11, %rsp
    mov %rsp, -40(%rbp)         # save stack base
    
    # Offsets:
    # flat buffer: rsp + 0
    # left states: rsp + (n+2)*8
    # right states: rsp + (n+2)*8 + (n+2)*7*8
    mov %r12, %rax
    add $2, %rax
    mov $8, %rcx
    imul %rcx, %rax
    mov %rax, -48(%rbp)         # left_offset
    mov %rax, %rcx
    add %r10, %rcx
    mov %rcx, -56(%rbp)         # right_offset
    
    # =====================================================
    # Step 1: Compute flattening coefficients
    # =====================================================
    mov $-1, %r10               # c = -1
.L_flatten_loop:
    cmp %r12, %r10
    jg .L_flatten_done
    
    # Initialize m = 1.0
    movq $0x3ff0000000000000, %rax
    movq %rax, %xmm0
    
    mov $-1, %r11               # j offset: -1, 0, 1
.L_flatten_j_loop:
    cmp $2, %r11
    jge .L_flatten_j_done
    
    mov %r10, %rcx
    add %r11, %rcx              # j = c + r11
    
    # Check bounds: -4 <= j <= n+3
    cmp $-4, %rcx
    jl .L_flatten_j_next
    mov %r12, %rax
    add $3, %rax
    cmp %rax, %rcx
    jg .L_flatten_j_next
    
    # Compute d1 = |p[j+1] - p[j-1]|
    # p is at index 4 (5th component)
    mov %rcx, %rax
    sub $1, %rax
    add $4, %rax                # cell index for j-1
    mov $7, %rdx
    imul $8, %rdx
    movsd 40(%r13,%rax,8), %xmm1    # p[j-1]
    
    mov %rcx, %rax
    add $1, %rax
    add $4, %rax                # cell index for j+1
    movsd 40(%r13,%rax,8), %xmm2    # p[j+1]
    
    subsd %xmm1, %xmm2
    movq %xmm2, %rax
    mov $0x7fffffffffffffff, %rcx
    and %rcx, %rax              # abs
    movq %rax, %xmm2            # d1 in xmm2
    
    # Compute d2 = |p[j+2] - p[j-2]|
    mov %r10, %rax
    add %r11, %rax
    sub $2, %rax
    add $4, %rax                # cell index for j-2
    cmp $-4, %rax
    jl .L_compute_d2_skip
    mov %r12, %rcx
    add $3, %rcx
    cmp %rax, %rcx
    jl .L_compute_d2_skip
    
    movsd 40(%r13,%rax,8), %xmm3    # p[j-2]
    
    mov %r10, %rax
    add %r11, %rax
    add $2, %rax
    add $4, %rax                # cell index for j+2
    cmp $-4, %rax
    jl .L_compute_d2_skip
    mov %r12, %rcx
    add $3, %rcx
    cmp %rax, %rcx
    jl .L_compute_d2_skip
    
    movsd 40(%r13,%rax,8), %xmm4    # p[j+2]
    subsd %xmm3, %xmm4
    movq %xmm4, %rax
    mov $0x7fffffffffffffff, %rcx
    and %rcx, %rax
    movq %rax, %xmm4            # d2
    jmp .L_compute_d2_end
    
.L_compute_d2_skip:
    movq $0x3cb0000000000000, %rax   # 1e-99
    movq %rax, %xmm4
    
.L_compute_d2_end:
    # beta = d1 / max(d2, 1e-99)
    movq $0x3cb0000000000000, %rax
    movq %rax, %xmm5
    maxsd %xmm5, %xmm4
    movsd %xmm2, %xmm5
    divsd %xmm4, %xmm5         # beta in xmm5
    
    # z = d1 / (gamma[j] * p[j])
    mov %r10, %rax
    add %r11, %rax
    add $4, %rax                # cell index for j
    movsd 40(%r13,%rax,8), %xmm6    # p[j]
    movsd 48(%r13,%rax,8), %xmm7    # gamma[j]
    mulsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    divsd %xmm6, %xmm7         # z in xmm7
    
    # Compute g = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
    movq $0x3fab4ccccccccccd, %rcx   # 0.85
    movq %rcx, %xmm6
    subsd %xmm5, %xmm6         # 0.85 - beta
    
    movq $0x3fa0000000000000, %rcx   # 0.1 = 0.85 - 0.75
    movq %rcx, %xmm3
    divsd %xmm3, %xmm6         # (0.85 - beta) / 0.1
    
    movq $0, %rcx
    movq %rcx, %xmm3            # 0.0
    maxsd %xmm3, %xmm6
    
    movq $0x3ff0000000000000, %rcx   # 1.0
    movq %rcx, %xmm3
    minsd %xmm3, %xmm6         # g in xmm6
    
    # Check if u[j+1] < u[j-1]
    mov %r10, %rax
    add %r11, %rax
    sub $1, %rax
    add $4, %rax
    movsd 8(%r13,%rax,8), %xmm3     # u[j-1]
    
    mov %r10, %rax
    add %r11, %rax
    add $1, %rax
    add $4, %rax
    movsd 8(%r13,%rax,8), %xmm4     # u[j+1]
    
    cmpsd $2, %xmm4, %xmm3      # xmm3 = u[j+1] < u[j-1]
    movq %xmm3, %rax
    test $0x8000000000000000, %rax
    jz .L_skip_g_update
    
    # g = max(g, min(1, (0.75 - z) / (0.75 - 0.25)))
    movq $0x3fe8000000000000, %rax   # 0.75
    movq %rax, %xmm3
    subsd %xmm7, %xmm3         # 0.75 - z
    
    movq $0x3fa0000000000000, %rax   # 0.5 = 0.75 - 0.25
    movq %rax, %xmm4
    divsd %xmm4, %xmm3
    
    movq $0, %rax
    movq %rax, %xmm4            # 0.0
    maxsd %xmm4, %xmm3
    
    movq $0x3ff0000000000000, %rax   # 1.0
    movq %rax, %xmm4
    minsd %xmm4, %xmm3
    
    maxsd %xmm3, %xmm6
    jmp .L_skip_g_update_end
    
.L_skip_g_update:
    movq $0x3ff0000000000000, %rax
    movq %rax, %xmm6
    
.L_skip_g_update_end:
    # m = min(m, g)
    minsd %xmm6, %xmm0
    
.L_flatten_j_next:
    add $1, %r11
    jmp .L_flatten_j_loop
    
.L_flatten_j_done:
    # Store m in flat array at index c+1
    mov %rsp, %rax
    mov %r10, %rcx
    add $1, %rcx
    movsd %xmm0, (%rax,%rcx,8)
    
    add $1, %r10
    jmp .L_flatten_loop
    
.L_flatten_done:
    # =====================================================
    # Step 2: Compute face states using WENO
    # =====================================================
    mov $-1, %r10               # c
.L_face_loop:
    cmp %r12, %r10
    jg .L_face_done
    
    mov $0, %r11                # k (component 0-6)
.L_face_k_loop:
    cmp $7, %r11
    jge .L_face_c_next
    
    # Get 5 stencil points s0..s4
    mov %r10, %r9
    sub $2, %r9                 # start at cell c-2
    add $4, %r9                 # convert to array index
    
    mov $0, %rcx                # stencil index
.L_read_stencil:
    cmp $5, %rcx
    jge .L_stencil_done
    
    mov %r9, %rax
    add %rcx, %rax              # array index
    mov $56, %rdx               # 7*8
    imul %rdx, %rax
    add %r11, %rax
    mov $8, %rdx
    imul %rdx, %rax
    
    movsd (%r13,%rax), %xmm0
    
    mov -40(%rbp), %rax
    mov %rsp, %rax
    add $0x1800, %rax           # temp space
    mov %rcx, %rdx
    movsd %xmm0, (%rax,%rdx,8)
    
    add $1, %rcx
    jmp .L_read_stencil
    
.L_stencil_done:
    # Load stencil values
    mov %rsp, %rax
    add $0x1800, %rax
    
    movsd (%rax), %xmm0         # s0
    movsd 8(%rax), %xmm1        # s1
    movsd 16(%rax), %xmm2       # s2
    movsd 24(%rax), %xmm3       # s3
    movsd 32(%rax), %xmm4       # s4
    
    # For now, use simple centered scheme with flattening
    # r = s2, l = s2, then apply flattening
    movsd %xmm2, %xmm5          # right = s2
    movsd %xmm2, %xmm6          # left = s2
    
    # Get flattening coefficient
    mov %rsp, %rax
    mov %r10, %rcx
    add $1, %rcx
    movsd (%rax,%rcx,8), %xmm7  # flat[c+1]
    
    # No flattening applied for now (simplified)
    
    # Apply density and pressure limits
    cmp $0, %r11                # if component is density (0)
    jne .L_not_density
    
    movsd -16(%rbp), %xmm3      # smalldens
    maxsd %xmm3, %xmm5
    maxsd %xmm3, %xmm6
    
.L_not_density:
    cmp $4, %r11                # if component is pressure (4)
    jne .L_not_pressure
    
    movsd -24(%rbp), %xmm3      # smallpres
    maxsd %xmm3, %xmm5
    maxsd %xmm3, %xmm6
    
.L_not_pressure:
    # Store left state
    mov -48(%rbp), %rax
    mov %rsp, %rax
    add %rax, -48(%rbp)
    mov %rsp, %rax
    add -48(%rbp), %rax
    mov %r10, %rcx
    add $1, %rcx
    imul $56, %rcx
    add %rcx, %rax
    add %r11, %rax
    movsd %xmm6, (%rax)
    
    # Store right state
    mov -56(%rbp), %rax
    mov %rsp, %rax
    add %rax, -56(%rbp)
    mov %rsp, %rax
    add -56(%rbp), %rax
    mov %r10, %rcx
    add $1, %rcx
    imul $56, %rcx
    add %rcx, %rax
    add %r11, %rax
    movsd %xmm5, (%rax)
    
    add $1, %r11
    jmp .L_face_k_loop
    
.L_face_c_next:
    add $1, %r10
    jmp .L_face_loop
    
.L_face_done:
    # =====================================================
    # Step 3 & 4: Riemann solver and artificial viscosity
    # =====================================================
    mov $0, %r10                # face f
.L_flux_loop:
    cmp %r12, %r10
    jg .L_flux_done
    
    # L = right[f-1], R = left[f]
    # For now, set flux to zero (simplified)
    mov $0, %r11                # component
.L_flux_comp:
    cmp $5, %r11
    jge .L_flux_next
    
    movq $0, %rax
    movq %rax, %xmm0
    
    mov %rbx, %rax
    mov %r10, %rcx
    imul $5, %rcx
    add %r11, %rcx
    movsd %xmm0, (%rax,%rcx,8)
    
    add $1, %r11
    jmp .L_flux_comp
    
.L_flux_next:
    add $1, %r10
    jmp .L_flux_loop
    
.L_flux_done:
    # =====================================================
    # Cleanup
    # =====================================================
    mov -40(%rbp), %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size spark_faceflux, .-spark_faceflux
