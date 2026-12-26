.globl cg
.text
cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp
    
    # Save parameters
    mov %rdi, -8(%rbp)          # nx
    mov %rsi, -16(%rbp)         # ny
    mov %rdx, -24(%rbp)         # nz
    mov %rcx, -32(%rbp)         # iters
    mov %r8, -40(%rbp)          # b
    mov %r9, -48(%rbp)          # x
    mov 16(%rbp), -56(%rbp)     # work
    
    # Compute n = nx * ny * nz
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, -64(%rbp)         # n
    
    # Set up pointers: r=work, p=work+n, q=work+2n
    mov -56(%rbp), %r10
    mov %r10, -72(%rbp)         # r pointer
    
    mov %rax, %rcx
    lea (%r10, %rcx, 8), %r11
    mov %r11, -80(%rbp)         # p pointer
    
    lea (%r11, %rcx, 8), %rcx
    mov %rcx, -88(%rbp)         # q pointer
    
    # apply(x, q): compute Laplacian of x into q
    mov $0, %r15                # i loop counter
    
.apply_i_loop:
    cmp -8(%rbp), %r15
    jge .apply_i_done
    
    mov $0, %r14                # j loop counter
    
.apply_j_loop:
    cmp -16(%rbp), %r14
    jge .apply_j_done
    
    mov $0, %r13                # k loop counter
    
.apply_k_loop:
    cmp -24(%rbp), %r13
    jge .apply_k_done
    
    # Compute c = (i*ny + j)*nz + k
    mov %r15, %rax
    imul -16(%rbp), %rax
    add %r14, %rax
    imul -24(%rbp), %rax
    add %r13, %rax              # rax = c
    
    # Compute stencil: v[c] = 6*u[c] - neighbors
    mov -48(%rbp), %rcx         # rcx = x (u)
    movsd (%rcx, %rax, 8), %xmm0 # xmm0 = u[c]
    mulsd .LC0(%rip), %xmm0     # xmm0 = 6*u[c]
    
    # Handle neighbors
    # if i > 0: subtract u[c - ny*nz]
    cmp $0, %r15
    je .skip_i_minus
    mov -16(%rbp), %rcx
    imul -24(%rbp), %rcx        # rcx = ny*nz
    mov %rcx, %rdx
    imul %rax, %rdx
    mov -48(%rbp), %r9
    movsd (%r9, %rdx, 8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_i_minus:
    # if i < nx-1: subtract u[c + ny*nz]
    mov %r15, %rcx
    inc %rcx
    cmp -8(%rbp), %rcx
    jge .skip_i_plus
    mov -16(%rbp), %rcx
    imul -24(%rbp), %rcx        # rcx = ny*nz
    mov %rcx, %rdx
    add %rdx, %rax
    mov -48(%rbp), %r9
    movsd (%r9, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
    mov %rax, %rcx
    sub %rdx, %rcx
    mov %rcx, %rax
    
.skip_i_plus:
    # Actually, let me recalculate c properly after the i adjustment
    mov %r15, %rax
    imul -16(%rbp), %rax
    add %r14, %rax
    imul -24(%rbp), %rax
    add %r13, %rax              # rax = c (fresh)
    
    # Re-do stencil (cleaner approach)
    mov -48(%rbp), %rcx         # rcx = x (u)
    movsd (%rcx, %rax, 8), %xmm0 # xmm0 = u[c]
    mulsd .LC0(%rip), %xmm0     # xmm0 = 6*u[c]
    
    # i-1 neighbor (offset = -ny*nz)
    cmp $0, %r15
    je .skip_i_minus2
    mov -16(%rbp), %rdx
    imul -24(%rbp), %rdx        # rdx = ny*nz
    movsd (%rcx, %rax, 8, 1), %xmm1
    lea -0(%rax, %rdx), %r9
    movsd (%rcx, %r9, 8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_i_minus2:
    # i+1 neighbor
    mov %r15, %rcx
    inc %rcx
    cmp -8(%rbp), %rcx
    jge .skip_i_plus2
    mov -16(%rbp), %rdx
    imul -24(%rbp), %rdx        # rdx = ny*nz
    lea (%rax, %rdx), %r9
    movsd (%rcx, %r9, 8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_i_plus2:
    # j-1 neighbor (offset = -nz)
    cmp $0, %r14
    je .skip_j_minus
    mov -24(%rbp), %rdx         # rdx = nz
    lea (%rax, %rdx), %r9
    movsd (%rcx, %r9, 8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_j_minus:
    # j+1 neighbor (offset = +nz)
    mov %r14, %rcx
    inc %rcx
    cmp -16(%rbp), %rcx
    jge .skip_j_plus
    mov -24(%rbp), %rdx
    lea (%rax, %rdx), %r9
    mov -48(%rbp), %r8
    movsd (%r8, %r9, 8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_j_plus:
    # k-1 neighbor (offset = -1)
    cmp $0, %r13
    je .skip_k_minus
    lea -1(%rax), %r9
    mov -48(%rbp), %r8
    movsd (%r8, %r9, 8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_k_minus:
    # k+1 neighbor (offset = +1)
    mov %r13, %rcx
    inc %rcx
    cmp -24(%rbp), %rcx
    jge .skip_k_plus
    lea 1(%rax), %r9
    mov -48(%rbp), %r8
    movsd (%r8, %r9, 8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_k_plus:
    # Store result in q[c]
    mov -88(%rbp), %r8
    movsd %xmm0, (%r8, %rax, 8)
    
    inc %r13
    jmp .apply_k_loop
    
.apply_k_done:
    inc %r14
    jmp .apply_j_loop
    
.apply_j_done:
    inc %r15
    jmp .apply_i_loop
    
.apply_i_done:
    # Initialize r = b - q, p = r
    mov -64(%rbp), %rcx         # rcx = n
    mov $0, %rax
    
.init_loop:
    cmp %rcx, %rax
    jge .init_done
    
    mov -40(%rbp), %r8          # r8 = b
    mov -88(%rbp), %r9          # r9 = q
    mov -72(%rbp), %r10         # r10 = r
    mov -80(%rbp), %r11         # r11 = p
    
    movsd (%r8, %rax, 8), %xmm0 # xmm0 = b[i]
    movsd (%r9, %rax, 8), %xmm1 # xmm1 = q[i]
    subsd %xmm1, %xmm0          # xmm0 = b[i] - q[i]
    movsd %xmm0, (%r10, %rax, 8) # r[i] = b[i] - q[i]
    movsd %xmm0, (%r11, %rax, 8) # p[i] = r[i]
    
    inc %rax
    jmp .init_loop
    
.init_done:
    # Compute rr = dot(r, r)
    xorpd %xmm0, %xmm0          # accumulator = 0
    mov $0, %rax
    mov -64(%rbp), %rcx         # rcx = n
    mov -72(%rbp), %r8          # r8 = r
    
.dot_rr_loop:
    cmp %rcx, %rax
    jge .dot_rr_done
    
    movsd (%r8, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp .dot_rr_loop
    
.dot_rr_done:
    movsd %xmm0, -96(%rbp)      # rr
    
    # Main CG loop
    mov -32(%rbp), %r15         # r15 = iters
    xor %rbx, %rbx              # rbx = iteration counter
    
.cg_loop:
    cmp %r15, %rbx
    jge .cg_done
    
    # apply(p, q)
    mov $0, %r13
    
.apply_p_i_loop:
    cmp -8(%rbp), %r13
    jge .apply_p_i_done
    
    mov $0, %r14
    
.apply_p_j_loop:
    cmp -16(%rbp), %r14
    jge .apply_p_j_done
    
    mov $0, %r15
    
.apply_p_k_loop:
    cmp -24(%rbp), %r15
    jge .apply_p_k_done
    
    mov %r13, %rax
    imul -16(%rbp), %rax
    add %r14, %rax
    imul -24(%rbp), %rax
    add %r15, %rax              # rax = c
    
    mov -80(%rbp), %rcx         # rcx = p (u)
    movsd (%rcx, %rax, 8), %xmm0 # xmm0 = u[c]
    mulsd .LC0(%rip), %xmm0     # xmm0 = 6*u[c]
    
    # Apply stencil (similar to above but cleaner)
    cmp $0, %r13
    je .skip_p_i_minus
    mov -16(%rbp), %rdx
    imul -24(%rbp), %rdx
    lea (%rax, %rdx), %r8
    movsd (%rcx, %r8, 8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_p_i_minus:
    mov %r13, %rdx
    inc %rdx
    cmp -8(%rbp), %rdx
    jge .skip_p_i_plus
    mov -16(%rbp), %rdx
    imul -24(%rbp), %rdx
    add %rax, %rdx
    movsd (%rcx, %rdx, 8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_p_i_plus:
    cmp $0, %r14
    je .skip_p_j_minus
    mov -24(%rbp), %rdx
    lea (%rax, %rdx), %r8
    movsd (%rcx, %r8, 8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_p_j_minus:
    mov %r14, %rdx
    inc %rdx
    cmp -16(%rbp), %rdx
    jge .skip_p_j_plus
    mov -24(%rbp), %rdx
    add %rax, %rdx
    movsd (%rcx, %rdx, 8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_p_j_plus:
    cmp $0, %r15
    je .skip_p_k_minus
    lea -1(%rax), %r8
    movsd (%rcx, %r8, 8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_p_k_minus:
    mov %r15, %rdx
    inc %rdx
    cmp -24(%rbp), %rdx
    jge .skip_p_k_plus
    lea 1(%rax), %r8
    movsd (%rcx, %r8, 8), %xmm1
    subsd %xmm1, %xmm0
    
.skip_p_k_plus:
    mov -88(%rbp), %r8
    movsd %xmm0, (%r8, %rax, 8)
    
    inc %r15
    jmp .apply_p_k_loop
    
.apply_p_k_done:
    inc %r14
    jmp .apply_p_j_loop
    
.apply_p_j_done:
    inc %r13
    jmp .apply_p_i_loop
    
.apply_p_i_done:
    # Compute alpha = rr / dot(p, q)
    xorpd %xmm0, %xmm0
    mov $0, %rax
    mov -64(%rbp), %rcx
    mov -80(%rbp), %r8
    mov -88(%rbp), %r9
    
.dot_pq_loop:
    cmp %rcx, %rax
    jge .dot_pq_done
    
    movsd (%r8, %rax, 8), %xmm1
    movsd (%r9, %rax, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp .dot_pq_loop
    
.dot_pq_done:
    movsd -96(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -104(%rbp)     # alpha
    
    # Update x and r
    mov $0, %rax
    mov -64(%rbp), %rcx
    mov -48(%rbp), %r8          # x
    mov -80(%rbp), %r9          # p
    mov -72(%rbp), %r10         # r
    mov -88(%rbp), %r11         # q
    movsd -104(%rbp), %xmm3     # alpha
    
.update_xr_loop:
    cmp %rcx, %rax
    jge .update_xr_done
    
    movsd (%r8, %rax, 8), %xmm0
    movsd (%r9, %rax, 8), %xmm1
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r8, %rax, 8)
    
    movsd (%r10, %rax, 8), %xmm0
    movsd (%r11, %rax, 8), %xmm1
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r10, %rax, 8)
    
    inc %rax
    jmp .update_xr_loop
    
.update_xr_done:
    # Compute rr_new = dot(r, r)
    xorpd %xmm0, %xmm0
    mov $0, %rax
    mov -64(%rbp), %rcx
    mov -72(%rbp), %r8
    
.dot_rr_new_loop:
    cmp %rcx, %rax
    jge .dot_rr_new_done
    
    movsd (%r8, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rax
    jmp .dot_rr_new_loop
    
.dot_rr_new_done:
    movsd %xmm0, -112(%rbp)     # rr_new
    
    # Compute beta = rr_new / rr
    movsd -96(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -120(%rbp)     # beta
    
    # Update rr
    movsd -112(%rbp), %xmm0
    movsd %xmm0, -96(%rbp)
    
    # Update p = r + beta*p
    mov $0, %rax
    mov -64(%rbp), %rcx
    mov -72(%rbp), %r8          # r
    mov -80(%rbp), %r9          # p
    movsd -120(%rbp), %xmm3     # beta
    
.update_p_loop:
    cmp %rcx, %rax
    jge .update_p_done
    
    movsd (%r9, %rax, 8), %xmm0
    mulsd %xmm3, %xmm0
    movsd (%r8, %rax, 8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r9, %rax, 8)
    
    inc %rax
    jmp .update_p_loop
    
.update_p_done:
    inc %rbx
    jmp .cg_loop
    
.cg_done:
    # Return rr
    movsd -96(%rbp), %xmm0
    
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

.LC0:
    .double 6.0
