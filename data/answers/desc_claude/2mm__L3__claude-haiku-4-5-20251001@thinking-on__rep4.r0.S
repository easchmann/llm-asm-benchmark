.globl mm2
mm2:
    # Arguments (System V AMD64 calling convention):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # xmm0 = alpha
    # xmm1 = beta
    # r8 = tmp (ni x nj matrix)
    # r9 = A (ni x nk matrix)
    # [rsp+8] = B (nk x nj matrix)
    # [rsp+16] = C (nj x nl matrix)
    # [rsp+24] = D (ni x nl matrix)
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Load pointers from stack
    # After 5 pushes (40 bytes), original arguments shift:
    # B is at 48(%rsp), C is at 56(%rsp), D is at 64(%rsp)
    mov 48(%rsp), %r10   # r10 = B
    mov 56(%rsp), %r11   # r11 = C
    mov 64(%rsp), %r12   # r12 = D
    
    # Step 1: Scale D by beta
    # D[i*nl + l] *= beta for all (i, l)
    xor %r13, %r13      # i = 0
.L_scale_D_i:
    cmp %rdi, %r13
    jge .L_scale_D_done
    
    xor %r14, %r14      # l = 0
.L_scale_D_l:
    cmp %rcx, %r14
    jge .L_scale_D_i_next
    
    # Compute D[i*nl + l] index
    mov %r13, %rax
    imul %rcx, %rax     # rax = i * nl
    add %r14, %rax      # rax = i * nl + l
    movsd (%r12, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r12, %rax, 8)
    
    inc %r14
    jmp .L_scale_D_l
    
.L_scale_D_i_next:
    inc %r13
    jmp .L_scale_D_i
    
.L_scale_D_done:
    
    # Step 2: Compute tmp = alpha * A * B
    # tmp[i*nj + j] = alpha * sum(A[i*nk + k] * B[k*nj + j] for k in 0..nk-1)
    xor %r13, %r13      # i = 0
.L_tmp_i:
    cmp %rdi, %r13
    jge .L_tmp_done
    
    xor %r14, %r14      # j = 0
.L_tmp_j:
    cmp %rsi, %r14
    jge .L_tmp_i_next
    
    xorpd %xmm2, %xmm2  # sum = 0.0
    xor %r15, %r15      # k = 0
.L_tmp_k:
    cmp %rdx, %r15
    jge .L_tmp_k_done
    
    # Load A[i*nk + k]
    mov %r13, %rax
    imul %rdx, %rax     # rax = i * nk
    add %r15, %rax      # rax = i * nk + k
    movsd (%r9, %rax, 8), %xmm3
    
    # Load B[k*nj + j]
    mov %r15, %rbx
    imul %rsi, %rbx     # rbx = k * nj
    add %r14, %rbx      # rbx = k * nj + j
    movsd (%r10, %rbx, 8), %xmm4
    
    # Accumulate: sum += A[i][k] * B[k][j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp .L_tmp_k
    
.L_tmp_k_done:
    # tmp[i*nj + j] = alpha * sum
    mulsd %xmm0, %xmm2
    mov %r13, %rax
    imul %rsi, %rax     # rax = i * nj
    add %r14, %rax      # rax = i * nj + j
    movsd %xmm2, (%r8, %rax, 8)
    
    inc %r14
    jmp .L_tmp_j
    
.L_tmp_i_next:
    inc %r13
    jmp .L_tmp_i
    
.L_tmp_done:
    
    # Step 3: Add tmp * C to D
    # D[i*nl + l] += sum(tmp[i*nj + j] * C[j*nl + l] for j in 0..nj-1)
    xor %r13, %r13      # i = 0
.L_add_i:
    cmp %rdi, %r13
    jge .L_add_done
    
    xor %r15, %r15      # l = 0
.L_add_l:
    cmp %rcx, %r15
    jge .L_add_i_next
    
    xorpd %xmm2, %xmm2  # sum = 0.0
    xor %r14, %r14      # j = 0
.L_add_j:
    cmp %rsi, %r14
    jge .L_add_j_done
    
    # Load tmp[i*nj + j]
    mov %r13, %rax
    imul %rsi, %rax     # rax = i * nj
    add %r14, %rax      # rax = i * nj + j
    movsd (%r8, %rax, 8), %xmm3
    
    # Load C[j*nl + l]
    mov %r14, %rbx
    imul %rcx, %rbx     # rbx = j * nl
    add %r15, %rbx      # rbx = j * nl + l
    movsd (%r11, %rbx, 8), %xmm4
    
    # Accumulate: sum += tmp[i][j] * C[j][l]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r14
    jmp .L_add_j
    
.L_add_j_done:
    # D[i*nl + l] += sum
    mov %r13, %rax
    imul %rcx, %rax     # rax = i * nl
    add %r15, %rax      # rax = i * nl + l
    movsd (%r12, %rax, 8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r12, %rax, 8)
    
    inc %r15
    jmp .L_add_l
    
.L_add_i_next:
    inc %r13
    jmp .L_add_i
    
.L_add_done:
    
    # Restore callee-saved registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
