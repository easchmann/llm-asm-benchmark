.text
.globl mm3
.type mm3, @function
.size mm3, .-mm3

mm3:
    push rbp
    mov  rbp, rsp
    sub  rsp, 112

    # Save sizes: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
    mov  [rbp-8],  rdi
    mov  [rbp-16], rsi
    mov  [rbp-24], rdx
    mov  [rbp-32], rcx
    mov  [rbp-40], r8
    # Save pointers: r9=E, stack args A B F C D G
    mov  [rbp-48],  r9
    mov  [rbp-56],  [rbp+16]
    mov  [rbp-64],  [rbp+24]
    mov  [rbp-72],  [rbp+32]
    mov  [rbp-80],  [rbp+40]
    mov  [rbp-88],  [rbp+48]
    mov  [rbp-96],  [rbp+56]

    # ==================== E = A * B  (ni x nk) * (nk x nj) -> ni x nj ====================
    # E[i][j] = sum_k A[i*nk+k] * B[k*nj+j]
    mov  rax, [rbp-56]    # A
    mov  rbx, [rbp-64]    # B
    mov  r9,  [rbp-48]    # E
    mov  rdi, [rbp-8]     # ni
    mov  rsi, [rbp-16]    # nj
    mov  rdx, [rbp-24]    # nk
    mov  r8,  rsi
    shl  r8, 3            # r8 = nj*8 (stride for B column)

    xor  r10, r10         # i = 0
.e_i:
    cmp  r10, rdi
    jae  .e_done
    mov  r14, rdx
    imul r14, r10
    shl  r14, 3
    add  r14, rax         # r14 = &A[i][0]
    mov  r15, rsi
    imul r15, r10
    shl  r15, 3
    add  r15, r9          # r15 = &E[i][0]
    xor  r11, r11         # j = 0
.e_j:
    cmp  r11, rsi
    jae  .e_ni
    mov  r12, r14         # r12 = &A[i][0] (walk along k)
    lea  r13, [rbx + r11*8]  # r13 = &B[0][j]
    xor  ecx, ecx         # k = 0
    xorpd xmm0, xmm0
.e_k:
    cmp  rcx, rdx
    jae  .e_st
    movsd xmm1, [r12]
    mulsd xmm1, [r13]
    addsd xmm0, xmm1
    add   r12, 8
    add   r13, r8
    inc   rcx
    jmp   .e_k
.e_st:
    movsd [r15 + r11*8], xmm0
    inc   r11
    jmp   .e_j
.e_ni:
    inc   r10
    jmp   .e_i
.e_done:

    # ==================== F = C * D  (nj x nm) * (nm x nl) -> nj x nl ====================
    # F[i][j] = sum_k C[i*nm+k] * D[k*nl+j]
    mov  rax, [rbp-80]    # C
    mov  rbx, [rbp-88]    # D
    mov  r9,  [rbp-72]    # F
    mov  rdi, [rbp-16]    # nj (rows of C and F)
    mov  rsi, [rbp-40]    # nm (cols of C, rows of D)
    mov  rdx, [rbp-32]    # nl (cols of D and F)
    mov  r8,  rdx
    shl  r8, 3            # r8 = nl*8 (stride for D column)

    xor  r10, r10
.f_i:
    cmp  r10, rdi
    jae  .f_done
    mov  r14, rsi
    imul r14, r10
    shl  r14, 3
    add  r14, rax         # r14 = &C[i][0]
    mov  r15, rdx
    imul r15, r10
    shl  r15, 3
    add  r15, r9          # r15 = &F[i][0]
    xor  r11, r11
.f_j:
    cmp  r11, rdx
    jae  .f_ni
    mov  r12, r14
    lea  r13, [rbx + r11*8]
    xor  ecx, ecx
    xorpd xmm0, xmm0
.f_k:
    cmp  rcx, rsi
    jae  .f_st
    movsd xmm1, [r12]
    mulsd xmm1, [r13]
    addsd xmm0, xmm1
    add   r12, 8
    add   r13, r8
    inc   rcx
    jmp   .f_k
.f_st:
    movsd [r15 + r11*8], xmm0
    inc   r11
    jmp   .f_j
.f_ni:
    inc   r10
    jmp   .f_i
.f_done:

    # ==================== G = E * F  (ni x nj) * (nj x nl) -> ni x nl ====================
    # G[i][j] = sum_k E[i*nj+k] * F[k*nl+j]
    mov  rax, [rbp-48]    # E
    mov  rbx, [rbp-72]    # F
    mov  r9,  [rbp-96]    # G
    mov  rdi, [rbp-8]     # ni (rows of E and G)
    mov  rsi, [rbp-16]    # nj (cols of E, rows of F)
    mov  rdx, [rbp-32]    # nl (cols of F and G)
    mov  r8,  rdx
    shl  r8, 3            # r8 = nl*8 (stride for F column)

    xor  r10, r10
.g_i:
    cmp  r10, rdi
    jae  .g_done
    mov  r14, rsi
    imul r14, r10
    shl  r14, 3
    add  r14, rax         # r14 = &E[i][0]
    mov  r15, rdx
    imul r15, r10
    shl  r15, 3
    add  r15, r9          # r15 = &G[i][0]
    xor  r11, r11
.g_j:
    cmp  r11, rdx
    jae  .g_ni
    mov  r12, r14
    lea  r13, [rbx + r11*8]
    xor  ecx, ecx
    xorpd xmm0, xmm0
.g_k:
    cmp  rcx, rsi
    jae  .g_st
    movsd xmm1, [r12]
    mulsd xmm1, [r13]
    addsd xmm0, xmm1
    add   r12, 8
    add   r13, r8
    inc   rcx
    jmp   .g_k
.g_st:
    movsd [r15 + r11*8], xmm0
    inc   r11
    jmp   .g_j
.g_ni:
    inc   r10
    jmp   .g_i
.g_done:

    leave
    ret
