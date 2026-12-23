    .code64
    .globl mm3
    .text
    .p2align 4

mm3:
    pushq rbp
    movq  rbp, rsp
    pushq rbx
    pushq r12
    pushq r13
    pushq r14
    pushq r15
    subq  rsp, 48

    # Save scalar arguments
    movq  [rbp-8],  rdi       # ni
    movq  [rbp-16], rsi       # nj
    movq  [rbp-24], rdx       # nk
    movq  [rbp-32], rcx       # nl
    movq  [rbp-40], r8        # nm
    movq  [rbp-48], [rbp+56]  # G

    # Load pointer arguments into callee-saved registers
    movq  rbx,  [rbp+16]      # A
    movq  r12, [rbp+24]      # B
    movq  r13, [rbp+32]      # F
    movq  r14, [rbp+40]      # C
    movq  r15, [rbp+48]      # D

    # ============================================================
    # Step 1: E = A * B   (ni x nk) * (nk x nj) -> ni x nj
    # E(i,j) = sum_k A(i,k) * B(k,j)
    # Vectorize over j (contiguous in B rows)
    # ============================================================
    movq  rdi, [rbp-8]        # ni
    movq  rsi, [rbp-16]       # nj
    movq  rdx, [rbp-24]       # nk

    xorq  r10, r10            # i = 0
.L1_i:
    cmpq  r10, rdi
    jae   .L1_end_i

    # r8 = &A[i*nk]
    movq  rax, r10
    imulq rax, rdx
    lea   r8, [rbx + rax*8]

    xorq  r11, r11            # j = 0
.L1_j:
    cmpq  r11, rsi
    jae   .L1_end_j

    # If at least 8 elements remain, use vector path
    movq  rax, rsi
    subq  rax, r11
    cmpq  rax, 8
    jl    .L1_j_tail

    vpxor ymm0, ymm0, ymm0
    xorq  rcx, rcx           # k = 0
.L1_kv:
    cmpq  rcx, rdx
    jae   .L1_end_kv

    # Load B[k][j .. j+7]  (8 doubles, contiguous)
    movq   rax, rcx
    imulq  rax, rsi
    lea    rax, [rax + r11]
    vmovupd ymm1, [r12 + rax*8]

    # Load A[i][k], broadcast to ymm
    vmovsd  xmm2, [r8 + rcx*8]
    vbroadcastsd ymm2, xmm2

    vmulpd ymm1, ymm1, ymm2
    vaddpd ymm0, ymm0, ymm1

    incq   rcx
    jmp    .L1_kv
.L1_end_kv:

    # Store E[i][j .. j+7]
    movq   rax, r10
    imulq  rax, rsi
    lea    rax, [rax + r11]
    vmovupd [r9 + rax*8], ymm0

    addq   r11, 8
    jmp    .L1_j

.L1_j_tail:
    cmpq  r11, rsi
    jae   .L1_end_j
    vxorpd xmm0, xmm0, xmm0
    xorq  rcx, rcx
.L1_ks:
    cmpq  rcx, rdx
    jae   .L1_end_ks
    movsd xmm1, [r8 + rcx*8]
    movq  rax, rcx
    imulq rax, rsi
    lea   rax, [rax + r11]
    mulsd xmm1, [r12 + rax*8]
    addsd xmm0, xmm0, xmm1
    incq  rcx
    jmp   .L1_ks
.L1_end_ks:
    movq  rax, r10
    imulq rax, rsi
    lea   rax, [rax + r11]
    movsd [r9 + rax*8], xmm0
    incq  r11
    jmp   .L1_j_tail

.L1_end_j:
    incq  r10
    jmp   .L1_i
.L1_end_i:

    # ============================================================
    # Step 2: F = C * D   (nj x nm) * (nm x nl) -> nj x nl
    # F(i,j) = sum_m C(i,m) * D(m,j)
    # Vectorize over j (contiguous in D rows)
    # ============================================================
    movq  rdi, [rbp-16]       # nj
    movq  rsi, [rbp-32]       # nl
    movq  rdx, [rbp-40]       # nm

    xorq  r10, r10            # i = 0
.L2_i:
    cmpq  r10, rdi
    jae   .L2_end_i

    # r8 = &C[i*nm]
    movq  rax, r10
    imulq rax, rdx
    lea   r8, [r14 + rax*8]

    xorq  r11, r11            # j = 0
.L2_j:
    cmpq  r11, rsi
    jae   .L2_end_j

    movq  rax, rsi
    subq  rax, r11
    cmpq  rax, 8
    jl    .L2_j_tail

    vpxor ymm0, ymm0, ymm0
    xorq  rcx, rcx           # m = 0
.L2_kv:
    cmpq  rcx, rdx
    jae   .L2_end_kv

    # Load D[m][j .. j+7]
    movq  rax, rcx
    imulq rax, rsi
    lea   rax, [rax + r11]
    vmovupd ymm1, [r15 + rax*8]

    # Load C[i][m], broadcast
    vmovsd  xmm2, [r8 + rcx*8]
    vbroadcastsd ymm2, xmm2

    vmulpd ymm1, ymm1, ymm2
    vaddpd ymm0, ymm0, ymm1

    incq  rcx
    jmp   .L2_kv
.L2_end_kv:

    # Store F[i][j .. j+7]
    movq  rax, r10
    imulq rax, rsi
    lea   rax, [rax + r11]
    vmovupd [r13 + rax*8], ymm0

    addq  r11, 8
    jmp   .L2_j

.L2_j_tail:
    cmpq  r11, rsi
    jae   .L2_end_j
    vxorpd xmm0, xmm0, xmm0
    xorq  rcx, rcx
.L2_ks:
    cmpq  rcx, rdx
    jae   .L2_end_ks
    movsd xmm1, [r8 + rcx*8]
    movq  rax, rcx
    imulq rax, rsi
    lea   rax, [rax + r11]
    mulsd xmm1, [r15 + rax*8]
    addsd xmm0, xmm0, xmm1
    incq  rcx
    jmp   .L2_ks
.L2_end_ks:
    movq  rax, r10
    imulq rax, rsi
    lea   rax, [rax + r11]
    movsd [r13 + rax*8], xmm0
    incq  r11
    jmp   .L2_j_tail

.L2_end_j:
    incq  r10
    jmp   .L2_i
.L2_end_i:

    # ============================================================
    # Step 3: G = E * F   (ni x nj) * (nj x nl) -> ni x nl
    # G(i,j) = sum_j2 E(i,j2) * F(j2,j)
    # Vectorize over j (contiguous in F rows)
    # ============================================================
    movq  rdi, [rbp-8]        # ni
    movq  rsi, [rbp-32]       # nl
    movq  rdx, [rbp-16]       # nj

    xorq  r10, r10            # i = 0
.L3_i:
    cmpq  r10, rdi
    jae   .L3_end_i

    # r8 = &E[i*nj]
    movq  rax, r10
    imulq rax, rdx
    lea   r8, [r9 + rax*8]

    xorq  r11, r11            # j = 0
.L3_j:
    cmpq  r11, rsi
    jae   .L3_end_j

    movq  rax, rsi
    subq  rax, r11
    cmpq  rax, 8
    jl    .L3_j_tail

    vpxor ymm0, ymm0, ymm0
    xorq  rcx, rcx           # j2 = 0
.L3_kv:
    cmpq  rcx, rdx
    jae   .L3_end_kv

    # Load F[j2][j .. j+7]
    movq  rax, rcx
    imulq rax, rsi
    lea   rax, [rax + r11]
    vmovupd ymm1, [r13 + rax*8]

    # Load E[i][j2], broadcast
    vmovsd  xmm2, [r8 + rcx*8]
    vbroadcastsd ymm2, xmm2

    vmulpd ymm1, ymm1, ymm2
    vaddpd ymm0, ymm0, ymm1

    incq  rcx
    jmp   .L3_kv
.L3_end_kv:

    # Store G[i][j .. j+7]
    movq  rax, r10
    imulq rax, rsi
    lea   rax, [rax + r11]
    shlq  rax, 3
    addq  rax, [rbp-48]     # add G base pointer
    vmovupd [rax], ymm0

    addq  r11, 8
    jmp   .L3_j

.L3_j_tail:
    cmpq  r11, rsi
    jae   .L3_end_j
    vxorpd xmm0, xmm0, xmm0
    xorq  rcx, rcx
.L3_ks:
    cmpq  rcx, rdx
    jae   .L3_end_ks
    movsd xmm1, [r8 + rcx*8]
    movq  rax, rcx
    imulq rax, rsi
    lea   rax, [rax + r11]
    mulsd xmm1, [r13 + rax*8]
    addsd xmm0, xmm0, xmm1
    incq  rcx
    jmp   .L3_ks
.L3_end_ks:
    movq  rax, r10
    imulq rax, rsi
    lea   rax, [rax + r11]
    shlq  rax, 3
    addq  rax, [rbp-48]
    movsd [rax], xmm0
    incq  r11
    jmp   .L3_j_tail

.L3_end_j:
    incq  r10
    jmp   .L3_i
.L3_end_i:

    # ============================================================
    # Epilogue
    # ============================================================
    addq  rsp, 48
    popq  r15
    popq  r14
    popq  r13
    popq  r12
    popq  rbx
    popq  rbp
    ret

    .section .note.GNU-stack,"",@progbits
