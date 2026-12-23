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
    sub $80, %rsp
    
    # Save parameters to callee-saved registers
    mov %rdi, %r12          # r12 = nx
    mov %rsi, %r13          # r13 = ny
    mov %rdx, %r14          # r14 = nz
    mov %rcx, %r15          # r15 = iters
    mov %r8, %rbx           # rbx = b
    mov %r9, 8(%rsp)        # [rsp+8] = x
    mov 16(%rbp), %r10      # r10 = work
    mov %r10, 16(%rsp)      # [rsp+16] = work
    
    # Compute n = nx * ny * nz
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, (%rsp)        # [rsp+0] = n
    
    # Setup work array pointers
    mov %r10, 24(%rsp)      # [rsp+24] = r (work)
    lea (%r10, %rax, 8), %r10
    mov %r10, 32(%rsp)      # [rsp+32] = p (work + n*8)
    lea (%r10, %rax, 8), %r10
    mov %r10, 40(%rsp)      # [rsp+40] = q (work + 2*n*8)
    
    # ===== First apply: apply(nx, ny, nz, x, q) =====
    mov 8(%rsp), %r8        # r8 = x pointer
    xor %rax, %rax          # i = 0
    
.apply_i_loop_1:
    cmp %r12, %rax
    jge .apply_done_1
    xor %rcx, %rcx          # j = 0
    
.apply_j_loop_1:
    cmp %r13, %rcx
    jge .apply_i_next_1
    xor %rdx, %rdx          # k = 0
    
.apply_k_loop_1:
    cmp %r14, %rdx
    jge .apply_j_next_1
    
    # Calculate c = (i*ny + j)*nz + k
    mov %rax, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    imul %r14, %rsi
    add %rdx, %rsi
    
    # s = 6.0 * x[c]
    movsd (%r8, %rsi, 8), %xmm0
    mulsd .L_6(%rip), %xmm0
    
    # if (i > 0) s -= x[c - ny*nz]
    test %rax, %rax
    jz .skip_i_minus_1
    mov %r13, %r10
    imul %r14, %r10
    mov %rsi, %r11
    sub %r10, %r11
    subsd (%r8, %r11, 8), %xmm0
.skip_i_minus_1:
    
    # if (i < nx-1) s -= x[c + ny*nz]
    mov %rax, %r10
    inc %r10
    cmp %r12, %r10
    jge .skip_i_plus_1
    mov %r13, %r10
    imul %r14, %r10
    mov %rsi, %r11
    add %r10, %r11
    subsd (%r8, %r11, 8), %xmm0
.skip_i_plus_1:
    
    # if (j > 0) s -= x[c - nz]
    test %rcx, %rcx
    jz .skip_j_minus_1
    mov %rsi, %r10
    sub %r14, %r10
    subsd (%r8, %r10, 8), %xmm0
.skip_j_minus_1:
    
    # if (j < ny-1) s -= x[c + nz]
    mov %rcx, %r10
    inc %r10
    cmp %r13, %r10
    jge .skip_j_plus_1
    mov %rsi, %r10
    add %r14, %r10
    subsd (%r8, %r10, 8), %xmm0
.skip_j_plus_1:
    
    # if (k > 0) s -= x[c - 1]
    test %rdx, %rdx
    jz .skip_k_minus_1
    mov %rsi, %r10
    dec %r10
    subsd (%r8, %r10, 8), %xmm0
.skip_k_minus_1:
    
    # if (k < nz-1) s -= x[c + 1]
    mov %rdx, %r10
    inc %r10
    cmp %r14, %r10
    jge .skip_k_plus_1
    mov %rsi, %r10
    inc %r10
    subsd (%r8, %r10, 8), %xmm0
.skip_k_plus_1:
    
    # q[c] = s
    mov 40(%rsp), %r10
    movsd %xmm0, (%r10, %rsi, 8)
    
    inc %rdx
    jmp .apply_k_loop_1
.apply_j_next_1:
    inc %rcx
    jmp .apply_j_loop_1
.apply_i_next_1:
    inc %rax
    jmp .apply_i_loop_1
.apply_done_1:
    
    # ===== Initialize r and p =====
    mov (%rsp), %rcx        # rcx = n
    xor %rdx, %rdx
    mov 24(%rsp), %r8       # r8 = r
    mov 32(%rsp), %r9       # r9 = p
    mov 40(%rsp), %r10      # r10 = q
    
.init_loop:
    cmp %rcx, %rdx
    jge .init_done
    movsd (%rbx, %rdx, 8), %xmm0
    movsd (%r10, %rdx, 8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r8, %rdx, 8)
    movsd %xmm0, (%r9, %rdx, 8)
    inc %rdx
    jmp .init_loop
.init_done:
    
    # ===== Compute rr = dot(r, r) =====
    xorpd %xmm0, %xmm0
    xor %rdx, %rdx
.dot_rr_loop:
    cmp %rcx, %rdx
    jge .dot_rr_done
    movsd (%r8, %rdx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rdx
    jmp .dot_rr_loop
.dot_rr_done:
    movsd %xmm0, 48(%rsp)
    
    # ===== Main CG loop =====
    xor %r11, %r11          # it = 0
.cg_loop:
    cmp %r15, %r11
    jge .cg_loop_end
    
    # ===== Apply p =====
    mov 32(%rsp), %rax      # rax = p pointer
    xor %rdi, %rdi          # i = 0
    
.apply2_i_loop:
    cmp %r12, %rdi
    jge .apply2_done
    xor %rsi, %rsi          # j = 0
.apply2_j_loop:
    cmp %r13, %rsi
    jge .apply2_i_next
    xor %rdx, %rdx          # k = 0
.apply2_k_loop:
    cmp %r14, %rdx
    jge .apply2_j_next
    
    mov %rdi, %r10
    imul %r13, %r10
    add %rsi, %r10
    imul %r14, %r10
    add %rdx, %r10
    
    movsd (%rax, %r10, 8), %xmm0
    mulsd .L_6(%rip), %xmm0
    
    test %rdi, %rdi
    jz .skip2_i_minus
    mov %r13, %rbx
    imul %r14, %rbx
    mov %r10, %r9
    sub %rbx, %r9
    subsd (%rax, %r9, 8), %xmm0
.skip2_i_minus:
    
    mov %rdi, %rbx
    inc %rbx
    cmp %r12, %rbx
    jge .skip2_i_plus
    mov %r13, %rbx
    imul %r14, %rbx
    mov %r10, %r9
    add %rbx, %r9
    subsd (%rax, %r9, 8), %xmm0
.skip2_i_plus:
    
    test %rsi, %rsi
    jz .skip2_j_minus
    mov %r10, %rbx
    sub %r14, %rbx
    subsd (%rax, %rbx, 8), %xmm0
.skip2_j_minus:
    
    mov %rsi, %rbx
    inc %rbx
    cmp %r13, %rbx
    jge .skip2_j_plus
    mov %r10, %rbx
    add %r14, %rbx
    subsd (%rax, %rbx, 8), %xmm0
.skip2_j_plus:
    
    test %rdx, %rdx
    jz .skip2_k_minus
    mov %r10, %rbx
    dec %rbx
    subsd (%rax, %rbx, 8), %xmm0
.skip2_k_minus:
    
    mov %rdx, %rbx
    inc %rbx
    cmp %r14, %rbx
    jge .skip2_k_plus
    mov %r10, %rbx
    inc %rbx
    subsd (%rax, %rbx, 8), %xmm0
.skip2_k_plus:
    
    mov 40(%rsp), %rbx
    movsd %xmm0, (%rbx, %r10, 8)
    
    inc %rdx
    jmp .apply2_k_loop
.apply2_j_next:
    inc %rsi
    jmp .apply2_j_loop
.apply2_i_next:
    inc %rdi
    jmp .apply2_i_loop
.apply2_done:
    
    # ===== Compute dot(p, q) =====
    xorpd %xmm0, %xmm0
    xor %rdx, %rdx
    mov (%rsp), %rcx
    mov 32(%rsp), %r9
    mov 40(%rsp), %r10
.dot_pq_loop:
    cmp %rcx, %rdx
    jge .dot_pq_done
    movsd (%r9, %rdx, 8), %xmm1
    movsd (%r10, %rdx, 8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    inc %rdx
    jmp .dot_pq_loop
.dot_pq_done:
    movsd %xmm0, 56(%rsp)
    
    # ===== alpha = rr / dot(p,q) =====
    movsd 48(%rsp), %xmm0
    divsd 56(%rsp), %xmm0
    movsd %xmm0, 48(%rsp)
    
    # ===== Update x and r =====
    xor %rdx, %rdx
    mov 8(%rsp), %rax
    mov 24(%rsp), %r8
    mov 32(%rsp), %r9
    mov 40(%rsp), %r10
    mov (%rsp), %rcx
.update_xr_loop:
    cmp %rcx, %rdx
    jge .update_xr_done
    movsd (%rax, %rdx, 8), %xmm0
    movsd 48(%rsp), %xmm1
    movsd (%r9, %rdx, 8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%rax, %rdx, 8)
    
    movsd (%r8, %rdx, 8), %xmm0
    movsd 48(%rsp), %xmm1
    movsd (%r10, %rdx, 8), %xmm2
    mulsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, (%r8, %rdx, 8)
    
    inc %rdx
    jmp .update_xr_loop
.update_xr_done:
    
    # ===== rr_new = dot(r, r) =====
    xorpd %xmm0, %xmm0
    xor %rdx, %rdx
.dot_rr_new_loop:
    cmp %rcx, %rdx
    jge .dot_rr_new_done
    movsd (%r8, %rdx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rdx
    jmp .dot_rr_new_loop
.dot_rr_new_done:
    movsd %xmm0, 56(%rsp)
    
    # ===== beta = rr_new / rr =====
    movsd 56(%rsp), %xmm0
    divsd 48(%rsp), %xmm0
    movsd 56(%rsp), %xmm1
    movsd %xmm1, 48(%rsp)
    movsd %xmm0, 56(%rsp)
    
    # ===== Update p =====
    xor %rdx, %rdx
.update_p_loop:
    cmp %rcx, %rdx
    jge .update_p_done
    movsd (%r8, %rdx, 8), %xmm0
    movsd 56(%rsp), %xmm1
    movsd (%r9, %rdx, 8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r9, %rdx, 8)
    inc %rdx
    jmp .update_p_loop
.update_p_done:
    
    inc %r11
    jmp .cg_loop
    
.cg_loop_end:
    movsd 48(%rsp), %xmm0
    
    add $80, %rsp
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
