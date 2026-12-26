    .text
    .globl mm3
    .type mm3, @function

mm3:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $16, %rsp

    # Save arguments to callee-saved registers and stack
    mov    %rdi, %r10        # ni
    mov    %rsi, %r11        # nj
    mov    %rdx, %r12        # nk
    mov    %rcx, %r13        # nl
    mov    %r8,  %r14        # nm
    
    # Stack args: 16(%rbp)=A, 24(%rbp)=B, 32(%rbp)=F, 40(%rbp)=C, 48(%rbp)=D, 56(%rbp)=G
    mov    16(%rbp), %rax    # A
    mov    24(%rbp), %rbx    # B
    mov    32(%rbp), %r15    # F
    mov    40(%rbp), %rdx    # C
    mov    48(%rbp), %rsi    # D
    mov    56(%rbp), %rdi    # G
    mov    8(%rbp), %r8      # E
    
    # Store E and G for later use
    mov    %r8, -8(%rbp)     # E
    mov    %rdi, -16(%rbp)   # G

    # ---------- E = A * B ----------
    # A: rax, B: rbx, E: -8(%rbp), dimensions: ni=r10, nk=r12, nj=r11
    vxorpd %ymm0, %ymm0, %ymm0
    xor    %ecx, %ecx        # i = 0
.L_i_E:
    cmp    %r10, %rcx        # i < ni
    jge    .L_done_E
    xor    %edi, %edi        # j = 0
.L_j_E:
    cmp    %r11, %rdi        # j < nj
    jge    .L_next_i_E
    vxorpd %ymm0, %ymm0, %ymm0
    xor    %esi, %esi        # k = 0
.L_k_E:
    cmp    %r12, %rsi        # k < nk
    jge    .L_store_E
    # Compute A[i][k] index: i*nk + k
    mov    %rcx, %r9
    imul   %r12, %r9
    add    %rsi, %r9
    vmovsd (%rax,%r9,8), %xmm1
    # Compute B[k][j] index: k*nj + j
    mov    %rsi, %r9
    imul   %r11, %r9
    add    %rdi, %r9
    vmovsd (%rbx,%r9,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0
    inc    %rsi
    jmp    .L_k_E
.L_store_E:
    # Store E[i][j] = i*nj + j
    mov    %rcx, %r9
    imul   %r11, %r9
    add    %rdi, %r9
    mov    -8(%rbp), %r8
    vmovsd %xmm0, (%r8,%r9,8)
    inc    %rdi
    jmp    .L_j_E
.L_next_i_E:
    inc    %rcx
    jmp    .L_i_E
.L_done_E:

    # ---------- F = C * D ----------
    # C: rdx, D: rsi, F: r15, dimensions: nj=r11, nm=r14, nl=r13
    xor    %ecx, %ecx        # i = 0
.L_i_F:
    cmp    %r11, %rcx        # i < nj
    jge    .L_done_F
    xor    %edi, %edi        # j = 0
.L_j_F:
    cmp    %r13, %rdi        # j < nl
    jge    .L_next_i_F
    vxorpd %ymm0, %ymm0, %ymm0
    xor    %esi, %esi        # k = 0
.L_k_F:
    cmp    %r14, %rsi        # k < nm
    jge    .L_store_F
    # Compute C[i][k] index: i*nm + k
    mov    %rcx, %r9
    imul   %r14, %r9
    add    %rsi, %r9
    vmovsd (%rdx,%r9,8), %xmm1
    # Compute D[k][j] index: k*nl + j
    mov    %rsi, %r9
    imul   %r13, %r9
    add    %rdi, %r9
    vmovsd (%rsi,%r9,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0
    inc    %rsi
    jmp    .L_k_F
.L_store_F:
    # Store F[i][j] = i*nl + j
    mov    %rcx, %r9
    imul   %r13, %r9
    add    %rdi, %r9
    vmovsd %xmm0, (%r15,%r9,8)
    inc    %rdi
    jmp    .L_j_F
.L_next_i_F:
    inc    %rcx
    jmp    .L_i_F
.L_done_F:

    # ---------- G = E * F ----------
    # E: -8(%rbp), F: r15, G: -16(%rbp), dimensions: ni=r10, nj=r11, nl=r13
    xor    %ecx, %ecx        # i = 0
.L_i_G:
    cmp    %r10, %rcx        # i < ni
    jge    .L_done_G
    xor    %edi, %edi        # j = 0
.L_j_G:
    cmp    %r13, %rdi        # j < nl
    jge    .L_next_i_G
    vxorpd %ymm0, %ymm0, %ymm0
    xor    %esi, %esi        # k = 0
.L_k_G:
    cmp    %r11, %rsi        # k < nj
    jge    .L_store_G
    # Compute E[i][k] index: i*nj + k
    mov    %rcx, %r9
    imul   %r11, %r9
    add    %rsi, %r9
    mov    -8(%rbp), %r8
    vmovsd (%r8,%r9,8), %xmm1
    # Compute F[k][j] index: k*nl + j
    mov    %rsi, %r9
    imul   %r13, %r9
    add    %rdi, %r9
    vmovsd (%r15,%r9,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0
    inc    %rsi
    jmp    .L_k_G
.L_store_G:
    # Store G[i][j] = i*nl + j
    mov    %rcx, %r9
    imul   %r13, %r9
    add    %rdi, %r9
    mov    -16(%rbp), %r8
    vmovsd %xmm0, (%r8,%r9,8)
    inc    %rdi
    jmp    .L_j_G
.L_next_i_G:
    inc    %rcx
    jmp    .L_i_G
.L_done_G:

    vzeroupper
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size mm3, .-mm3
