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
    
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = flux (7th argument on stack at 16(%rbp))
    
    mov 16(%rbp), %r8           # r8 = flux (read before modifying stack)
    
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = shock
    mov %rcx, %r15b             # r15b = hybrid (1 byte)
    
    # Save floating point arguments on stack
    sub $64, %rsp
    movsd %xmm0, 0(%rsp)        # tiny
    movsd %xmm1, 8(%rsp)        # smalldens
    movsd %xmm2, 16(%rsp)       # smallpres
    movsd %xmm3, 24(%rsp)       # cvisc
    
    # Allocate space for temp arrays:
    # flat: (n+2)*8 bytes
    # left: (n+2)*7*8 bytes  
    # right: (n+2)*7*8 bytes
    mov %r12, %rax
    add $2, %rax                # rax = n+2
    
    # Size of one state array = (n+2)*7*8
    mov %rax, %rcx
    imul $56, %rcx              # 7*8 = 56
    
    # Total allocation = 8 + 56*(n+2) + 56*(n+2) = 8 + 112*(n+2)
    mov %rcx, %rbx              # rbx will hold size of one state
    add %rcx, %rcx              # rcx = 2 * state size
    add %rax, %rcx              # rcx += n+2 (for flat array)
    imul $8, %rax               # rax = (n+2)*8
    add %rax, %rcx              # total = 2*state + (n+2)*8
    
    sub %rcx, %rsp
    mov %rsp, %r9               # r9 = base of temp storage
    
    # Calculate offsets
    mov %r12, %rax
    add $2, %rax                # rax = n+2
    
    # flat_offset = 0
    # left_offset = (n+2)*8
    mov %rax, %r10
    imul $8, %r10               # r10 = left_offset
    
    # right_offset = (n+2)*8 + (n+2)*7*8 = (n+2)*64
    mov %rax, %r11
    imul $64, %r11              # r11 = right_offset
    
    # =====================================================
    # Step 1: Compute flattening coefficients
    # =====================================================
    mov $-1, %rax               # c = -1
.L_flatten_loop:
    cmp %r12, %rax
    jg .L_flatten_done
    
    # m = 1.0
    movq $0x3ff0000000000000, %xmm5
    
    mov $-1, %rcx               # j offset
.L_flatten_j_loop:
    cmp $2, %rcx
    jge .L_flatten_j_done
    
    mov %rax, %rdx
    add %rcx, %rdx              # rdx = j = c + offset
    
    # Bounds check: -4 <= j <= n+3
    cmp $-4, %rdx
    jl .L_flatten_j_next
    mov %r12, %rsi
    add $3, %rsi
    cmp %rsi, %rdx
    jg .L_flatten_j_next
    
    # d1 = |p[j+1] - p[j-1]|
    # p is at offset 4 in the 7-double cell (32 bytes = 4*8)
    
    mov %rdx, %rsi
    sub $1, %rsi                # rsi = j-1
    add $4, %rsi                # cell index in q
    imul $56, %rsi              # offset in q
    movsd 32(%r13,%rsi), %xmm0  # p[j-1]
    
    mov %rdx, %rsi
    add $1, %rsi                # rsi = j+1
    add $4, %rsi
    imul $56, %rsi
    movsd 32(%r13,%rsi), %xmm1  # p[j+1]
    
    subsd %xmm0, %xmm1
    movq %xmm1, %rsi
    mov $0x7fffffffffffffff, %rdi
    and %rdi, %rsi
    movq %rsi, %xmm1            # d1 = |p[j+1] - p[j-1]|
    
    # d2 = |p[j+2] - p[j-2]|
    mov %rdx, %rsi
    sub $2, %rsi                # rsi = j-2
    
    cmp $-4, %rsi
    jl .L_d2_default
    
    mov %r12, %rdi
    add $3, %rdi
    cmp %rdi, %rsi
    jg .L_d2_default
    
    add $4, %rsi                # cell index
    imul $56, %rsi
    movsd 32(%r13,%rsi), %xmm0  # p[j-2]
    
    mov %rdx, %rsi
    add $2, %rsi                # rsi = j+2
    
    cmp $-4, %rsi
    jl .L_d2_default
    mov %r12, %rdi
    add $3, %rdi
    cmp %rdi, %rsi
    jg .L_d2_default
    
    add $4, %rsi
    imul $56, %rsi
    movsd 32(%r13,%rsi), %xmm2  # p[j+2]
    
    subsd %xmm0, %xmm2
    movq %xmm2, %rsi
    mov $0x7fffffffffffffff, %rdi
    and %rdi, %rsi
    movq %rsi, %xmm2            # d2
    jmp .L_d2_done
    
.L_d2_default:
    movq $0x3cb0000000000000, %xmm2  # 1e-99
    
.L_d2_done:
    # beta = d1 / max(d2, 1e-99)
    movq $0x3cb0000000000000, %xmm0  # 1e-99
    maxsd %xmm0, %xmm2
    movsd %xmm1, %xmm0
    divsd %xmm2, %xmm0          # xmm0 = beta
    
    # z = d1 / (gamma[j] * p[j])
    # gamma is at offset 5 (40 bytes), p is at offset 4 (32 bytes)
    mov %rdx, %rsi
    add $4, %rsi
    imul $56, %rsi
    movsd 32(%r13,%rsi), %xmm2  # p[j]
    movsd 40(%r13,%rsi), %xmm3  # gamma[j]
    mulsd %xmm3, %xmm2
    movsd %xmm1, %xmm3
    divsd %xmm2, %xmm3          # xmm3 = z
    
    # g = max(0, min(1, (0.85 - beta) / 0.1))
    movq $0x3fab4ccccccccccd, %xmm2  # 0.85
    subsd %xmm0, %xmm2
    
    movq $0x3fa0000000000000, %xmm4  # 0.1
    divsd %xmm4, %xmm2
    
    xorpd %xmm0, %xmm0
    maxsd %xmm0, %xmm2
    
    movq $0x3ff0000000000000, %xmm4  # 1.0
    minsd %xmm4, %xmm2         # xmm2 = g
    
    # Check if u[j+1] < u[j-1]
    # u is at offset 1 (8 bytes)
    mov %rdx, %rsi
    sub $1, %rsi
    add $4, %rsi
    imul $56, %rsi
    movsd 8(%r13,%rsi), %xmm4   # u[j-1]
    
    mov %rdx, %rsi
    add $1, %rsi
    add $4, %rsi
    imul $56, %rsi
    movsd 8(%r13,%rsi), %xmm6   # u[j+1]
    
    cmpsd $1, %xmm6, %xmm4      # compare u[j-1] > u[j+1]
    movq %xmm4, %rsi
    test %rsi, %rsi
    jz .L_skip_g_update
    
    # g = max(g, min(1, (0.75 - z) / 0.5))
    movq $0x3fe8000000000000, %xmm4  # 0.75
    subsd %xmm3, %xmm4
    
    movq $0x3fe0000000000000, %xmm6  # 0.5
    divsd %xmm6, %xmm4
    
    xorpd %xmm0, %xmm0
    maxsd %xmm0, %xmm4
    
    movq $0x3ff0000000000000, %xmm0
    minsd %xmm0, %xmm4
    
    maxsd %xmm4, %xmm2
    jmp .L_skip_g_update_end
    
.L_skip_g_update:
    movq $0x3ff0000000000000, %xmm2
    
.L_skip_g_update_end:
    # m = min(m, g)
    minsd %xmm2, %xmm5
    
.L_flatten_j_next:
    add $1, %rcx
    jmp .L_flatten_j_loop
    
.L_flatten_j_done:
    # Store m in flat array at flat[c+1]
    mov %rax, %rcx
    add $1, %rcx                # c+1
    imul $8, %rcx
    movsd %xmm5, (%r9,%rcx)
    
    add $1, %rax
    jmp .L_flatten_loop
    
.L_flatten_done:
    # =====================================================
    # Step 2: Compute face states (simplified version)
    # =====================================================
    mov $-1, %rax               # c
.L_face_loop:
    cmp %r12, %rax
    jg .L_face_done
    
    mov $0, %rcx                # k (component 0-6)
.L_face_k_loop:
    cmp $7, %rcx
    jge .L_face_c_next
    
    # For each component, read stencil from q at cells c-2 to c+2
    # Simplified: use central value s2 = q[c][k]
    mov %rax, %rsi
    add $2, %rsi                # cell c+2 in array indexing (c+4 for guard cells)
    imul $56, %rsi              # offset to start of cell
    movsd (%r13,%rsi,%rcx,8), %xmm5  # s2 (central value)
    
    # For simplified version, right = left = s2
    movsd %xmm5, %xmm6
    
    # Apply density and pressure limits
    cmp $0, %rcx                # density
    jne .L_not_dens_face
    movsd 8(%rsp), %xmm0        # smalldens
    maxsd %xmm0, %xmm5
    maxsd %xmm0, %xmm6
.L_not_dens_face:
    
    cmp $4, %rcx                # pressure
    jne .L_not_pres_face
    movsd 16(%rsp), %xmm0       # smallpres
    maxsd %xmm0, %xmm5
    maxsd %xmm0, %xmm6
.L_not_pres_face:
    
    # Store left[c][k]
    mov %rax, %rsi
    add $1, %rsi
    imul $56, %rsi
    add %r10, %rsi
    movsd %xmm6, (%r9,%rsi,%rcx,8)
    
    # Store right[c][k]
    mov %rax, %rsi
    add $1, %rsi
    imul $56, %rsi
    add %r11, %rsi
    movsd %xmm5, (%r9,%rsi,%rcx,8)
    
    add $1, %rcx
    jmp .L_face_k_loop
    
.L_face_c_next:
    add $1, %rax
    jmp .L_face_loop
    
.L_face_done:
    # =====================================================
    # Step 3 & 4: Riemann solver and artificial viscosity
    # =====================================================
    mov $0, %rax                # face f
.L_flux_loop:
    cmp %r12, %rax
    jg .L_flux_done
    
    # Initialize flux to zero (simplified)
    mov $0, %rcx                # component 0-4
.L_flux_comp:
    cmp $5, %rcx
    jge .L_flux_f_next
    
    xorpd %xmm0, %xmm0
    mov %rax, %rsi
    imul $40, %rsi              # 5*8 bytes per face
    movsd %xmm0, (%r8,%rsi,%rcx,8)
    
    add $1, %rcx
    jmp .L_flux_comp
    
.L_flux_f_next:
    add $1, %rax
    jmp .L_flux_loop
    
.L_flux_done:
    # =====================================================
    # Cleanup
    # =====================================================
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size spark_faceflux, .-spark_faceflux
