.section .text
.globl mm3
.type mm3, @function

mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Stack layout after prologue:
    # 8(%rbp)   = A
    # 16(%rbp)  = B
    # 24(%rbp)  = F
    # 32(%rbp)  = C
    # 40(%rbp)  = D
    # 48(%rbp)  = G
    
    # Store params that need saving
    # rdi = ni (save in r12)
    # rsi = nj (save in r13)
    # rdx = nk (save in r14)
    # rcx = nl (save in r15)
    # r8  = nm (save in rbx)
    # r9  = E  (save on stack)
    
    movq %rdi, %r12     # r12 = ni
    movq %rsi, %r13     # r13 = nj
    movq %rdx, %r14     # r14 = nk
    movq %rcx, %r15     # r15 = nl
    movq %r8, %rbx      # rbx = nm
    movq %r9, -8(%rsp)  # save E on stack
    
    # ===== Phase 1: E = A * B =====
    # E[i*nj+j] = sum_k A[i*nk+k] * B[k*nj+j]
    # ni rows, nj cols, inner k over nk
    
    movq $0, %r10           # i
.L1_i:
    cmpq %r12, %r10
    jge .L1_done
    
    movq $0, %r11           # j
.L1_j:
    cmpq %r13, %r11
    jge .L1_j_done
    
    # Compute E[i*nj+j] address
    movq %r10, %rax
    imulq %r13, %rax
    addq %r11, %rax
    leaq (%rax,%rax,8), %rdx
    addq -8(%rsp), %rdx      # rdx = &E[i,j]
    
    # A[i,:] base
    movq 8(%rbp), %rsi
    movq %r10, %rax
    imulq %r14, %rax
    leaq (%rsi,%rax,8), %rsi # rsi = &A[i,0]
    
    # B[:,j] base
    movq 16(%rbp), %rdi
    leaq (%rdi,%r11,8), %rdi # rdi = &B[0,j]
    
    xorps %xmm0, %xmm0       # sum = 0
    movq $0, %rcx
.L1_k:
    cmpq %r14, %rcx
    jge .L1_k_done
    
    movsd (%rsi), %xmm1      # A[i,k]
    movsd (%rdi), %xmm2      # B[k,j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    addq $8, %rsi
    addq %r13, %rdi
    addq %r13, %rdi
    addq %r13, %rdi
    addq %r13, %rdi
    addq %r13, %rdi
    addq %r13, %rdi
    addq %r13, %rdi
    addq %r13, %rdi          # rdi += nj*8  (B stride = nj)
    
    incq %rcx
    jmp .L1_k
.L1_k_done:
    movsd %xmm0, (%rdx)
    
    incq %r11
    jmp .L1_j
.L1_j_done:
    incq %r10
    jmp .L1_i
.L1_done:

    # ===== Phase 2: F = C * D =====
    # F[i*nl+j] = sum_k C[i*nm+k] * D[k*nl+j]
    # nj rows, nl cols, inner k over nm
    
    movq $0, %r10           # i (row, limit = nj)
.L2_i:
    cmpq %r13, %r10
    jge .L2_done
    
    movq $0, %r11           # j (col, limit = nl)
.L2_j:
    cmpq %r15, %r11
    jge .L2_j_done
    
    # F[i*nl+j] address
    movq %r10, %rax
    imulq %r15, %rax
    addq %r11, %rax
    leaq (%rax,%rax,8), %rdx
    addq 24(%rbp), %rdx      # rdx = &F[i,j]
    
    # C[i,:] base
    movq 32(%rbp), %rsi
    movq %r10, %rax
    imulq %rbx, %rax         # rbx = nm
    leaq (%rsi,%rax,8), %rsi
    
    # D[:,j] base
    movq 40(%rbp), %rdi
    leaq (%rdi,%r11,8), %rdi
    
    xorps %xmm0, %xmm0
    movq $0, %rcx
.L2_k:
    cmpq %rbx, %rcx
    jge .L2_k_done
    
    movsd (%rsi), %xmm1
    movsd (%rdi), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    addq $8, %rsi
    # rdi += nl*8
    addq %r15, %rdi
    addq %r15, %rdi
    addq %r15, %rdi
    addq %r15, %rdi
    addq %r15, %rdi
    addq %r15, %rdi
    addq %r15, %rdi
    addq %r15, %rdi
    
    incq %rcx
    jmp .L2_k
.L2_k_done:
    movsd %xmm0, (%rdx)
    
    incq %r11
    jmp .L2_j
.L2_j_done:
    incq %r10
    jmp .L2_i
.L2_done:

    # ===== Phase 3: G = E * F =====
    # G[i*nl+j] = sum_k E[i*nj+k] * F[k*nl+j]
    # ni rows, nl cols, inner k over nj
    
    movq $0, %r10           # i (limit = ni)
.L3_i:
    cmpq %r12, %r10
    jge .L3_done
    
    movq $0, %r11           # j (limit = nl)
.L3_j:
    cmpq %r15, %r11
    jge .L3_j_done
    
    # G[i*nl+j] address
    movq %r10, %rax
    imulq %r15, %rax
    addq %r11, %rax
    leaq (%rax,%rax,8), %rdx
    addq 48(%rbp), %rdx      # rdx = &G[i,j]
    
    # E[i,:] base
    movq -8(%rsp), %rsi      # E
    movq %r10, %rax
    imulq %r13, %rax
    leaq (%rsi,%rax,8), %rsi
    
    # F[:,j] base
    movq 24(%rbp), %rdi
    leaq (%rdi,%r11,8), %rdi
    
    xorps %xmm0, %xmm0
    movq $0, %rcx
.L3_k:
    cmpq %r13, %rcx
    jge .L3_k_done
    
    movsd (%rsi), %xmm1
    movsd (%rdi), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    addq $8, %rsi
    addq %r15, %rdi
    addq %r15, %rdi
    addq %r15, %rdi
    addq %r15, %rdi
    addq %r15, %rdi
    addq %r15, %rdi
    addq %r15, %rdi
    addq %r15, %rdi
    
    incq %rcx
    jmp .L3_k
.L3_k_done:
    movsd %xmm0, (%rdx)
    
    incq %r11
    jmp .L3_j
.L3_j_done:
    incq %r10
    jmp .L3_i
.L3_done:

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm3, .-mm3
