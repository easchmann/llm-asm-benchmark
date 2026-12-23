.text
.globl mm3
.type mm3, @function
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Save all arguments to known registers
    movq    %rdi, %r12          # r12 = ni
    movq    %rsi, %r13          # r13 = nj
    movq    %rdx, %r14          # r14 = nk
    movq    %rcx, %r15          # r15 = nl
    movq    %r8,  %r10          # r10 = nm
    # r9 = E (keep)
    
    # Load pointers from stack
    movq    8(%rbp),  %r11      # A
    movq    16(%rbp), %rax      # B -> rax temporarily
    movq    %rax, %r8           # r8 = B
    movq    24(%rbp), %rax      # C
    movq    32(%rbp), %rdx      # F
    movq    40(%rbp), %rcx      # D
    movq    48(%rbp), %rsi      # G (rsi was nj, but saved to r13)
    
    # ============================================
    # Step 1: E = A * B  (ni x nj)
    # E[i][j] = sum_k A[i][k] * B[k][j]
    # A: r11, B: r8, E: r9
    # ni: r12, nj: r13, nk: r14
    # ============================================
    movl    $0, %edi            # i = 0
    
.L1_i_check:
    cmpq    %r12, %rdi
    je      .L1_done
    
.L1_j_loop:
    movl    $0, %ebx            # j = 0
    
.L1_j_check:
    cmpq    %r13, %rbx
    je      .L1_next_i
    
    pxor    %xmm0, %xmm0        # sum = 0
    movl    $0, %edx            # k = 0
    
.L1_k_loop:
    cmpq    %r14, %rdx
    je      .L1_store_E
    
    # Load A[i*nk + k]
    movq    %rdi, %rax
    imulq   %r14, %rax          # rax = i * nk
    addq    %rdx, %rax          # rax = i*nk + k
    movsd   8(%r11, %rax, 8), %xmm1    # A[i][k] -- wait, A is a pointer, so A + (i*nk+k)*8
    # Actually: A[i*nk+k] is at address r11 + (i*nk+k)*8
    # So: movsd (%r11, %rax, 8) would be r11 + rax*8. But rax is already the index.
    # I need: r11 + rax * 8. But I have rax as the linear index.
    # So I should do: movsd (%r11, %rax, 8) if rax is the byte offset / 8... 
    # No. If rax = i*nk + k (the element index), then the address is r11 + rax*8.
    # I can do: leaq or just use: movsd (%r11, %rax, 8) -- this computes r11 + rax*8. Yes!
    
    # Wait, but I already did the add. Let me redo:
    # movq %rdi, %rax; imulq %r14, %rax; addq %rdx, %rax
    # Now rax = i*nk + k. Address = r11 + rax*8.
    # So: movsd (%r11, %rax, 8), %xmm1
    # But I already wrote it as 8(%r11, %rax, 8) which is r11 + 8 + rax*8. That's wrong.
    # Let me fix: it should be (%r11, %rax, 8)
    
    # Let me redo this properly:
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    movsd   (%r11, %rax, 8), %xmm1
    
    # Load B[k*nj + j]
    movq    %rdx, %rax
    imulq   %r13, %rax
    addq    %rbx, %rax
    movsd   (%r8, %rax, 8), %xmm2
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %rdx
    jmp     .L1_k_loop
    
.L1_store_E:
    # E[i*nj + j] = xmm0
    movq    %rdi, %rax
    imulq   %r13, %rax
    addq    %rbx, %rax
    movsd   %xmm0, (%r9, %rax, 8)
    
    incq    %rbx
    jmp     .L1_j_check
    
.L1_next_i:
    incq    %rdi
    jmp     .L1_i_check
    
.L1_done:
    # ============================================
    # Step 2: F = C * D  (nj x nl)
    # F[i][j] = sum_m C[i][m] * D[m][j]
    # C: rax (reload), D: rcx, F: rdx
    # nj: r13, nl: r15, nm: r10
    # ============================================
    movq    24(%rbp), %rax      # C
    # Use rax as C pointer. D in rcx, F in rdx.
    
    movl    $0, %edi            # i = 0
    
.L2_i_check:
    cmpq    %r13, %rdi
    je      .L2_done
    
.L2_j_loop:
    movl    $0, %ebx            # j = 0
    
.L2_j_check:
    cmpq    %r15, %rbx
    je      .L2_next_i
    
    pxor    %xmm0, %xmm0        # sum = 0
    movl    $0, %edx            # m = 0
    
.L2_m_loop:
    cmpq    %r10, %rdx
    je      .L2_store_F
    
    # C[i*nm + m]
    movq    %rdi, %r8           # r8 = i
    imulq   %r10, %r8           # r8 = i * nm
    addq    %rdx, %r8           # r8 = i*nm + m
    movsd   (%rax, %r8, 8), %xmm1
    
    # D[m*nl + j]
    movq    %rdx, %r8
    imulq   %r15, %r8           # r8 = m * nl
    addq    %rbx, %r8           # r8 = m*nl + j
    movsd   (%rcx, %r8, 8), %xmm2
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %rdx
    jmp     .L2_m_loop
    
.L2_store_F:
    # F[i*nl + j] = xmm0
    movq    %rdi, %r8
    imulq   %r15, %r8
    addq    %rbx, %r8
    movsd   %xmm0, (%rdx, %r8, 8)
    
    incq    %rbx
    jmp     .L2_j_check
    
.L2_next_i:
    incq    %rdi
    jmp     .L2_i_check
    
.L2_done:
    # ============================================
    # Step 3: G = E * F  (ni x nl)
    # G[i][j] = sum_n E[i][n] * F[n][j]
    # E: r9, F: rdx, G: rsi
    # ni: r12, nj: r13, nl: r15
    # ============================================
    movl    $0, %edi            # i = 0
    
.L3_i_check:
    cmpq    %r12, %rdi
    je      .L3_done
    
.L3_j_loop:
    movl    $0, %ebx            # j = 0
    
.L3_j_check:
    cmpq    %r15, %rbx
    je      .L3_next_i
    
    pxor    %xmm0, %xmm0        # sum = 0
    movl    $0, %edx            # n = 0
    
.L3_n_loop:
    cmpq    %r13, %rdx
    je      .L3_store_G
    
    # E[i*nj + n]
    movq    %rdi, %r8
    imulq   %r13, %r8
    addq    %rdx, %r8
    movsd   (%r9, %r8, 8), %xmm1
    
    # F[n*nl + j]
    movq    %rdx, %r8
    imulq   %r15, %r8
    addq    %rbx, %r8
    movsd   (%rdx, %r8, 8), %xmm2
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %rdx
    jmp     .L3_n_loop
    
.L3_store_G:
    # G[i*nl + j] = xmm0
    movq    %rdi, %r8
    imulq   %r15, %r8
    addq    %rbx, %r8
    movsd   %xmm0, (%rsi, %r8, 8)
    
    incq    %rbx
    jmp     .L3_j_check
    
.L3_next_i:
    incq    %rdi
    jmp     .L3_i_check
    
.L3_done:
    # Epilogue
    addq    $56, %rsp
    popq    %rbp
    ret

.size mm3, .-mm3
