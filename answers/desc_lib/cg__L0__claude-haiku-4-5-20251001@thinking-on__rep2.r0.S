.text
.globl cg

cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp
    
    # Save parameters
    mov %rdi, %r12          # r12 = nx
    mov %rsi, %r13          # r13 = ny
    mov %rdx, %r14          # r14 = nz
    mov %rcx, %r15          # r15 = iters
    mov %r8, %rbx           # rbx = b
    mov %r9, 24(%rsp)       # [rsp+24] = x
    mov 16(%rbp), %r11      # r11 = work
    
    # Compute n = nx * ny * nz
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, (%rsp)        # [rsp] = n
    
    # Setup work arrays: r = work, p = work + n*8, q = work + 2*n*8
    mov %r11, %r8           # r8 = r pointer
    lea (%r11,%rax,8), %r9  # r9 = p pointer
    lea (%r11,%rax,16), %r10 # r10 = q pointer
    
    # ===== First apply: apply(nx, ny, nz, x, q) =====
    mov 24(%rsp), %r11      # r11 = x
    xor %r1d, %r1d          # i = 0
    
.apply_i_loop_1:
    cmp %r12d, %r1d
    jge .apply_done_1
    
    xor %r2d, %r2d          # j = 0
.apply_j_loop_1:
    cmp %r13d, %r2d
    jge .apply_i_next_1
    
    xor %r3d, %r3d          # k = 0
.apply_k_loop_1:
    cmp %r14d, %r3d
    jge .apply_j_next_1
    
    # Calculate c = (i*ny + j)*nz + k
    mov %r1d, %ecx
    imul %r13d, %ecx
    add %r2d, %ecx
    imul %r14d, %ecx
    add %r3d, %ecx
    
    # s = 6.0 * x[c]
    movsd (%r11,%rcx,8), %xmm0
    mulsd .L_6(%rip), %xmm0
    
    # Subtract x[c - ny*nz] if i > 0
    cmp $0, %r1d
    je .skip_i_minus_1
    mov %r13, %rax
    imul %r14, %rax
    mov %rcx, %edx
    sub %eax, %edx
    subsd (%r11,%rdx,8), %xmm0
.skip_i_minus_1:
    
    # Subtract x[c + ny*nz] if i < nx-1
    mov %r1d, %eax
    add $1, %eax
    cmp %r12d, %eax
    jge .skip_i_plus_1
    mov %r13, %rax
    imul %r14, %rax
    mov %rcx, %edx
    add %eax, %edx
    subsd (%r11,%rdx,8), %xmm0
.skip_i_plus_1:
    
    # Subtract x[c - nz] if j > 0
    cmp $0, %r2d
    je .skip_j_minus_1
    mov %rcx, %edx
    sub %r14d, %edx
    subsd (%r11,%rdx,8), %xmm0
.skip_j_minus_1:
    
    # Subtract x[c + nz] if j < ny-1
    mov %r2d, %eax
    add $1, %eax
    cmp %r13d, %eax
    jge .skip_j_plus_1
    mov %rcx, %edx
    add %r14d, %edx
    subsd (%r11,%rdx,8), %xmm0
.skip_j_plus_1:
    
    # Subtract x[c - 1] if k > 0
    cmp $0, %r3d
    je .skip_k_minus_1
    mov %rcx, %edx
    sub $1, %edx
    subsd (%r11,%rdx,8), %xmm0
.skip_k_minus_1:
    
    # Subtract x[c + 1] if k < nz-1
    mov %r3d, %eax
    add $1, %eax
    cmp %r14d, %eax
    jge .skip_k_plus_1
    mov %rcx, %edx
    add $1, %edx
    subsd (%r11,%rdx,8), %xmm0
.skip_k_plus_1:
    
    # q[c] = s
    movsd %xmm0, (%r10,%rcx,8)
    
    add $1, %r3d
    jmp .apply_k_loop_1
.apply_j_next_1:
    add $1, %r2d
    jmp .apply_j_loop_1
.apply_i_next_1:
    add $1, %r1d
    jmp .apply_i_loop_1
.apply_done_1:
    
    # ===== Initialize r and p =====
    mov (%rsp), %rcx        # rcx = n
    xor %rdx, %rdx
.init_loop:
    cmp %rcx, %rdx
    jge .init_done
    movsd (%rbx,%rdx,8), %xmm0  # b[i]
    movsd (%r10,%rdx,8), %xmm1  # q[i]
    subsd %xmm1, %xmm0          # b[i] - q[i]
    movsd %xmm0, (%r8,%rdx,8)   # r[i] = b[i] - q[i]
    movsd %xmm0, (%r9,%rdx,8)   # p[i] = r[i]
    add $1, %rdx
    jmp .init_loop
.init_done:
    
    # ===== Compute rr = dot(r, r) =====
    xorpd %xmm0, %xmm0
    xor %rdx, %rdx
.dot_rr_loop:
    cmp %rcx, %rdx
    jge .dot_rr_done
    movsd (%r8,%rdx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    add $1, %rdx
    jmp .dot_rr_loop
.dot_rr_done:
    movsd %xmm0, 8(%rsp)    # [rsp+8] = rr
    
    # ===== Main CG loop =====
    xor %r4d, %r4d          # it = 0
.cg_loop:
    cmp %r15d, %r4d
    jge .cg_loop_end
    
    # ===== Apply p =====
    mov 24(%rsp), %r11      # r11 = x (reuse for apply)
    mov %r9, %r11           # r11 = p
    xor %r1d, %r1d          # i = 0
.apply_i_loop:
    cmp %r12d, %r1d
    jge .apply_done
    xor %r2d, %r2d          # j = 0
.apply_j_loop:
    cmp %r13d, %r2d
    jge .apply_i_next
    xor %r3d, %r3d          # k = 0
.apply_k_loop:
    cmp %r14d, %r3d
    jge .apply_j_next
    
    mov %r1d, %ecx
    imul %r13d, %ecx
    add %r2d, %ecx
    imul %r14d, %ecx
    add %r3d, %ecx
    
    movsd (%r11,%rcx,8), %xmm0
    mulsd .L_6(%rip), %xmm0
    
    cmp $0, %r1d
    je .skip_i_minus
    mov %r13, %rax
    imul %r14, %rax
    mov %rcx, %edx
    sub %eax, %edx
    subsd (%r11,%rdx,8), %xmm0
.skip_i_minus:
    
    mov %r1d, %eax
    add $1, %eax
    cmp %r12d, %eax
    jge .skip_i_plus
    mov %r13, %rax
    imul %r14, %rax
    mov %rcx, %edx
    add %eax, %edx
    subsd (%r11,%rdx,8), %xmm0
.skip_i_plus:
    
    cmp $0, %r2d
    je .skip_j_minus
    mov %rcx, %edx
    sub %r14d, %edx
    subsd (%r11,%rdx,8), %xmm0
.skip_j_minus:
    
    mov %r2d, %eax
    add $1, %eax
    cmp %r13d, %eax
    jge .skip_j_plus
    mov %rcx, %edx
    add %r14d, %edx
    subsd (%r11,%rdx,8), %xmm0
.skip_j_plus:
    
    cmp $0, %r3d
    je .skip_k_minus
    mov %rcx, %edx
    sub $1, %edx
    subsd (%r11,%rdx,8), %xmm0
.skip_k_minus:
    
    mov %r3d, %eax
    add $1, %eax
    cmp %r14d, %eax
    jge .skip_k_plus
    mov %rcx, %edx
    add $1, %edx
    subsd (%r11,%rdx,8), %xmm0
.skip_k_plus:
    
    movsd %xmm0, (%r10,%rcx,8)
    
    add $1, %r3d
    jmp .apply_k_loop
.apply_j_next:
    add $1, %r2d
    jmp .apply_j_loop
.apply_i_next:
    add $1, %r1d
    jmp .apply_i_loop
.apply_done:
    
    # ===== Compute dot(p, q) =====
    xorpd %xmm0, %xmm0
    xor %rdx, %rdx
    mov (%rsp), %rcx
.dot_pq_loop:
    cmp %rcx, %rdx
    jge .dot_pq_done
    movsd (%r9,%rdx,8), %xmm1
    mulsd (%r10,%rdx,8), %xmm2
    addsd %xmm2, %xmm0
    add $1, %rdx
    jmp .dot_pq_loop
.dot_pq_done:
    movsd %xmm0, 16(%rsp)   # [rsp+16] = dot(p,q)
    
    # ===== Compute alpha = rr / dot(p,q) =====
    movsd 8(%rsp), %xmm0    # rr
    divsd 16(%rsp), %xmm0
    movsd %xmm0, 32(%rsp)   # [rsp+32] = alpha
    
    # ===== Update x and r =====
    xor %rdx, %rdx
.update_xr_loop:
    cmp %rcx, %rdx
    jge .update_xr_done
    movsd 24(%rsp), %r11    # r11 = x
    movsd (%r11,%rdx,8), %xmm0
    movsd 32(%rsp), %xmm1
    movsd (%r9,%rdx,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r11,%rdx,8)
    
    movsd (%r8,%rdx,8), %xmm0
    movsd 32(%rsp), %xmm1
    movsd (%r10,%rdx,8), %xmm2
    mulsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, (%r8,%rdx,8)
    
    add $1, %rdx
    jmp .update_xr_loop
.update_xr_done:
    
    # ===== Compute rr_new = dot(r, r) =====
    xorpd %xmm0, %xmm0
    xor %rdx, %rdx
.dot_rr_new_loop:
    cmp %rcx, %rdx
    jge .dot_rr_new_done
    movsd (%r8,%rdx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    add $1, %rdx
    jmp .dot_rr_new_loop
.dot_rr_new_done:
    movsd %xmm0, 40(%rsp)   # [rsp+40] = rr_new
    
    # ===== Compute beta = rr_new / rr =====
    movsd 40(%rsp), %xmm0
    divsd 8(%rsp), %xmm0
    movsd %xmm0, 48(%rsp)   # [rsp+48] = beta
    
    # ===== Update rr =====
    movsd 40(%rsp), %xmm0
    movsd %xmm0, 8(%rsp)
    
    # ===== Update p =====
    xor %rdx, %rdx
.update_p_loop:
    cmp %rcx, %rdx
    jge .update_p_done
    movsd (%r8,%rdx,8), %xmm0
    movsd 48(%rsp), %xmm1
    movsd (%r9,%rdx,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r9,%rdx,8)
    
    add $1, %rdx
    jmp .update_p_loop
.update_p_done:
    
    add $1, %r4d
    jmp .cg_loop
    
.cg_loop_end:
    # Return rr
    movsd 8(%rsp), %xmm0
    
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.L_6: .double 6.0
