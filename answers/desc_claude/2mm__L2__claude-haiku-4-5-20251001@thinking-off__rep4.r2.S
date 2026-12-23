.globl mm2
.text

mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $40, %rsp
    
    # Arguments (System V AMD64 ABI):
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl
    # xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A
    # [rbp+16]=B, [rbp+24]=C, [rbp+32]=D
    
    movq %rdi, %r12          # r12 = ni
    movq %rsi, %r13          # r13 = nj
    movq %rdx, %r14          # r14 = nk
    movq %rcx, %r15          # r15 = nl
    movsd %xmm0, (%rsp)      # [rsp] = alpha
    movsd %xmm1, 8(%rsp)     # [rsp+8] = beta
    movq %r8, 16(%rsp)       # [rsp+16] = tmp
    movq %r9, 24(%rsp)       # [rsp+24] = A
    movq 16(%rbp), %r8       # r8 = B
    movq 24(%rbp), %r9       # r9 = C
    movq 32(%rbp), %r10      # r10 = D
    movq %r10, 32(%rsp)      # [rsp+32] = D
    
    # Phase 1: tmp = alpha * A * B
    xorq %r11, %r11          # i = 0
.L_i_ab:
    cmpq %r12, %r11
    jge .L_i_ab_done
    
    xorq %r10, %r10          # j = 0
.L_j_ab:
    cmpq %r13, %r10
    jge .L_j_ab_done
    
    pxor %xmm2, %xmm2        # accumulator = 0
    xorq %rcx, %rcx          # k = 0
.L_k_ab:
    cmpq %r14, %rcx
    jge .L_k_ab_done
    
    movq %r11, %rax
    imulq %r14, %rax
    addq %rcx, %rax
    movq 24(%rsp), %rbx      # rbx = A
    movsd (%rbx,%rax,8), %xmm3    # A[i*nk+k]
    
    movq %rcx, %rax
    imulq %r13, %rax
    addq %r10, %rax
    movsd (%r8,%rax,8), %xmm4         # B[k*nj+j]
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    incq %rcx
    jmp .L_k_ab
.L_k_ab_done:
    
    mulsd (%rsp), %xmm2               # multiply by alpha
    movq %r11, %rax
    imulq %r13, %rax
    addq %r10, %rax
    movq 16(%rsp), %rbx      # rbx = tmp
    movsd %xmm2, (%rbx,%rax,8)   # tmp[i*nj+j]
    
    incq %r10
    jmp .L_j_ab
.L_j_ab_done:
    incq %r11
    jmp .L_i_ab
.L_i_ab_done:
    
    # Phase 2: D = tmp * C + beta * D
    xorq %r11, %r11          # i = 0
.L_i_final:
    cmpq %r12, %r11
    jge .L_i_final_done
    
    xorq %r10, %r10          # l = 0
.L_l_final:
    cmpq %r15, %r10
    jge .L_l_final_done
    
    pxor %xmm2, %xmm2        # accumulator = 0
    xorq %rcx, %rcx          # j = 0
.L_j_final:
    cmpq %r13, %rcx
    jge .L_j_final_done
    
    movq %r11, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movq 16(%rsp), %rbx      # rbx = tmp
    movsd (%rbx,%rax,8), %xmm3    # tmp[i*nj+j]
    
    movq %rcx, %rax
    imulq %r15, %rax
    addq %r10, %rax
    movsd (%r9,%rax,8), %xmm4         # C[j*nl+l]
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    incq %rcx
    jmp .L_j_final
.L_j_final_done:
    
    movq %r11, %rax
    imulq %r15, %rax
    addq %r10, %rax
    movq 32(%rsp), %rcx
    movsd (%rcx,%rax,8), %xmm3        # D[i*nl+l]
    mulsd 8(%rsp), %xmm3              # multiply by beta
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rcx,%rax,8)        # D[i*nl+l] = result
    
    incq %r10
    jmp .L_l_final
.L_l_final_done:
    incq %r11
    jmp .L_i_final
.L_i_final_done:
    
    addq $40, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq
