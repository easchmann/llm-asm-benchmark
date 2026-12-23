    .text
    .globl mm3
    .type mm3, @function

mm3:
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    # r9  = E (ni*nj), 8(%rsp)=A, 16(%rsp)=B, 24(%rsp)=F,
    # 32(%rsp)=C, 40(%rsp)=D, 48(%rsp)=G

    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbx
    sub $56, %rsp

    # Save sizes and pointers to stack for later use
    mov %rdi, -8(%rbp)      # ni
    mov %rsi, -16(%rbp)     # nj
    mov %rdx, -24(%rbp)     # nk
    mov %rcx, -32(%rbp)     # nl
    mov %r8, -40(%rbp)      # nm
    mov %r9, -48(%rbp)      # E
    mov 16(%rbp), %rax      # B
    mov %rax, -56(%rbp)
    mov 24(%rbp), %rax      # F
    mov %rax, 64(%rsp)      # but careful, we can use rsp-relative
    mov 32(%rbp), %rax      # C
    mov %rax, 72(%rsp)
    mov 40(%rbp), %rax      # D
    mov %rax, 80(%rsp)
    mov 48(%rbp), %rax      # G
    mov %rax, 88(%rsp)
    
    # Pointers A and E are now: r9=E, A is at 8(%rbp)
    mov 8(%rbp), %rax       # A
    mov %rax, 96(%rsp)

    # -------------------------------------------------------------------------
    # Step 1: Compute E = A * B   (ni x nj)
    #     E[i,j] = sum_{k=0..nk-1} A[i,k] * B[k,j]
    # Uses loops: i (0..ni-1), j (0..nj-1), k (0..nk-1)
    # -------------------------------------------------------------------------
    mov -8(%rbp), %r14      # ni
    mov -16(%rbp), %r13     # nj
    mov -24(%rbp), %r12     # nk
    mov -48(%rbp), %rbx     # E pointer

    xor %r15, %r15          # i = 0
.L_loop_i:
    cmp %r14, %r15
    jge .L_done_E
    xor %r10, %r10          # j = 0
.L_loop_j:
    cmp %r13, %r10
    jge .L_next_i
    # Compute dot product for E[i,j]
    vxorpd %ymm0, %ymm0, %ymm0  
    xor %r11, %r11          # k = 0
.L_loop_k:
    cmp %r12, %r11
    jge .L_store_E
    # A[i,k] -> need row i of A (c = nk)
    mov 96(%rsp), %rax      # A
    mov %r15, %rcx
    imul %r12, %rcx         # i*nk
    add %r11, %rcx          # + k
    vmovsd (%rax,%rcx,8), %xmm1  # A[i,k]

    # B[k,j] -> row k of B (c = nj)
    mov -56(%rbp), %rax     # B
    mov %r11, %rcx
    imul %r13, %rcx         # k*nj
    add %r10, %rcx          # + j
    vmovsd (%rax,%rcx,8), %xmm2  # B[k,j]
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %r11
    jmp .L_loop_k
.L_store_E:
    vmovsd %xmm0, (%rbx,%r15,%r13*8)
    # Actually: offset = (i*nj + j)*8
    mov %r15, %rax
    imul %r13, %rax
    add %r10, %rax
    lea (%rbx,%rax,8), %rcx
    vmovsd %xmm0, (%rcx)
    inc %r10
    jmp .L_loop_j
.L_next_i:
    inc %r15
    jmp .L_loop_i
.L_done_E:

    # -------------------------------------------------------------------------
    # Step 2: Compute F = C * D   (nj x nl)
    #     F[j,l] = sum_{m=0..nm-1} C[j,m] * D[m,l]
    # -------------------------------------------------------------------------
    mov -16(%rbp), %r14     # nj
    mov -32(%rbp), %r13     # nl
    mov -40(%rbp), %r12     # nm
    mov 64(%rsp), %rbx      # F pointer

    xor %r15, %r15          # j = 0
.L_loop_j2:
    cmp %r14, %r15
    jge .L_done_F
    xor %r10, %r10          # l = 0
.L_loop_l:
    cmp %r13, %r10
    jge .L_next_j2
    vxorpd %ymm0, %ymm0, %ymm0
    xor %r11, %r11          # m = 0
.L_loop_m:
    cmp %r12, %r11
    jge .L_store_F
    # C[j,m] -> row j, col m (c=nm)
    mov 72(%rsp), %rax      # C
    mov %r15, %rcx
    imul %r12, %rcx         # j*nm
    add %r11, %rcx
    vmovsd (%rax,%rcx,8), %xmm1

    # D[m,l] -> row m, col l (c=nl)
    mov 80(%rsp), %rax      # D
    mov %r11, %rcx
    imul %r13, %rcx         # m*nl
    add %r10, %rcx
    vmovsd (%rax,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %r11
    jmp .L_loop_m
.L_store_F:
    # F[j,l] offset = (j*nl + l)*8
    mov %r15, %rax
    imul %r13, %rax
    add %r10, %rax
    lea (%rbx,%rax,8), %rcx
    vmovsd %xmm0, (%rcx)
    inc %r10
    jmp .L_loop_l
.L_next_j2:
    inc %r15
    jmp .L_loop_j2
.L_done_F:

    # -------------------------------------------------------------------------
    # Step 3: Compute G = E * F   (ni x nl)
    #     G[i,l] = sum_{j=0..nj-1} E[i,j] * F[j,l]
    # -------------------------------------------------------------------------
    mov -8(%rbp), %r14      # ni
    mov -32(%rbp), %r13     # nl
    mov -16(%rbp), %r12     # nj
    mov -48(%rbp), %rax     # E
    mov 64(%rsp), %rbx      # F
    mov 88(%rsp), %rdx      # G

    xor %r15, %r15          # i = 0
.L_loop_i3:
    cmp %r14, %r15
    jge .L_done_G
    xor %r10, %r10          # l = 0
.L_loop_l3:
    cmp %r13, %r10
    jge .L_next_i3
    vxorpd %ymm0, %ymm0, %ymm0
    xor %r11, %r11          # j = 0
.L_loop_j3:
    cmp %r12, %r11
    jge .L_store_G
    # E[i,j]
    mov %r15, %rcx
    imul %r12, %rcx
    add %r11, %rcx
    lea (%rax,%rcx,8), %rsi
    vmovsd (%rsi), %xmm1
    # F[j,l]
    mov %r11, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    lea (%rbx,%rcx,8), %rsi
    vmovsd (%rsi), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %r11
    jmp .L_loop_j3
.L_store_G:
    mov %r15, %rax
    imul %r13, %rax
    add %r10, %rax
    lea (%rdx,%rax,8), %rcx
    vmovsd %xmm0, (%rcx)
    inc %r10
    jmp .L_loop_l3
.L_next_i3:
    inc %r15
    jmp .L_loop_i3
.L_done_G:

    add $56, %rsp
    pop %rbx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
    .size mm3, .-mm3
