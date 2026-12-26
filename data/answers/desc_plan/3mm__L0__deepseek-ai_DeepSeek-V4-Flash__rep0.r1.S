    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %rbx          # rbx = ni
    movq %rsi, %rbp          # rbp = nj
    movq %rdx, %r12          # r12 = nk
    movq %rcx, %r13          # r13 = nl
    movq %r8,  %r14          # r14 = nm
    movq %r9,  %r15          # r15 = E

    # Load pointers from stack
    movq 8(%rsp), %r8        # r8 = A
    movq 16(%rsp), %r9       # r9 = B
    movq 24(%rsp), %r10      # r10 = F
    movq 32(%rsp), %r11      # r11 = C
    movq 40(%rsp), %rdi      # rdi = D
    movq 48(%rsp), %rsi      # rsi = G

    # ==========================================================
    # Block 1: E = A * B  (ni x nk) x (nk x nj) -> ni x nj
    # ==========================================================
    movq $0, %rax            # i = 0
.L1_outer:
    cmpq %rbx, %rax
    jge .L1_done
    
    # A_row = A + i*nk*8
    movq %rax, %rcx
    imulq %r12, %rcx
    shlq $3, %rcx
    movq %r8, %rdx
    addq %rcx, %rdx          # rdx = A[i]
    
    # E_row = E + i*nj*8
    movq %rax, %rcx
    imulq %rbp, %rcx
    shlq $3, %rcx
    movq %r15, %rsi
    addq %rcx, %rsi          # rsi = E[i]
    
    # Loop j
    movq $0, %rdi            # j
.L1_j:
    cmpq %rbp, %rdi
    jge .L1_next_i
    
    # E[i][j] = sum_k A[i][k]*B[k][j]
    xorpd %xmm0, %xmm0
    movq $0, %rcx            # k
.L1_k:
    cmpq %r12, %rcx
    jge .L1_store
    
    movsd (%rdx,%rcx,8), %xmm1      # A[i][k]
    # B[k][j] = B + k*nj*8 + j*8
    movq %rcx, %r11
    imulq %rbp, %r11
    shlq $3, %r11
    addq %rdi, %r11
    movsd (%r9,%r11), %xmm2          # B[k][j]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    
    incq %rcx
    jmp .L1_k
    
.L1_store:
    movsd %xmm0, (%rsi,%rdi)
    incq %rdi
    jmp .L1_j
    
.L1_next_i:
    incq %rax
    jmp .L1_outer
.L1_done:

    # ==========================================================
    # Block 2: F = C * D  (nj x nm) x (nm x nl) -> nj x nl
    # ==========================================================
    # r11 = C base, rdi = D base (but rdi was used as j counter in Block 1)
    # Reload D
    movq 40(%rsp), %rdi     # D
    movq $0, %rax            # i
.L2_outer:
    cmpq %rbp, %rax
    jge .L2_done
    
    # C_row = C + i*nm*8
    movq %rax, %rcx
    imulq %r14, %rcx
    shlq $3, %rcx
    leaq (%r11,%rcx), %rdx   # rdx = C[i]
    
    # F_row = F + i*nl*8
    movq %rax, %rcx
    imulq %r13, %rcx
    shlq $3, %rcx
    leaq (%r10,%rcx), %rsi   # rsi = F[i]
    
    # Loop j (over nl)
    movq $0, %r8             # j
.L2_j:
    cmpq %r13, %r8
    jge .L2_next_i
    
    xorpd %xmm0, %xmm0
    movq $0, %rcx            # k
.L2_k:
    cmpq %r14, %rcx
    jge .L2_store
    
    movsd (%rdx,%rcx,8), %xmm1      # C[i][k]
    # D[k][j] = D + k*nl*8 + j*8
    movq %rcx, %r11
    imulq %r13, %r11
    shlq $3, %r11
    addq %r8, %r11
    movsd (%rdi,%r11), %xmm2        # D[k][j]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    
    incq %rcx
    jmp .L2_k
    
.L2_store:
    movsd %xmm0, (%rsi,%r8)
    incq %r8
    jmp .L2_j
    
.L2_next_i:
    incq %rax
    jmp .L2_outer
.L2_done:

    # ==========================================================
    # Block 3: G = E * F  (ni x nj) x (nj x nl) -> ni x nl
    # ==========================================================
    # r15 = E, r10 = F, rsi = G
    movq $0, %rax            # i
.L3_outer:
    cmpq %rbx, %rax
    jge .L3_done
    
    # E_row = E + i*nj*8
    movq %rax, %rcx
    imulq %rbp, %rcx
    shlq $3, %rcx
    leaq (%r15,%rcx), %rdx   # rdx = E[i]
    
    # G_row = G + i*nl*8
    movq %rax, %rcx
    imulq %r13, %rcx
    shlq $3, %rcx
    movq 48(%rsp), %r8       # G base
    leaq (%r8,%rcx), %r9     # r9 = G[i]
    
    # Loop j (over nl)
    movq $0, %rdi            # j
.L3_j:
    cmpq %r13, %rdi
    jge .L3_next_i
    
    xorpd %xmm0, %xmm0
    movq $0, %rcx            # k
.L3_k:
    cmpq %rbp, %rcx
    jge .L3_store
    
    movsd (%rdx,%rcx,8), %xmm1      # E[i][k]
    # F[k][j] = F + k*nl*8 + j*8
    movq %rcx, %r11
    imulq %r13, %r11
    shlq $3, %r11
    addq %rdi, %r11
    movsd (%r10,%r11), %xmm2        # F[k][j]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    
    incq %rcx
    jmp .L3_k
    
.L3_store:
    movsd %xmm0, (%r9,%rdi)
    incq %rdi
    jmp .L3_j
    
.L3_next_i:
    incq %rax
    jmp .L3_outer
.L3_done:

    # Restore registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm3, .-mm3
