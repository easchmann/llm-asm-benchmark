.globl mm2
.text

mm2:
    # Arguments (System V x86-64 calling convention):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # xmm0 = alpha
    # xmm1 = beta
    # r8 = tmp
    # r9 = A
    # [rsp+8] = B
    # [rsp+16] = C
    # [rsp+24] = D
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments in registers
    movq %rdi, %r12        # ni
    movq %rsi, %r13        # nj
    movq %rdx, %r14        # nk
    movq %rcx, %r15        # nl
    
    subq $32, %rsp
    movsd %xmm0, (%rsp)    # save alpha at rsp+0
    movsd %xmm1, 8(%rsp)   # save beta at rsp+8
    
    movq %r8, %rbx         # rbx = tmp
    movq %r9, %r10         # r10 = A
    movq 16(%rbp), %r11    # r11 = B
    movq 24(%rbp), %r8     # r8 = C
    movq 32(%rbp), %r9     # r9 = D
    
    # First phase: compute tmp = alpha * A * B
    # Loop over i (rows of tmp)
    xorq %rax, %rax        # i = 0
.loop_i_tmp:
    cmpq %r12, %rax
    jge .phase2_start
    
    # Loop over j (columns of tmp)
    xorq %rcx, %rcx        # j = 0
.loop_j_tmp:
    cmpq %r13, %rcx
    jge .loop_i_tmp_next
    
    # Compute tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j])
    pxor %xmm2, %xmm2      # accumulator = 0.0
    
    # Loop over k
    xorq %rdx, %rdx        # k = 0
.loop_k_tmp:
    cmpq %r14, %rdx
    jge .k_tmp_done
    
    # Load A[i][k]
    movq %rax, %rsi
    imulq %r14, %rsi
    addq %rdx, %rsi
    movsd (%r10,%rsi,8), %xmm3
    
    # Load B[k][j]
    movq %rdx, %rsi
    imulq %r13, %rsi
    addq %rcx, %rsi
    movsd (%r11,%rsi,8), %xmm4
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %rdx
    jmp .loop_k_tmp
    
.k_tmp_done:
    # Multiply by alpha
    movsd (%rsp), %xmm3    # load alpha
    mulsd %xmm3, %xmm2
    
    # Store tmp[i][j]
    movq %rax, %rsi
    imulq %r13, %rsi
    addq %rcx, %rsi
    movsd %xmm2, (%rbx,%rsi,8)
    
    incq %rcx
    jmp .loop_j_tmp
    
.loop_i_tmp_next:
    incq %rax
    jmp .loop_i_tmp
    
.phase2_start:
    # Second phase: compute D = beta * D + tmp * C
    # Loop over i (rows of D)
    xorq %rax, %rax        # i = 0
.loop_i_d:
    cmpq %r12, %rax
    jge .done
    
    # Loop over j (columns of D)
    xorq %rcx, %rcx        # j = 0
.loop_j_d:
    cmpq %r15, %rcx
    jge .loop_i_d_next
    
    # Load D[i][j]
    movq %rax, %rsi
    imulq %r15, %rsi
    addq %rcx, %rsi
    movsd (%r9,%rsi,8), %xmm2
    
    # Multiply D[i][j] by beta
    movsd 8(%rsp), %xmm3   # load beta
    mulsd %xmm3, %xmm2
    
    # Compute sum_k(tmp[i][k] * C[k][j])
    pxor %xmm4, %xmm4      # accumulator = 0.0
    
    xorq %rdx, %rdx        # k = 0
.loop_k_d:
    cmpq %r13, %rdx
    jge .k_d_done
    
    # Load tmp[i][k]
    movq %rax, %rsi
    imulq %r13, %rsi
    addq %rdx, %rsi
    movsd (%rbx,%rsi,8), %xmm5
    
    # Load C[k][j]
    movq %rdx, %rsi
    imulq %r15, %rsi
    addq %rcx, %rsi
    movsd (%r8,%rsi,8), %xmm6
    
    # Multiply and accumulate
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    incq %rdx
    jmp .loop_k_d
    
.k_d_done:
    # Add to beta * D[i][j]
    addsd %xmm4, %xmm2
    
    # Store D[i][j]
    movq %rax, %rsi
    imulq %r15, %rsi
    addq %rcx, %rsi
    movsd %xmm2, (%r9,%rsi,8)
    
    incq %rcx
    jmp .loop_j_d
    
.loop_i_d_next:
    incq %rax
    jmp .loop_i_d
    
.done:
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
