    .text
    .globl mm3
mm3:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Save arguments to stack
    # rsp+0: ni
    # rsp+8: nj
    # rsp+16: nk
    # rsp+24: nl
    # rsp+32: nm
    # rsp+40: E
    # rsp+48: A, B, F, C, D, G will be at 48,56,64,72,80,88
    movq %rdi, 0(%rsp)      # ni
    movq %rsi, 8(%rsp)      # nj
    movq %rdx, 16(%rsp)     # nk
    movq %rcx, 24(%rsp)     # nl
    movq %r8, 32(%rsp)      # nm
    movq %r9, 40(%rsp)      # E
    
    # Load remaining arguments (they are on stack)
    # Original stack: return addr at rsp+64+8=72, args start at 80
    # After sub $64, rsp points to our frame
    # Stack args: A at 80, B at 88, F at 96, C at 104, D at 112, G at 120
    movq 80(%rsp), %rax
    movq %rax, 48(%rsp)     # A
    movq 88(%rsp), %rax
    movq %rax, 56(%rsp)     # B
    movq 96(%rsp), %rax
    movq %rax, 64(%rsp)     # F
    movq 104(%rsp), %rax
    movq %rax, 72(%rsp)     # C
    movq 112(%rsp), %rax
    movq %rax, 80(%rsp)     # D
    movq 120(%rsp), %rax
    movq %rax, 88(%rsp)     # G

    # =============== STEP 1: E = A × B ===============
    # E is ni x nj, A is ni x nk, B is nk x nj
    # Load dimensions
    movq 0(%rsp), %r12      # ni
    movq 8(%rsp), %r13      # nj
    movq 16(%rsp), %r14     # nk
    
    movq 40(%rsp), %rbp     # E
    movq 48(%rsp), %rbx     # A
    movq 56(%rsp), %r15     # B

    # for i = 0 to ni-1
    movq $0, %rdi           # i = 0
.L1_outer:
    cmpq %r12, %rdi
    jge .L1_done
    
    # for j = 0 to nj-1
    movq $0, %rsi           # j = 0
.L1_mid:
    cmpq %r13, %rsi
    jge .L1_next_i
    
    # E[i][j] = sum over p
    vxorpd %xmm0, %xmm0, %xmm0  # accumulator = 0
    movq $0, %rdx               # p = 0
.L1_inner:
    cmpq %r14, %rdx
    jge .L1_store
    
    # Compute A[i][p]
    # address = A + (i*nk + p)*8
    movq %rdi, %rax
    imulq %r14, %rax
    addq %rdx, %rax
    shlq $3, %rax
    vmovsd (%rbx,%rax), %xmm1
    
    # Compute B[p][j]
    # address = B + (p*nj + j)*8
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    shlq $3, %rax
    vmovsd (%r15,%rax), %xmm2
    
    # accumulate
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    
    incq %rdx
    jmp .L1_inner
    
.L1_store:
    # Store to E[i][j] at (i*nj + j)*8
    movq %rdi, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    shlq $3, %rax
    vmovsd %xmm0, (%rbp,%rax)
    
    incq %rsi
    jmp .L1_mid
    
.L1_next_i:
    incq %rdi
    jmp .L1_outer
    
.L1_done:

    # =============== STEP 2: F = C × D ===============
    # F is nj x nl, C is nj x nm, D is nm x nl
    movq 8(%rsp), %r12      # nj (rows of F)
    movq 24(%rsp), %r13     # nl (cols of F)
    movq 32(%rsp), %r14     # nm (inner)
    
    movq 64(%rsp), %rbp     # F
    movq 72(%rsp), %rbx     # C
    movq 80(%rsp), %r15     # D

    # for i = 0 to nj-1
    movq $0, %rdi           # i = 0
.L2_outer:
    cmpq %r12, %rdi
    jge .L2_done
    
    # for j = 0 to nl-1
    movq $0, %rsi           # j = 0
.L2_mid:
    cmpq %r13, %rsi
    jge .L2_next_i
    
    # F[i][j] = sum over p
    vxorpd %xmm0, %xmm0, %xmm0
    movq $0, %rdx           # p = 0
.L2_inner:
    cmpq %r14, %rdx
    jge .L2_store
    
    # Compute C[i][p]
    # address = C + (i*nm + p)*8
    movq %rdi, %rax
    imulq %r14, %rax
    addq %rdx, %rax
    shlq $3, %rax
    vmovsd (%rbx,%rax), %xmm1
    
    # Compute D[p][j]
    # address = D + (p*nl + j)*8
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    shlq $3, %rax
    vmovsd (%r15,%rax), %xmm2
    
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    
    incq %rdx
    jmp .L2_inner
    
.L2_store:
    # Store to F[i][j] at (i*nl + j)*8
    movq %rdi, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    shlq $3, %rax
    vmovsd %xmm0, (%rbp,%rax)
    
    incq %rsi
    jmp .L2_mid
    
.L2_next_i:
    incq %rdi
    jmp .L2_outer
    
.L2_done:

    # =============== STEP 3: G = E × F ===============
    # G is ni x nl, E is ni x nj, F is nj x nl
    movq 0(%rsp), %r12      # ni (rows of G)
    movq 24(%rsp), %r13     # nl (cols of G)
    movq 8(%rsp), %r14      # nj (inner)
    
    movq 88(%rsp), %rbp     # G
    movq 40(%rsp), %rbx     # E
    movq 64(%rsp), %r15     # F

    # for i = 0 to ni-1
    movq $0, %rdi           # i = 0
.L3_outer:
    cmpq %r12, %rdi
    jge .L3_done
    
    # for j = 0 to nl-1
    movq $0, %rsi           # j = 0
.L3_mid:
    cmpq %r13, %rsi
    jge .L3_next_i
    
    # G[i][j] = sum over p
    vxorpd %xmm0, %xmm0, %xmm0
    movq $0, %rdx           # p = 0
.L3_inner:
    cmpq %r14, %rdx
    jge .L3_store
    
    # Compute E[i][p]
    # address = E + (i*nj + p)*8
    movq %rdi, %rax
    imulq %r14, %rax
    addq %rdx, %rax
    shlq $3, %rax
    vmovsd (%rbx,%rax), %xmm1
    
    # Compute F[p][j]
    # address = F + (p*nl + j)*8
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    shlq $3, %rax
    vmovsd (%r15,%rax), %xmm2
    
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    
    incq %rdx
    jmp .L3_inner
    
.L3_store:
    # Store to G[i][j] at (i*nl + j)*8
    movq %rdi, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    shlq $3, %rax
    vmovsd %xmm0, (%rbp,%rax)
    
    incq %rsi
    jmp .L3_mid
    
.L3_next_i:
    incq %rdi
    jmp .L3_outer
    
.L3_done:

    # Epilogue
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
