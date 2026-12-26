    .file   "mm3.S"
    .globl  mm3
    .type   mm3, @function

mm3:
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 64

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    # r9 = E, [rsp+8+6*8+8] = A, [rsp+8+6*8+16] = B, ...
    # After push rbp (8), push rbx (8), push r12 (8), push r13 (8), push r14 (8), push r15 (8)
    # Current rsp is original rsp - 48
    # sub rsp, 64: rsp is now original rsp - 112
    #
    # Original stack (at function entry, after CALL):
    #   [rsp+0]   = return address
    #   [rsp+8]   = A
    #   [rsp+16]  = B
    #   [rsp+24]  = F
    #   [rsp+32]  = C
    #   [rsp+40]  = D
    #   [rsp+48]  = G
    #
    # Now rsp = original_rsp - 112
    # So original [rsp+0] is now at [rsp+112]
    #   [rsp+112]  = return address
    #   [rsp+120]  = A
    #   [rsp+128]  = B
    #   [rsp+136]  = F
    #   [rsp+144]  = C
    #   [rsp+152]  = D
    #   [rsp+160]  = G

    # Save sizes to local variables
    mov     [rsp+0],  rdi        # ni
    mov     [rsp+8],  rsi        # nj
    mov     [rsp+16], rdx        # nk
    mov     [rsp+24], rcx        # nl
    mov     [rsp+32], r8         # nm
    mov     [rsp+40], r9         # E

    # Load pointers from the stack
    mov     rbx,  [rsp+120]      # A
    mov     r12, [rsp+128]       # B
    mov     r13, [rsp+136]       # F
    mov     r14, [rsp+144]       # C
    mov     r15, [rsp+152]       # D
    mov     rax, [rsp+160]       # G
    mov     [rsp+48], rax        # Save G locally

    # Reload sizes into registers
    mov     rdi, [rsp+0]         # rdi = ni
    mov     rsi, [rsp+8]         # rsi = nj
    mov     rdx, [rsp+16]        # rdx = nk
    mov     rcx, [rsp+24]        # rcx = nl
    mov     r8,  [rsp+32]        # r8 = nm
    mov     r9,  [rsp+40]        # r9 = E
    mov     r10, [rsp+48]        # r10 = G

    # =====================================================================
    # Part 1: E = A * B
    # A: ni x nk (row-major), B: nk x nj (row-major), E: ni x nj (row-major)
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # =====================================================================

    xor     r11, r11             # i = 0
.Lp1_i:
    cmp     r11, rdi
    jge     .Lp1_done

    # Compute A row base: rbx + i * nk * 8
    mov     rax, r11
    imul    rax, rdx
    shl     rax, 3
    add     rax, rbx             # rax = &A[i][0]

    # Compute E row base: r9 + i * nj * 8
    mov     rcx, r11
    imul    rcx, rsi
    shl     rcx, 3
    add     rcx, r9              # rcx = &E[i][0]

    xor     r12, r12             # j = 0
.Lp1_j:
    cmp     r12, rsi
    jge     .Lp1_i_next

    # Compute E[i][j] address: rcx + j * 8
    mov     rax, r12
    shl     rax, 3
    add     rax, rcx             # rax = &E[i][j]

    # Initialize accumulator
    xorps   xmm0, xmm0

    xor     r13, r13             # k = 0
.Lp1_k:
    cmp     r13, rdx
    jge     .Lp1_k_done

    # A[i][k]: A row base (which we need to recompute or save)
    # Let me save A row base before j loop
    # Actually, I'll recompute it each time for simplicity, or better, save it.
    # Let me save A row base in a register before the j loop.
    # I need to restructure. Let me save A_row_base before j loop.

    # For now, recompute:
    # A[i][k] is at rbx + (i*nk + k) * 8
    mov     r14, r11
    imul    r14, rdx
    add     r14, r13
    shl     r14, 3
    add     r14, rbx             # &A[i][k]
    movsd   xmm1, [r14]

    # B[k][j]: B + (k*nj + j) * 8
    mov     r14, r13
    imul    r14, rsi
    add     r14, r12
    shl     r14, 3
    add     r14, [rsp+128]       # &B[k][j]
    movsd   xmm2, [r14]

    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1

    inc     r13
    jmp     .Lp1_k
.Lp1_k_done:

    movsd   [rax], xmm0          # E[i][j] = accumulated sum

    inc     r12
    jmp     .Lp1_j
.Lp1_i_next:
    inc     r11
    jmp     .Lp1_i
.Lp1_done:

    # =====================================================================
    # Part 2: F = C * D
    # C: nj x nm (row-major), D: nm x nl (row-major), F: nj x nl (row-major)
    # F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
    # =====================================================================

    xor     r11, r11             # i = 0
.Lp2_i:
    cmp     r11, rsi
    jge     .Lp2_done

    # C row base: r14 + i * nm * 8
    mov     rax, r11
    imul    rax, r8
    shl     rax, 3
    add     rax, [rsp+144]       # rax = &C[i][0]

    # F row base: r13 + i * nl * 8
    mov     r12, r11
    imul    r12, rcx
    shl     r12, 3
    add     r12, [rsp+136]       # r12 = &F[i][0]

    xor     r13, r13             # j = 0
.Lp2_j:
    cmp     r13, rcx
    jge     .Lp2_i_next

    # F[i][j] address: r12 + j * 8
    mov     rax, r13
    shl     rax, 3
    add     rax, r12             # rax = &F[i][j]

    xorps   xmm0, xmm0

    xor     r14, r14             # k = 0
.Lp2_k:
    cmp     r14, r8
    jge     .Lp2_k_done

    # C[i][k]: C row base + k * 8
    mov     r15, r11
    imul    r15, r8
    add     r15, r14
    shl     r15, 3
    add     r15, [rsp+144]       # &C[i][k]
    movsd   xmm1, [r15]

    # D[k][j]: D + (k * nl + j) * 8
    mov     r15, r14
    imul    r15, rcx
    add     r15, r13
    shl     r15, 3
    add     r15, [rsp+152]       # &D[k][j]
    movsd   xmm2, [r15]

    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1

    inc     r14
    jmp     .Lp2_k
.Lp2_k_done:

    movsd   [rax], xmm0          # F[i][j] = accumulated sum

    inc     r13
    jmp     .Lp2_j
.Lp2_i_next:
    inc     r11
    jmp     .Lp2_i
.Lp2_done:

    # =====================================================================
    # Part 3: G = E * F
    # E: ni x nj (row-major), F: nj x nl (row-major), G: ni x nl (row-major)
    # G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
    # =====================================================================

    xor     r11, r11             # i = 0
.Lp3_i:
    cmp     r11, rdi
    jge     .Lp3_done

    # E row base: r9 + i * nj * 8
    mov     rax, r11
    imul    rax, rsi
    shl     rax, 3
    add     rax, [rsp+40]        # rax = &E[i][0]

    # G row base: G + i * nl * 8
    mov     r12, r11
    imul    r12, rcx
    shl     r12, 3
    add     r12, [rsp+48]        # r12 = &G[i][0]

    xor     r13, r13             # j = 0
.Lp3_j:
    cmp     r13, rcx
    jge     .Lp3_i_next

    # G[i][j] address: r12 + j * 8
    mov     rax, r13
    shl     rax, 3
    add     rax, r12             # rax = &G[i][j]

    xorps   xmm0, xmm0

    xor     r14, r14             # k = 0
.Lp3_k:
    cmp     r14, rsi
    jge     .Lp3_k_done

    # E[i][k]: E row base + k * 8
    mov     r15, r11
    imul    r15, rsi
    add     r15, r14
    shl     r15, 3
    add     r15, [rsp+40]        # &E[i][k]
    movsd   xmm1, [r15]

    # F[k][j]: F + (k * nl + j) * 8
    mov     r15, r14
    imul    r15, rcx
    add     r15, r13
    shl     r15, 3
    add     r15, [rsp+136]       # &F[k][j]
    movsd   xmm2, [r15]

    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1

    inc     r14
    jmp     .Lp3_k
.Lp3_k_done:

    movsd   [rax], xmm0          # G[i][j] = accumulated sum

    inc     r13
    jmp     .Lp3_j
.Lp3_i_next:
    inc     r11
    jmp     .Lp3_i
.Lp3_done:

    # Epilogue
    add     rsp, 64
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .size   mm3, .-mm3
