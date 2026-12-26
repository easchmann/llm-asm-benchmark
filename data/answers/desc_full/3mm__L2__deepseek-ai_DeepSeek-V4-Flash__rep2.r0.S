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
    sub    $8, %rsp

    # Save args
    mov    %rdi, %r14        # ni
    mov    %rsi, %r13        # nj
    mov    %rdx, %r12        # nk
    mov    %rcx, %r11        # nl
    mov    %r8,  %r10        # nm
    mov    %r9,  %r9         # E
    push   %r9               # store E on stack
    mov    16(%rbp), %rcx    # B
    mov    24(%rbp), %rsi    # F
    mov    32(%rbp), %rdx    # C
    mov    40(%rbp), %r8     # D
    mov    48(%rbp), %rbx    # G
    mov    8(%rbp), %rax     # A

    # Keep A, B, E, F, C, D, G
    mov    %rax, %r15        # A
    mov    %rcx, %rbp        # B
    mov    %rsi, %r12        # F
    mov    %rdx, %r13        # C
    mov    %r8,  %r14        # D

    # ---------- E = A * B ----------
    # A: r15 (ni x nk), B: rbp (nk x nj), E: stack (ni x nj)
    mov    -8(%rbp), %r9     # E base (we pushed it)
    xor    %eax, %eax        # i = 0
.L_i_E:
    cmp    %r14, %rax        # compare i with ni
    jge    .L_done_E
    xor    %ecx, %ecx        # j = 0
.L_j_E:
    cmp    %r13, %rcx        # nj
    jge    .L_next_i_E
    # compute dot product
    vxorpd %ymm0, %ymm0, %ymm0
    xor    %edx, %edx        # k = 0
.L_k_E:
    cmp    %r12, %rdx        # nk
    jge    .L_store_E
    # A[i][k] = r15 + (i*nk + k)*8
    mov    %rax, %r8
    imul   %r12, %r8
    add    %rdx, %r8
    vmovsd (%r15,%r8,8), %xmm1
    # B[k][j] = rbp + (k*nj + j)*8
    mov    %rdx, %r8
    imul   %r13, %r8
    add    %rcx, %r8
    vmovsd (%rbp,%r8,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0
    inc    %rdx
    jmp    .L_k_E

.L_store_E:
    # store E[i][j] = xmm0 (low)
    mov    %rax, %r8
    imul   %r13, %r8
    add    %rcx, %r8
    vmovsd %xmm0, (%r9,%r8,8)
    inc    %rcx
    jmp    .L_j_E
.L_next_i_E:
    inc    %rax
    jmp    .L_i_E
.L_done_E:

    # ---------- F = C * D ----------
    # F: r12 (nj x nl), C: r13 (nj x nm), D: r14 (nm x nl)
    xor    %eax, %eax        # i = 0
.L_i_F:
    cmp    %r13, %rax        # nj
    jge    .L_done_F
    xor    %ecx, %ecx        # j = 0
.L_j_F:
    cmp    %r11, %rcx        # nl
    jge    .L_next_i_F
    vxorpd %ymm0, %ymm0, %ymm0
    xor    %edx, %edx        # k = 0
.L_k_F:
    cmp    %r10, %rdx        # nm
    jge    .L_store_F
    # C[i][k] = r13 + (i*nm + k)*8
    mov    %rax, %r8
    imul   %r10, %r8
    add    %rdx, %r8
    vmovsd (%r13,%r8,8), %xmm1
    # D[k][j] = r14 + (k*nl + j)*8
    mov    %rdx, %r8
    imul   %r11, %r8
    add    %rcx, %r8
    vmovsd (%r14,%r8,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0
    inc    %rdx
    jmp    .L_k_F

.L_store_F:
    mov    %rax, %r8
    imul   %r11, %r8
    add    %rcx, %r8
    vmovsd %xmm0, (%r12,%r8,8)
    inc    %rcx
    jmp    .L_j_F
.L_next_i_F:
    inc    %rax
    jmp    .L_i_F
.L_done_F:

    # ---------- G = E * F ----------
    # E: stack (ni x nj), F: r12 (nj x nl), G: rbx (ni x nl)
    mov    -8(%rbp), %r9     # E base
    xor    %eax, %eax        # i = 0
.L_i_G:
    cmp    %r14, %rax        # ni
    jge    .L_done_G
    xor    %ecx, %ecx        # j = 0
.L_j_G:
    cmp    %r11, %rcx        # nl
    jge    .L_next_i_G
    vxorpd %ymm0, %ymm0, %ymm0
    xor    %edx, %edx        # k = 0
.L_k_G:
    cmp    %r13, %rdx        # nj
    jge    .L_store_G
    # E[i][k] = r9 + (i*nj + k)*8
    mov    %rax, %r8
    imul   %r13, %r8
    add    %rdx, %r8
    vmovsd (%r9,%r8,8), %xmm1
    # F[k][j] = r12 + (k*nl + j)*8
    mov    %rdx, %r8
    imul   %r11, %r8
    add    %rcx, %r8
    vmovsd (%r12,%r8,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0
    inc    %rdx
    jmp    .L_k_G

.L_store_G:
    mov    %rax, %r8
    imul   %r11, %r8
    add    %rcx, %r8
    vmovsd %xmm0, (%rbx,%r8,8)
    inc    %rcx
    jmp    .L_j_G
.L_next_i_G:
    inc    %rax
    jmp    .L_i_G
.L_done_G:

    vzeroupper
    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size mm3, .-mm3
