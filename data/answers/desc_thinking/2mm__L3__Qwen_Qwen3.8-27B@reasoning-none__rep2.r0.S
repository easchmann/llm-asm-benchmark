    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %rdi
    subq    $8, %rsp
    
    # Save arguments
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # nl
    # r8 = tmp, r9 = A, xmm0 = alpha, xmm1 = beta
    movq    40(%rbp), %r10   # B
    movq    48(%rbp), %r11   # C
    movq    56(%rbp), %rbx   # D
    
    # Check dimensions
    testq   %r12, %r12
    jle     .L_done
    testq   %r13, %r13
    jle     .L_done
    testq   %r14, %r14
    jle     .L_done
    testq   %r15, %r15
    jle     .L_done
    
    # Phase 1: tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j])
    xorq    %rax, %rax
.L_p1_i:
    xorq    %rcx, %rcx
.L_p1_j:
    xorq    %rdx, %rdx
    xorpd   %xmm2, %xmm2
.L_p1_k:
    # A[i][k] at A + (i*nk + k)*8
    imulq   %r14, %rax, %rdi
    addq    %rdx, %rdi
    leaq    (%r9, %rdi, 8), %rdi
    movsd   (%rdi), %xmm3
    
    # B[k][j] at B + (k*nj + j)*8
    imulq   %r13, %rdx, %rdi
    addq    %rcx, %rdi
    leaq    (%r10, %rdi, 8), %rdi
    movsd   (%rdi), %xmm4
    
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    
    incq    %rdx
    cmpq    %r14, %rdx
    jne     .L_p1_k
    
    # Multiply by alpha
    mulsd   %xmm0, %xmm2
    
    # Store tmp[i][j] at tmp + (i*nj + j)*8
    imulq   %r13, %rax, %rdi
    addq    %rcx, %rdi
    leaq    (%r8, %rdi, 8), %rdi
    movsd   %xmm2, (%rdi)
    
    incq    %rcx
    cmpq    %r13, %rcx
    jne     .L_p1_j
    
    incq    %rax
    cmpq    %r12, %rax
    jne     .L_p1_i
    
    # Phase 2: D[i][l] = beta * D[i][l] + sum_j(tmp[i][j] * C[j][l])
    # D: ni x nl, tmp: ni x nj, C: nj x nl
    xorq    %rax, %rax
.L_p2_i:
    xorq    %rdx, %rdx      # l = 0
.L_p2_l:
    xorq    %rcx, %rcx      # j = 0
    xorpd   %xmm2, %xmm2    # sum = 0
.L_p2_j:
    # tmp[i][j] at tmp + (i*nj + j)*8
    imulq   %r13, %rax, %rdi
    addq    %rcx, %rdi
    leaq    (%r8, %rdi, 8), %rdi
    movsd   (%rdi), %xmm3
    
    # C[j][l] at C + (j*nl + l)*8
    imulq   %r15, %rcx, %rdi
    addq    %rdx, %rdi
    leaq    (%r11, %rdi, 8), %rdi
    movsd   (%rdi), %xmm4
    
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    
    incq    %rcx
    cmpq    %r13, %rcx
    jne     .L_p2_j
    
    # D[i][l] = beta * D[i][l] + sum
    # Load D[i][l] at D + (i*nl + l)*8
    imulq   %r15, %rax, %rdi
    addq    %rdx, %rdi
    leaq    (%rbx, %rdi, 8), %rdi
    movsd   (%rdi), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdi)
    
    incq    %rdx
    cmpq    %r15, %rdx
    jne     .L_p2_l
    
    incq    %rax
    cmpq    %r12, %rax
    jne     .L_p2_i
    
.L_done:
    addq    $8, %rsp
    popq    %rdi
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
