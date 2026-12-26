.globl mm2
mm2:
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # [rsp+24] = B, [rsp+32] = C, [rsp+40] = D (after pushes)
    
    # Save nl in r10 since we'll overwrite rcx
    movq %rcx, %r10
    
    # Phase 1: tmp = alpha * A * B
    xorq %r11, %r11             # i = 0
.L_i_tmp:
    cmpq %rdi, %r11
    jge .L_done_tmp
    
    xorq %r12, %r12             # j = 0
.L_j_tmp:
    cmpq %rsi, %r12
    jge .L_i_tmp_next
    
    xorpd %xmm2, %xmm2          # accum = 0.0
    xorq %rax, %rax             # k = 0
.L_k_tmp:
    cmpq %rdx, %rax
    jge .L_k_tmp_done
    
    # A[i*nk + k]
    movq %r11, %rcx
    imulq %rdx, %rcx
    addq %rax, %rcx
    movsd (%r9,%rcx,8), %xmm3
    
    # B[k*nj + j]
    movq %rax, %rcx
    imulq %rsi, %rcx
    addq %r12, %rcx
    movq 24(%rsp), %r13
    movsd (%r13,%rcx,8), %xmm4
    
    # tmp_accum += alpha * A[i,k] * B[k,j]
    mulsd %xmm0, %xmm3
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %rax
    jmp .L_k_tmp
    
.L_k_tmp_done:
    # Store tmp[i*nj + j]
    movq %r11, %rcx
    imulq %rsi, %rcx
    addq %r12, %rcx
    movsd %xmm2, (%r8,%rcx,8)
    
    incq %r12
    jmp .L_j_tmp
    
.L_i_tmp_next:
    incq %r11
    jmp .L_i_tmp
    
.L_done_tmp:
    # Phase 2: D = beta * D + tmp * C
    xorq %r11, %r11             # i = 0
.L_i_d:
    cmpq %rdi, %r11
    jge .L_done_d
    
    xorq %r12, %r12             # j = 0
.L_j_d:
    cmpq %r10, %r12
    jge .L_i_d_next
    
    # Load D[i*nl + j]
    movq %r11, %rax
    imulq %r10, %rax
    addq %r12, %rax
    movq 40(%rsp), %r13
    movsd (%r13,%rax,8), %xmm2
    
    # D[i,j] *= beta
    mulsd %xmm1, %xmm2
    
    # Add tmp * C
    xorq %rax, %rax             # k = 0
.L_k_d:
    cmpq %rsi, %rax
    jge .L_k_d_done
    
    # tmp[i*nj + k]
    movq %r11, %rcx
    imulq %rsi, %rcx
    addq %rax, %rcx
    movsd (%r8,%rcx,8), %xmm3
    
    # C[k*nl + j]
    movq %rax, %rcx
    imulq %r10, %rcx
    addq %r12, %rcx
    movq 32(%rsp), %r13
    movsd (%r13,%rcx,8), %xmm4
    
    # D[i,j] += tmp[i,k] * C[k,j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %rax
    jmp .L_k_d
    
.L_k_d_done:
    # Store D[i*nl + j]
    movq %r11, %rax
    imulq %r10, %rax
    addq %r12, %rax
    movq 40(%rsp), %r13
    movsd %xmm2, (%r13,%rax,8)
    
    incq %r12
    jmp .L_j_d
    
.L_i_d_next:
    incq %r11
    jmp .L_i_d
    
.L_done_d:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    ret
