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
    mov 8(%rsp), %r11       # r11 = x pointer
    xor %eax, %eax          # i = 0
    
.apply_i_loop_1:
    cmp %r12d, %eax
    jge .apply_done_1
    xor %ecx, %ecx          # j = 0
    
.apply_j_loop_1:
    cmp %r13d, %ecx
    jge .apply_i_next_1
    xor %edx, %edx          # k = 0
    
.apply_k_loop_1:
    cmp %r14d, %edx
    jge .apply_j_next_1
    
    # Calculate c = (i*ny + j)*nz + k
    mov %eax, %esi
    imul %r13d, %esi
    add %ecx, %esi
    imul %r14d, %esi
    add %edx, %esi
    movslq %esi, %rsi
    
    # s = 6.0 * x[c]
    movsd (%r11, %rsi, 8), %xmm0
    mulsd .L_6(%rip), %xmm0
    
    # if (i > 0) s -= x[c - ny*nz]
    test %eax, %eax
    jz .skip_i_minus_1
    mov %r13d, %edi
    imul %r14d, %edi
    mov %esi, %r8
    sub %rdi, %r8
    subsd (%r11, %r8, 8), %xmm0
.skip_i_minus_1:
    
    # if (i < nx-1) s -= x[c + ny*nz]
    mov %eax, %r8d
    inc %r8d
    cmp %r12d, %r8d
    jge .skip_i_plus_1
    mov %r13d, %edi
    imul %r14d, %edi
    mov %esi, %r8
    add %rdi, %r8
    subsd (%r11, %r8, 8), %xmm0
.skip_i_plus_1:
    
    # if (j > 0) s -= x[c - nz]
    test %ecx, %ecx
    jz .skip_j_minus_1
    mov %esi, %r8
    sub %r14, %r8
    subsd (%r11, %r8, 8), %xmm0
.skip_j_minus_1:
    
    # if (j < ny-1) s -= x[c + nz]
    mov %ecx, %r8d
    inc %r8d
    cmp %r13d, %r8d
    jge .skip_j_plus_1
    mov %esi, %r8
    add %r14, %r8
    subsd (%r11, %r8, 8), %xmm0
.skip_j_plus_1:
    
    # if (k > 0) s -= x[c - 1]
    test %edx, %edx
    jz .skip_k_minus_1
    mov %esi, %r8
    dec %r8
    subsd (%r11, %r8, 8), %xmm0
.skip_k_minus_1:
    
    # if (k < nz-1) s -= x[c + 1]
    mov %edx, %r8d
    inc %r8d
    cmp %r14d, %r8d
    jge .skip_k_plus_1
    mov %esi, %r8
    inc %r8
    subsd (%r11, %r8, 8), %xmm0
.skip_k_plus_1:
    
    # q[c] = s
    mov 40(%rsp), %r10
    movsd %xmm0, (%r10, %rsi, 8)
    
    inc %edx
    jmp .apply_k_loop_1
.apply_j_next_1:
    inc %ecx
    jmp .apply_j_loop_1
.apply_i_next_1:
    inc %eax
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
    xor %r11d, %r11d        # it = 0
.cg_loop:
    cmp %r15d, %r11d
    jge .cg_loop_end
    
    # ===== Apply p =====
    xor %eax, %eax          # i = 0
.apply2_i_loop:
    cmp %r12d, %eax
    jge .apply2_done
    xor %ecx, %ecx
.apply2_j_loop:
    cmp %r13d, %ecx
    jge .apply2_i_next
    xor %edx, %edx
.apply2_k_loop:
    cmp %r14d, %edx
    jge .apply2_j_next
    
    mov %eax, %esi
    imul %r13d, %esi
    add %ecx, %esi
    imul %r14d, %esi
    add %edx, %esi
    movslq %esi, %rsi
    
    movsd (%r9, %rsi, 8), %xmm0
    mulsd .L_6(%rip), %xmm0
    
    test %eax, %eax
    jz .skip2_i_minus
    mov %r13d, %edi
    imul %r14d, %edi
    mov %esi, %r8
    sub %rdi, %r8
    subsd (%r9, %r8, 8), %xmm0
.skip2_i_minus:
    
    mov %eax, %r8d
    inc %r8d
    cmp %r12d, %r8d
    jge .skip2_i_plus
    mov %r13d, %edi
    imul %r14d, %edi
    mov %esi, %r8
    add %rdi, %r8
    subsd (%r9, %r8, 8), %xmm0
.skip2_i_plus:
    
    test %ecx, %ecx
    jz .skip2_j_minus
    mov %esi, %r8
    sub %r14, %r8
    subsd (%r9, %r8, 8), %xmm0
.skip2_j_minus:
    
    mov %ecx, %r8d
    inc %r8d
    cmp %r13d, %r8d
    jge .skip2_j_plus
    mov %esi, %r8
    add %r14, %r8
    subsd (%r9, %r8, 8), %xmm0
.skip2_j_plus:
    
    test %edx, %edx
    jz .skip2_k_minus
    mov %esi, %r8
    dec %r8
    subsd (%r9, %r8, 8), %xmm0
.skip2_k_minus:
    
    mov %edx, %r8d
    inc %r8d
    cmp %r14d, %r8d
    jge .skip2_k_plus
    mov %esi, %r8
    inc %r8
    subsd (%r9, %r8, 8), %xmm0
.skip2_k_plus:
    
    movsd %xmm0, (%r10, %rsi, 8)
    
    inc %edx
    jmp .apply2_k_loop
.apply2_j_next:
    inc %ecx
    jmp .apply2_j_loop
.apply2_i_next:
    inc %eax
    jmp .apply2_i_loop
.apply2_done:
    
    # ===== Compute dot(p, q) =====
    xorpd %xmm0, %xmm0
    xor %rdx, %rdx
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
    mov 8(%rsp), %rax       # rax = x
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
    movsd 56(%rsp), 48(%rsp) # Update rr
    movsd %xmm0, 56(%rsp)    # Store beta
    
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
    
    inc %r11d
    jmp .cg_loop
    
.cg_loop_end:
    # Return rr
    movsd 48(%rsp), %xmm0
    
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
