    .text
    .globl mm3
mm3:
    # Prologue
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $88, %rsp

    # Stack layout after prologue (relative to rsp):
    # 0(%rsp) = ni
    # 8(%rsp) = nj
    # 16(%rsp) = nk
    # 24(%rsp) = nl
    # 32(%rsp) = nm
    # 40(%rsp) = E
    # 48(%rsp) = A
    # 56(%rsp) = B
    # 64(%rsp) = F
    # 72(%rsp) = C
    # 80(%rsp) = D
    
    # Save original arguments
    movq %rdi, 0(%rsp)      # ni
    movq %rsi, 8(%rsp)      # nj
    movq %rdx, 16(%rsp)     # nk
    movq %rcx, 24(%rsp)     # nl
    movq %r8, 32(%rsp)      # nm
    movq %r9, 40(%rsp)      # E
    
    # Load stack args: original rsp+8 (return addr at rsp+88+8=96)
    # After sub $88, offsets from new rsp:
    # A = original 104 → 104-88 = 16? No, let's recalculate
    # Entry: rsp points to return address
    # After 6 pushes: rsp = entry_rsp - 48
    # After sub $88: rsp = entry_rsp - 136
    # Stack args (after return addr): entry_rsp+8 = A, +16 = B, +24 = F, +32 = C, +40 = D, +48 = G
    # New offsets: A = entry_rsp+8 - (entry_rsp-136) = 144
    movq 144(%rsp), %rax    # A
    movq %rax, 48(%rsp)
    movq 152(%rsp), %rax    # B
    movq %rax, 56(%rsp)
    movq 160(%rsp), %rax    # F
    movq %rax, 64(%rsp)
    movq 168(%rsp), %rax    # C
    movq %rax, 72(%rsp)
    movq 176(%rsp), %rax    # D
    movq %rax, 80(%rsp)
    movq 184(%rsp), %rax    # G
    movq %rax, -8(%rsp)     # store G above our frame
    
    # Load dimensions into callee-saved regs
    movq 0(%rsp), %r12      # ni
    movq 8(%rsp), %r13      # nj
    movq 16(%rsp), %r14     # nk
    movq 24(%rsp), %r15     # nl
    movq 32(%rsp), %rbx     # nm

    # ============================================================
    # Step 1: E = A×B (overwrite E in-place)
    # E is at 40(%rsp), A at 48(%rsp), B at 56(%rsp)
    # ============================================================
    movq 40(%rsp), %rbp     # E
    movq 48(%rsp), %r9      # A
    movq 56(%rsp), %r8      # B

    xorq %rax, %rax         # i = 0
.L1_i:
    cmpq %r12, %rax
    jge .L1_done
    xorq %r10, %r10         # j = 0
.L1_j:
    cmpq %r13, %r10
    jge .L1_next_i
    # E[i][j] = sum over p
    vxorpd %xmm0, %xmm0, %xmm0
    xorq %rdx, %rdx         # p = 0
.L1_p:
    cmpq %r14, %rdx
    jge .L1_store
    # A[i][p] = A[(i*nk + p)*8]
    movq %rax, %rcx
    imulq %r14, %rcx
    addq %rdx, %rcx
    shlq $3, %rcx
    vmovsd (%r9,%rcx), %xmm1
    # B[p][j] = B[(p*nj + j)*8]
    movq %rdx, %rcx
    imulq %r13, %rcx
    addq %r10, %rcx
    shlq $3, %rcx
    vmovsd (%r8,%rcx), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq %rdx
    jmp .L1_p
.L1_store:
    # E[i][j] at (i*nj + j)*8
    movq %rax, %rcx
    imulq %r13, %rcx
    addq %r10, %rcx
    shlq $3, %rcx
    vmovsd %xmm0, (%rbp,%rcx)
    incq %r10
    jmp .L1_j
.L1_next_i:
    incq %rax
    jmp .L1_i
.L1_done:

    # ============================================================
    # Step 2: F = C×D (overwrite F in-place)
    # C at 72(%rsp), D at 80(%rsp), F at 64(%rsp)
    # ============================================================
    movq 72(%rsp), %rcx     # C
    movq 80(%rsp), %rdx     # D
    movq 64(%rsp), %rdi     # F
    
    # Dimensions: rows=nj, cols=nl, inner=nm
    movq %r13, %r8          # rows = nj
    movq %r15, %r9          # cols = nl
    movq %rbx, %r10         # inner = nm

    xorq %rax, %rax         # i = 0
.L2_i:
    cmpq %r8, %rax
    jge .L2_done
    xorq %r11, %r11         # j = 0
.L2_j:
    cmpq %r9, %r11
    jge .L2_next_i
    vxorpd %xmm0, %xmm0, %xmm0
    xorq %rdx, %rdx         # p = 0
.L2_p:
    cmpq %r10, %rdx
    jge .L2_store
    # C[i][p] = C[(i*nm + p)*8]
    movq %rax, %rsi
    imulq %r10, %rsi
    addq %rdx, %rsi
    shlq $3, %rsi
    vmovsd (%rcx,%rsi), %xmm1
    # D[p][j] = D[(p*nl + j)*8]
    movq %rdx, %rsi
    imulq %r9, %rsi
    addq %r11, %rsi
    shlq $3, %rsi
    movq 80(%rsp), %rdi     # reload D
    vmovsd (%rdi,%rsi), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq %rdx
    jmp .L2_p
.L2_store:
    # F[i][j] at (i*nl + j)*8
    movq 64(%rsp), %rdi     # reload F
    movq %rax, %rsi
    imulq %r9, %rsi
    addq %r11, %rsi
    shlq $3, %rsi
    vmovsd %xmm0, (%rdi,%rsi)
    incq %r11
    jmp .L2_j
.L2_next_i:
    incq %rax
    jmp .L2_i
.L2_done:

    # ============================================================
    # Step 3: G = E×F (overwrite G in-place)
    # E at 40(%rsp), F at 64(%rsp), G at -8(%rsp)
    # ============================================================
    movq 40(%rsp), %rcx     # E
    movq 64(%rsp), %rdx     # F
    
    # Dimensions: rows=ni, cols=nl, inner=nj
    movq %r12, %r8          # rows = ni
    movq %r15, %r9          # cols = nl
    movq %r13, %r10         # inner = nj

    xorq %rax, %rax         # i = 0
.L3_i:
    cmpq %r8, %rax
    jge .L3_done
    xorq %r11, %r11         # j = 0
.L3_j:
    cmpq %r9, %r11
    jge .L3_next_i
    vxorpd %xmm0, %xmm0, %xmm0
    xorq %rdx, %rdx         # p = 0
.L3_p:
    cmpq %r10, %rdx
    jge .L3_store
    # E[i][p] = E[(i*nj + p)*8]
    movq %rax, %rsi
    imulq %r10, %rsi
    addq %rdx, %rsi
    shlq $3, %rsi
    movq 40(%rsp), %rcx     # reload E
    vmovsd (%rcx,%rsi), %xmm1
    # F[p][j] = F[(p*nl + j)*8]
    movq %rdx, %rsi
    imulq %r9, %rsi
    addq %r11, %rsi
    shlq $3, %rsi
    movq 64(%rsp), %rdx     # reload F
    vmovsd (%rdx,%rsi), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq %rdx
    jmp .L3_p
.L3_store:
    # G[i][j] at (i*nl + j)*8
    movq -8(%rsp), %rdi     # G
    movq %rax, %rsi
    imulq %r9, %rsi
    addq %r11, %rsi
    shlq $3, %rsi
    vmovsd %xmm0, (%rdi,%rsi)
    incq %r11
    jmp .L3_j
.L3_next_i:
    incq %rax
    jmp .L3_i
.L3_done:

    # Epilogue
    addq $88, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
