    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Arguments:
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
    # %r8 = tmp, %r9 = A
    # %xmm0 = alpha, %xmm1 = beta
    # Stack: B (7th), C (8th), D (9th)
    
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp
    
    # Load B, C, D from stack
    # Return addr at rsp+72, B at rsp+80, C at rsp+88, D at rsp+96
    movq    80(%rsp), %r12    # B
    movq    88(%rsp), %r13    # C
    movq    96(%rsp), %r14    # D
    
    movq    %rdi, %r15        # ni
    # %rsi = nj, %rdx = nk, %rcx = nl
    # %r8 = tmp, %r9 = A
    
    cmpq    $0, %r15
    jle     .L_done
    cmpq    $0, %rsi
    jle     .L_done
    cmpq    $0, %rdx
    jle     .L_done
    cmpq    $0, %rcx
    jle     .L_done
    
    # Phase 1: tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j])
    xorq    %rax, %rax        # i
.L_p1_i:
    xorq    %rdi, %rdi        # j
.L_p1_j:
    xorpd   %xmm2, %xmm2      # acc
    xorq    %rbx, %rbx        # k
.L_p1_k:
    # A[i][k] = A + (i*nk + k)*8
    imulq   %rdx, %rax, %r11  # i*nk
    addq    %rbx, %r11
    leaq    (%r9, %r11, 8), %r11
    movsd   (%r11), %xmm3
    
    # B[k][j] = B + (k*nj + j)*8
    imulq   %rsi, %rbx, %r11  # k*nj
    addq    %rdi, %r11
    leaq    (%r12, %r11, 8), %r11
    movsd   (%r11), %xmm4
    
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    
    incq    %rbx
    cmpq    %rdx, %rbx
    jne     .L_p1_k
    
    mulsd   %xmm0, %xmm2
    
    # tmp[i][j] = tmp + (i*nj + j)*8
    imulq   %rsi, %rax, %r11  # i*nj
    addq    %rdi, %r11
    leaq    (%r8, %r11, 8), %r11
    movsd   %xmm2, (%r11)
    
    incq    %rdi
    cmpq    %rsi, %rdi
    jne     .L_p1_j
    
    incq    %rax
    cmpq    %r15, %rax
    jne     .L_p1_i
    
    # Phase 2: D[i][l] = beta * D[i][l] + sum_j(tmp[i][j] * C[j][l])
    xorq    %rax, %rax        # i
.L_p2_i:
    xorq    %rdi, %rdi        # l
.L_p2_l:
    xorpd   %xmm2, %xmm2      # acc
    xorq    %rbx, %rbx        # j
.L_p2_j:
    # tmp[i][j] = tmp + (i*nj + j)*8
    imulq   %rsi, %rax, %r11  # i*nj
    addq    %rbx, %r11
    leaq    (%r8, %r11, 8), %r11
    movsd   (%r11), %xmm3
    
    # C[j][l] = C + (j*nl + l)*8
    imulq   %rcx, %rbx, %r11  # j*nl
    addq    %rdi, %r11
    leaq    (%r13, %r11, 8), %r11
    movsd   (%r11), %xmm4
    
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    
    incq    %rbx
    cmpq    %rsi, %rbx
    jne     .L_p2_j
    
    # D[i][l] = D + (i*nl + l)*8
    imulq   %rcx, %rax, %r11  # i*nl
    addq    %rdi, %r11
    leaq    (%r14, %r11, 8), %r11
    movsd   (%r11), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r11)
    
    incq    %rdi
    cmpq    %rcx, %rdi
    jne     .L_p2_l
    
    incq    %rax
    cmpq    %r15, %rax
    jne     .L_p2_i
    
.L_done:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size mm2, .-mm2
