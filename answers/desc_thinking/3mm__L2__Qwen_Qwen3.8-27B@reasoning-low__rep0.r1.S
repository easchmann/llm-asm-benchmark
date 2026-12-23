    .code64
    .globl mm3
    .text
    .p2align 4

mm3:
    push rbp
    mov  rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 48

    # Save scalar arguments
    mov  [rbp-8],  rdi       # ni
    mov  [rbp-16], rsi       # nj
    mov  [rbp-24], rdx       # nk
    mov  [rbp-32], rcx       # nl
    mov  [rbp-40], r8        # nm
    mov  [rbp-48], [rbp+56] # G

    # Load pointer arguments into callee-saved registers
    # r9 = E (already in r9 from calling convention)
    mov  rbx,  [rbp+16]      # A
    mov  r12, [rbp+24]      # B
    mov  r13, [rbp+32]      # F
    mov  r14, [rbp+40]      # C
    mov  r15, [rbp+48]      # D

    # ============================================================
    # Step 1: E = A * B   (ni x nk) * (nk x nj) -> ni x nj
    # E(i,j) = sum_k A(i,k) * B(k,j)
    # Vectorize over j (contiguous in B rows)
    # ============================================================
    mov  rdi, [rbp-8]        # ni
    mov  rsi, [rbp-16]       # nj
    mov  rdx, [rbp-24]       # nk

    xor  r10, r10            # i = 0
.L1_i:
    cmp  r10, rdi
    jae  .L1_end_i

    # r8 = &A[i*nk]
    mov  rax, r10
    imul rax, rdx
    lea  r8, [rbx + rax*8]

    xor  r11, r11            # j = 0
.L1_j:
    cmp  r11, rsi
    jae  .L1_end_j

    # If at least 8 elements remain, use vector path
    mov  rax, rsi
    sub  rax, r11
    cmp  rax, 8
    jl   .L1_j_tail

    vpxor ymm0, ymm0, ymm0
    xor   rcx, rcx           # k = 0
.L1_kv:
    cmp   rcx, rdx
    jae   .L1_end_kv

    # Load B[k][j .. j+7]  (8 doubles, contiguous)
    mov   rax, rcx
    imul  rax, rsi
    lea   rax, [rax + r11]
    vmovupd ymm1, [r12 + rax*8]

    # Load A[i][k], broadcast to ymm
    vmovsd  xmm2, [r8 + rcx*8]
    vbroadcastsd ymm2, xmm2

    vmulpd ymm1, ymm1, ymm2
    vaddpd ymm0, ymm0, ymm1

    inc   rcx
    jmp   .L1_kv
.L1_end_kv:

    # Store E[i][j .. j+7]
    mov   rax, r10
    imul  rax, rsi
    lea   rax, [rax + r11]
    vmovupd [r9 + rax*8], ymm0

    add   r11, 8
    jmp   .L1_j

.L1_j_tail:
    cmp   r11, rsi
    jae   .L1_end_j
    vxorpd xmm0, xmm0, xmm0
    xor   rcx, rcx
.L1_ks:
    cmp   rcx, rdx
    jae   .L1_end_ks
    movsd xmm1, [r8 + rcx*8]
    mov   rax, rcx
    imul  rax, rsi
    lea   rax, [rax + r11]
    mulsd xmm1, [r12 + rax*8]
    addsd xmm0, xmm0, xmm1
    inc   rcx
    jmp   .L1_ks
.L1_end_ks:
    mov   rax, r10
    imul  rax, rsi
    lea   rax, [rax + r11]
    movsd [r9 + rax*8], xmm0
    inc   r11
    jmp   .L1_j_tail

.L1_end_j:
    inc   r10
    jmp   .L1_i
.L1_end_i:

    # ============================================================
    # Step 2: F = C * D   (nj x nm) * (nm x nl) -> nj x nl
    # F(i,j) = sum_m C(i,m) * D(m,j)
    # Vectorize over j (contiguous in D rows)
    # ============================================================
    mov  rdi, [rbp-16]       # nj
    mov  rsi, [rbp-32]       # nl
    mov  rdx, [rbp-40]       # nm

    xor  r10, r10            # i = 0
.L2_i:
    cmp  r10, rdi
    jae  .L2_end_i

    # r8 = &C[i*nm]
    mov  rax, r10
    imul rax, rdx
    lea  r8, [r14 + rax*8]

    xor  r11, r11            # j = 0
.L2_j:
    cmp  r11, rsi
    jae  .L2_end_j

    mov  rax, rsi
    sub  rax, r11
    cmp  rax, 8
    jl   .L2_j_tail

    vpxor ymm0, ymm0, ymm0
    xor   rcx, rcx           # m = 0
.L2_kv:
    cmp   rcx, rdx
    jae   .L2_end_kv

    # Load D[m][j .. j+7]
    mov   rax, rcx
    imul  rax, rsi
    lea   rax, [rax + r11]
    vmovupd ymm1, [r15 + rax*8]

    # Load C[i][m], broadcast
    vmovsd  xmm2, [r8 + rcx*8]
    vbroadcastsd ymm2, xmm2

    vmulpd ymm1, ymm1, ymm2
    vaddpd ymm0, ymm0, ymm1

    inc   rcx
    jmp   .L2_kv
.L2_end_kv:

    # Store F[i][j .. j+7]
    mov   rax, r10
    imul  rax, rsi
    lea   rax, [rax + r11]
    vmovupd [r13 + rax*8], ymm0

    add   r11, 8
    jmp   .L2_j

.L2_j_tail:
    cmp   r11, rsi
    jae   .L2_end_j
    vxorpd xmm0, xmm0, xmm0
    xor   rcx, rcx
.L2_ks:
    cmp   rcx, rdx
    jae   .L2_end_ks
    movsd xmm1, [r8 + rcx*8]
    mov   rax, rcx
    imul  rax, rsi
    lea   rax, [rax + r11]
    mulsd xmm1, [r15 + rax*8]
    addsd xmm0, xmm0, xmm1
    inc   rcx
    jmp   .L2_ks
.L2_end_ks:
    mov   rax, r10
    imul  rax, rsi
    lea   rax, [rax + r11]
    movsd [r13 + rax*8], xmm0
    inc   r11
    jmp   .L2_j_tail

.L2_end_j:
    inc   r10
    jmp   .L2_i
.L2_end_i:

    # ============================================================
    # Step 3: G = E * F   (ni x nj) * (nj x nl) -> ni x nl
    # G(i,j) = sum_j2 E(i,j2) * F(j2,j)
    # Vectorize over j (contiguous in F rows)
    # ============================================================
    mov  rdi, [rbp-8]        # ni
    mov  rsi, [rbp-32]       # nl
    mov  rdx, [rbp-16]       # nj

    xor  r10, r10            # i = 0
.L3_i:
    cmp  r10, rdi
    jae  .L3_end_i

    # r8 = &E[i*nj]
    mov  rax, r10
    imul rax, rdx
    lea  r8, [r9 + rax*8]

    xor  r11, r11            # j = 0
.L3_j:
    cmp  r11, rsi
    jae  .L3_end_j

    mov  rax, rsi
    sub  rax, r11
    cmp  rax, 8
    jl   .L3_j_tail

    vpxor ymm0, ymm0, ymm0
    xor   rcx, rcx           # j2 = 0
.L3_kv:
    cmp   rcx, rdx
    jae   .L3_end_kv

    # Load F[j2][j .. j+7]
    mov   rax, rcx
    imul  rax, rsi
    lea   rax, [rax + r11]
    vmovupd ymm1, [r13 + rax*8]

    # Load E[i][j2], broadcast
    vmovsd  xmm2, [r8 + rcx*8]
    vbroadcastsd ymm2, xmm2

    vmulpd ymm1, ymm1, ymm2
    vaddpd ymm0, ymm0, ymm1

    inc   rcx
    jmp   .L3_kv
.L3_end_kv:

    # Store G[i][j .. j+7]
    mov   rax, r10
    imul  rax, rsi
    lea   rax, [rax + r11]
    shl   rax, 3
    add   rax, [rbp-48]     # add G base pointer
    vmovupd [rax], ymm0

    add   r11, 8
    jmp   .L3_j

.L3_j_tail:
    cmp   r11, rsi
    jae   .L3_end_j
    vxorpd xmm0, xmm0, xmm0
    xor   rcx, rcx
.L3_ks:
    cmp   rcx, rdx
    jae   .L3_end_ks
    movsd xmm1, [r8 + rcx*8]
    mov   rax, rcx
    imul  rax, rsi
    lea   rax, [rax + r11]
    mulsd xmm1, [r13 + rax*8]
    addsd xmm0, xmm0, xmm1
    inc   rcx
    jmp   .L3_ks
.L3_end_ks:
    mov   rax, r10
    imul  rax, rsi
    lea   rax, [rax + r11]
    shl   rax, 3
    add   rax, [rbp-48]
    movsd [rax], xmm0
    inc   r11
    jmp   .L3_j_tail

.L3_end_j:
    inc   r10
    jmp   .L3_i
.L3_end_i:

    # ============================================================
    # Epilogue
    # ============================================================
    add  rsp, 48
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    pop  rbp
    ret

    .section .note.GNU-stack,"",@progbits
