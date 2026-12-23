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
    # r8 = flux (passed on stack in 7th position)
    
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = shock
    mov %rcx, %r15b             # r15b = hybrid (1 byte)
    mov 16(%rbp), %r8           # r8 = flux
    
    # Save floating point arguments
    sub $64, %rsp
    movsd %xmm0, 0(%rsp)        # tiny
    movsd %xmm1, 8(%rsp)        # smalldens
    movsd %xmm2, 16(%rsp)       # smallpres
    movsd %xmm3, 24(%rsp)       # cvisc
    
    # Allocate stack for:
    # flat: (n+2)*8 bytes
    # left: (n+2)*7*8 bytes
    # right: (n+2)*7*8 bytes
    mov %r12, %rax
    add $2, %rax                # n+2
    mov $56, %rcx               # 7*8
    imul %rcx, %rax             # (n+2)*7*8
    mov %rax, %r10              # space per state array
    
    lea (%rax,%rax,2), %rcx     # 3*(n+2)*7*8 for left and right
    add %r12, %rcx
    add $10, %rcx               # space for flat array + padding
    
    sub %rcx, %rsp
    mov %rsp, %rbx              # rbx = base of temp storage
    
    # Calculate offsets
    mov %r12, %rax
    add $2, %rax
    mov %rax, %r9               # r9 = n+2
    
    # Offsets in temp storage:
    # flat_offset = 0
    # left_offset = (n+2)*8
    # right_offset = (n+2)*8 + (n+2)*7*8
    mov %r9, %rax
    mov $8, %rcx
    imul %rcx, %rax
    mov %rax, %r10              # r10 = left_offset
    
    mov %r9, %rax
    mov $56, %rcx
    imul %rcx, %rax
    add %r10, %rax
    mov %rax, %r11              # r11 = right_offset
    
    # =====================================================
    # Step 1: Compute flattening coefficients
    # =====================================================
    mov $-1, %rax               # c = -1
.L_flatten_loop:
    cmp %r12, %rax
    jg .L_flatten_done
    
    # m = 1.0
    movq $0x3ff0000000000000, %rcx
    movsd (%rcx), %xmm5
    
    mov $-1, %rcx               # j offset
.L_flatten_j_loop:
    cmp $2, %rcx
    jge .L_flatten_j_done
    
    mov %rax, %rdx
    add %rcx, %rdx              # j = c + offset
    
    # Bounds check: -4 <= j <= n+3
    cmp $-4, %rdx
    jl .L_flatten_j_next
    mov %r12, %rsi
    add $3, %rsi
    cmp %rsi, %rdx
    jg .L_flatten_j_next
    
    # d1 = |p[j+1] - p[j-1]|
    mov %rdx, %rsi
    sub $1, %rsi
    add $4, %rsi                # index j-1 in q array
    mov $56, %rdi
    imul %rdi, %rsi
    add $32, %rsi               # offset to p field (4*8)
    movsd (%r13,%rsi), %xmm0    # p[j-1]
    
    mov %rdx, %rsi
    add $1, %rsi
    add $4, %rsi
    mov $56, %rdi
    imul %rdi, %rsi
    add $32, %rsi
    movsd (%r13,%rsi), %xmm1    # p[j+1]
    
    subsd %xmm0, %xmm1
    movq %xmm1, %rsi
    mov $0x7fffffffffffffff, %rdi
    and %rdi, %rsi
    movq %rsi, %xmm1            # d1
    
    # d2 = |p[j+2] - p[j-2]|
    mov %rdx, %rsi
    sub $2, %rsi
    add $4, %rsi
    cmp $-4, %rsi
    jl .L_d2_default
    mov %r12, %rdi
    add $3, %rdi
    cmp %rdi, %rsi
    jg .L_d2_default
    
    mov $56, %rdi
    imul %rdi, %rsi
    add $32, %rsi
    movsd (%r13,%rsi), %xmm0    # p[j-2]
    
    mov %rdx, %rsi
    add $2, %rsi
    add $4, %rsi
    cmp $-4, %rsi
    jl .L_d2_default
    mov %r12, %rdi
    add $3, %rdi
    cmp %rdi, %rsi
    jg .L_d2_default
    
    mov $56, %rdi
    imul %rdi, %rsi
    add $32, %rsi
    movsd (%r13,%rsi), %xmm2    # p[j+2]
    subsd %xmm0, %xmm2
    movq %xmm2, %rsi
    mov $0x7fffffffffffffff, %rdi
    and %rdi, %rsi
    movq %rsi, %xmm2            # d2
    jmp .L_d2_done
    
.L_d2_default:
    movq $0x3cb0000000000000, %rsi  # 1e-99
    movsd (%rsi), %xmm2
    
.L_d2_done:
    # beta = d1 / max(d2, 1e-99)
    movq $0x3cb0000000000000, %rsi
    movsd (%rsi), %xmm0
    maxsd %xmm0, %xmm2
    movsd %xmm1, %xmm0
    divsd %xmm2, %xmm0          # beta
    
    # z = d1 / (gamma[j] * p[j])
    mov %rdx, %rsi
    add $4, %rsi
    mov $56, %rdi
    imul %rdi, %rsi
    movsd 32(%r13,%rsi), %xmm2  # p[j]
    movsd 48(%r13,%rsi), %xmm3  # gamma[j]
    mulsd %xmm3, %xmm2
    movsd %xmm1, %xmm3
    divsd %xmm2, %xmm3          # z
    
    # g = max(0, min(1, (0.85 - beta) / 0.1))
    movq $0x3fab4ccccccccccd, %rsi  # 0.85
    movsd (%rsi), %xmm2
    subsd %xmm0, %xmm2
    
    movq $0x3fa0000000000000, %rsi  # 0.1
    movsd (%rsi), %xmm4
    divsd %xmm4, %xmm2
    
    xorpd %xmm0, %xmm0         # 0.0
    maxsd %xmm0, %xmm2
    
    movq $0x3ff0000000000000, %rsi  # 1.0
    movsd (%rsi), %xmm4
    minsd %xmm4, %xmm2         # g
    
    # Check if u[j+1] < u[j-1]
    mov %rdx, %rsi
    sub $1, %rsi
    add $4, %rsi
    mov $56, %rdi
    imul %rdi, %rsi
    add $8, %rsi
    movsd (%r13,%rsi), %xmm4    # u[j-1]
    
    mov %rdx, %rsi
    add $1, %rsi
    add $4, %rsi
    mov $56, %rdi
    imul %rdi, %rsi
    add $8, %rsi
    movsd (%r13,%rsi), %xmm6    # u[j+1]
    
    cmpsd $1, %xmm4, %xmm6      # xmm6 = u[j+1] < u[j-1] (1 means true)
    movq %xmm6, %rsi
    test %rsi, %rsi
    jz .L_skip_g_update
    
    # g = max(g, min(1, (0.75 - z) / 0.5))
    movq $0x3fe8000000000000, %rsi  # 0.75
    movsd (%rsi), %xmm4
    subsd %xmm3, %xmm4
    
    movq $0x3fe0000000000000, %rsi  # 0.5
    movsd (%rsi), %xmm6
    divsd %xmm6, %xmm4
    
    xorpd %xmm0, %xmm0
    maxsd %xmm0, %xmm4
    
    movq $0x3ff0000000000000, %rsi
    movsd (%rsi), %xmm0
    minsd %xmm0, %xmm4
    
    maxsd %xmm4, %xmm2
    jmp .L_skip_g_update_end
    
.L_skip_g_update:
    movq $0x3ff0000000000000, %rsi
    movsd (%rsi), %xmm2
    
.L_skip_g_update_end:
    # m = min(m, g)
    minsd %xmm2, %xmm5
    
.L_flatten_j_next:
    add $1, %rcx
    jmp .L_flatten_j_loop
    
.L_flatten_j_done:
    # Store m in flat array
    mov %rax, %rcx
    add $1, %rcx
    movsd %xmm5, (%rbx,%rcx,8)
    
    add $1, %rax
    jmp .L_flatten_loop
    
.L_flatten_done:
    # =====================================================
    # Step 2: Compute face states (simplified WENO)
    # =====================================================
    mov $-1, %rax               # c
.L_face_loop:
    cmp %r12, %rax
    jg .L_face_done
    
    mov $0, %rcx                # k (component)
.L_face_k_loop:
    cmp $7, %rcx
    jge .L_face_c_next
    
    # Get cell indices for stencil c-2..c+2
    mov %rax, %rsi
    sub $2, %rsi
    add $4, %rsi                # array base index
    
    # Read stencil values from q
    movsd 0(%r13,%rsi,56), %xmm0
    movsd 56(%r13,%rsi), %xmm1
    movsd 112(%r13,%rsi), %xmm2
    movsd 168(%r13,%rsi), %xmm3
    movsd 224(%r13,%rsi), %xmm4
    
    # For simplified version, just use central value with flattening
    movsd %xmm2, %xmm5          # right = s2
    movsd %xmm2, %xmm6          # left = s2
    
    # Get flattening coefficient flat[c+1]
    mov %rax, %rsi
    add $1, %rsi
    movsd (%rbx,%rsi,8), %xmm7  # flat[c+1]
    
    # Apply limits based on component
    cmp $0, %rcx                # density
    jne .L_not_dens2
    movsd 8(%rsp), %xmm0        # smalldens
    maxsd %xmm0, %xmm5
    maxsd %xmm0, %xmm6
.L_not_dens2:
    
    cmp $4, %rcx                # pressure
    jne .L_not_pres2
    movsd 16(%rsp), %xmm0       # smallpres
    maxsd %xmm0, %xmm5
    maxsd %xmm0, %xmm6
.L_not_pres2:
    
    # Store left state
    mov %rax, %rsi
    add $1, %rsi
    imul $56, %rsi
    add %r10, %rsi
    movsd %xmm6, (%rbx,%rsi,%rcx,8)
    
    # Store right state
    mov %rax, %rsi
    add $1, %rsi
    imul $56, %rsi
    add %r11, %rsi
    movsd %xmm5, (%rbx,%rsi,%rcx,8)
    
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
    
    # Initialize flux to zero for now (simplified)
    mov $0, %rcx                # component 0-4
.L_flux_comp:
    cmp $5, %rcx
    jge .L_flux_f_next
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r8,%rax,5,8)
    
    add $1, %rcx
    jmp .L_flux_comp
    
.L_flux_f_next:
    add $1, %rax
    jmp .L_flux_loop
    
.L_flux_done:
    # =====================================================
    # Cleanup
    # =====================================================
    add $64, %rsp                # remove saved args
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size spark_faceflux, .-spark_faceflux
