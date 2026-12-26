.globl mm2
mm2:
    # Arguments (System V AMD64 calling convention):
    # rdi: ni
    # rsi: nj
    # rdx: nk
    # rcx: nl
    # xmm0: alpha (double)
    # xmm1: beta (double)
    # 8(%rsp): tmp (pointer)
    # 16(%rsp): A (pointer)
    # 24(%rsp): B (pointer)
    # 32(%rsp): C (pointer)
    # 40(%rsp): D (pointer)
    
    push %rbp
    mov %rsp, %rbp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # Load pointers from stack
    mov 16(%rbp), %rbx  # tmp
    mov 24(%rbp), %r12  # A
    mov 32(%rbp), %r13  # B
    mov 40(%rbp), %r14  # C
    mov 48(%rbp), %r8   # D
    
    # Step 1: Compute tmp = A * B (ni x nk) * (nk x nj) = (ni x nj)
    xor %r9, %r9        # i = 0
.L_ab_loop_i:
    cmp %rdi, %r9
    jge .L_ab_done
    
    xor %r10, %r10      # j = 0
.L_ab_loop_j:
    cmp %rsi, %r10
    jge .L_ab_next_i
    
    xorpd %xmm2, %xmm2  # accumulator = 0.0
    
    xor %r11, %r11      # k = 0
.L_ab_loop_k:
    cmp %rdx, %r11
    jge .L_ab_sum_done
    
    # Load A[i*nk + k]
    mov %r9, %rax
    imul %rdx, %rax
    add %r11, %rax
    movsd (%r12, %rax, 8), %xmm3
    
    # Load B[k*nj + j]
    mov %r11, %rax
    imul %rsi, %rax
    add %r10, %rax
    movsd (%r13, %rax, 8), %xmm4
    
    # Accumulate: xmm2 += A[i,k] * B[k,j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r11
    jmp .L_ab_loop_k
    
.L_ab_sum_done:
    # Store tmp[i*nj + j]
    mov %r9, %rax
    imul %rsi, %rax
    add %r10, %rax
    movsd %xmm2, (%rbx, %rax, 8)
    
    inc %r10
    jmp .L_ab_loop_j
    
.L_ab_next_i:
    inc %r9
    jmp .L_ab_loop_i
    
.L_ab_done:
    
    # Step 2: Compute D = alpha * (tmp * C) + beta * D
    # (ni x nj) * (nj x nl) = (ni x nl)
    xor %r9, %r9        # i = 0
.L_cd_loop_i:
    cmp %rdi, %r9
    jge .L_cd_done
    
    xor %r10, %r10      # l = 0
.L_cd_loop_l:
    cmp %rcx, %r10
    jge .L_cd_next_i
    
    xorpd %xmm2, %xmm2  # accumulator = 0.0
    
    xor %r11, %r11      # j = 0
.L_cd_loop_j:
    cmp %rsi, %r11
    jge .L_cd_sum_done
    
    # Load tmp[i*nj + j]
    mov %r9, %rax
    imul %rsi, %rax
    add %r11, %rax
    movsd (%rbx, %rax, 8), %xmm3
    
    # Load C[j*nl + l]
    mov %r11, %rax
    imul %rcx, %rax
    add %r10, %rax
    movsd (%r14, %rax, 8), %xmm4
    
    # Accumulate: xmm2 += tmp[i,j] * C[j,l]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r11
    jmp .L_cd_loop_j
    
.L_cd_sum_done:
    # Compute D[i*nl + l] = alpha * (tmp*C)[i,l] + beta * D[i,l]
    mov %r9, %rax
    imul %rcx, %rax
    add %r10, %rax
    
    # Load old D[i*nl + l]
    movsd (%r8, %rax, 8), %xmm3
    
    # xmm2 now holds (tmp*C)[i,l]
    # Compute: alpha * xmm2 + beta * xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4  # xmm4 = alpha * result
    
    movsd %xmm3, %xmm5
    mulsd %xmm1, %xmm5  # xmm5 = beta * old_D
    
    addsd %xmm5, %xmm4  # xmm4 = alpha * result + beta * old_D
    
    # Store result in D[i*nl + l]
    movsd %xmm4, (%r8, %rax, 8)
    
    inc %r10
    jmp .L_cd_loop_l
    
.L_cd_next_i:
    inc %r9
    jmp .L_cd_loop_i
    
.L_cd_done:
    
    # Restore callee-saved registers
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
