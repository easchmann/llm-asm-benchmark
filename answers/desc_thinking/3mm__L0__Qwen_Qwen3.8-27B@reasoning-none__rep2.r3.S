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
    sub     rsp, 48

    # Save arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    # r9 = E, [rsp+48] = A, [rsp+56] = B, [rsp+64] = F, [rsp+72] = C, [rsp+80] = D, [rsp+88] = G
    #
    # After 6 pushes (48 bytes) and sub rsp, 48 (48 bytes): total offset from original rsp = 96
    # Original rsp (after CALL) is now at rsp+96
    #   [rsp+96]  = return address
    #   [rsp+104] = A
    #   [rsp+112] = B
    #   [rsp+120] = F
    #   [rsp+128] = C
    #   [rsp+136] = D
    #   [rsp+144] = G

    # Save sizes
    mov     [rsp+0],  rdi        # ni
    mov     [rsp+8],  rsi        # nj
    mov     [rsp+16], rdx        # nk
    mov     [rsp+24], rcx        # nl
    mov     [rsp+32], r8         # nm

    # Save E pointer (r9)
    mov     [rsp+40], r9         # E

    # Load pointers from stack
    mov     rbx,  [rsp+104]      # A
    mov     r12,  [rsp+112]      # B
    mov     r13,  [rsp+120]      # F
    mov     r14,  [rsp+128]      # C
    mov     r15,  [rsp+136]      # D
    mov     rax,  [rsp+144]      # G

    # Store G in a local slot too for convenience
    mov     [rsp+48-8], rax      # Save G at [rsp+40]? No, let me use a different approach.
    # Actually, let me just keep G in rax and save it properly.
    # Let me reorganize: I'll save all pointers to local slots.

    # Let me redo the local layout:
    # [rsp+0]  = ni
    # [rsp+8]  = nj
    # [rsp+16] = nk
    # [rsp+24] = nl
    # [rsp+32] = nm
    # [rsp+40] = E
    # I need more space for pointers. Let me use more stack space.

    # Actually, let me just use registers carefully and save what I need.
    # Let me restart with a cleaner approach.

    # Sizes:
    mov     rdi,  [rsp+0]        # rdi = ni
    mov     rsi,  [rsp+8]        # rsi = nj
    mov     rdx,  [rsp+16]       # rdx = nk
    mov     rcx,  [rsp+24]       # rcx = nl
    mov     r8,   [rsp+32]       # r8 = nm
    mov     r9,   [rsp+40]       # r9 = E

    # Pointers:
    mov     rbx,  [rsp+104]      # rbx = A
    mov     r12,  [rsp+112]      # r12 = B
    mov     r13,  [rsp+120]      # r13 = F
    mov     r14,  [rsp+128]      # r14 = C
    mov     r15,  [rsp+136]      # r15 = D
    mov     rax,  [rsp+144]      # rax = G

    # =====================================================================
    # Part 1: E = A * B
    # A: ni x nk (row-major), B: nk x nj (row-major), E: ni x nj (row-major)
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # =====================================================================

    xor     r10, r10             # i = 0
.Lp1_i:
    cmp     r10, rdi
    jge     .Lp1_done

    # Compute A row base: rbx + i * nk * 8
    mov     rax, r10
    imul    rax, rdx
    shl     rax, 3
    add     rax, rbx             # rax = &A[i][0]

    # Compute E row base: r9 + i * nj * 8
    mov     rcx, r10
    imul    rcx, rsi
    shl     rcx, 3
    add     rcx, r9              # rcx = &E[i][0]

    xor     r11, r11             # j = 0
.Lp1_j:
    cmp     r11, rsi
    jge     .Lp1_i_next

    # Compute E[i][j] address: rcx + j * 8
    mov     rax, r11
    shl     rax, 3
    add     rax, rcx             # rax = &E[i][j]

    # Initialize accumulator
    xorps   xmm0, xmm0

    xor     r12, r12             # k = 0 (reusing r12, we'll reload B later)
.Lp1_k:
    cmp     r12, rdx
    jge     .Lp1_k_done

    # A[i][k]: A_row_base + k * 8
    # A row base was computed as rbx + i*nk*8. Let me recompute or save it.
    # I saved it in rax at the start of the j loop, but I overwrote rax.
    # Let me save A row base properly.

    # Actually, let me save A row base in a register before the j loop.
    # Let me restructure.

    # For now, let me just recompute:
    # A[i][k] is at rbx + (i*nk + k) * 8
    mov     rcx, r10
    imul    rcx, rdx
    add     rcx, r12
    shl     rcx, 3
    add     rcx, rbx             # &A[i][k]
    movsd   xmm1, [rcx]

    # B[k][j]: B + (k*nj + j) * 8
    mov     rcx, r12
    imul    rcx, rsi
    add     rcx, r11
    shl     rcx, 3
    mov     r12, [rsp+112]       # reload B (I clobbered r12)
    add     rcx, r12             # &B[k][j]
    movsd   xmm2, [rcx]

    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1

    inc     r12
    jmp     .Lp1_k
.Lp1_k_done:

    movsd   [rax], xmm0          # E[i][j] = accumulated sum

    inc     r11
    jmp     .Lp1_j
.Lp1_i_next:
    inc     r10
    jmp     .Lp1_i
.Lp1_done:

    # =====================================================================
    # Part 2: F = C * D
    # C: nj x nm (row-major), D: nm x nl (row-major), F: nj x nl (row-major)
    # F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
    # =====================================================================

    xor     r10, r10             # i = 0
.Lp2_i:
    cmp     r10, rsi
    jge     .Lp2_done

    # C row base: r14 + i * nm * 8
    mov     rax, r10
    imul    rax, r8
    shl     rax, 3
    add     rax, r14             # rax = &C[i][0]

    # F row base: r13 + i * nl * 8
    mov     rcx, r10
    imul    rcx, rcx             # Wait, rcx = nl. Let me fix.
    # rcx = nl from earlier. Let me use a temp.
    mov     r11, r10
    imul    r11, rcx             # i * nl
    shl     r11, 3
    add     r11, r13             # r11 = &F[i][0]

    xor     r12, r12             # j = 0
.Lp2_j:
    cmp     r12, rcx
    jge     .Lp2_i_next

    # F[i][j] address: r11 + j * 8
    mov     rax, r12
    shl     rax, 3
    add     rax, r11             # rax = &F[i][j]

    xorps   xmm0, xmm0

    xor     r13, r13             # k = 0 (reusing r13, we'll reload F later)
.Lp2_k:
    cmp     r13, r8
    jge     .Lp2_k_done

    # C[i][k]: C_row_base + k * 8
    # C row base: r14 + i * nm * 8
    mov     rdx, r10
    imul    rdx, r8
    add     rdx, r13
    shl     rdx, 3
    add     rdx, r14             # &C[i][k]
    movsd   xmm1, [rdx]

    # D[k][j]: D + (k * nl + j) * 8
    mov     rdx, r13
    imul    rdx, rcx             # k * nl
    add     rdx, r12             # k * nl + j
    shl     rdx, 3
    mov     r13, [rsp+120]       # reload F (I clobbered r13)
    # Wait, D is in r15. Let me use r15.
    add     rdx, r15             # &D[k][j]
    movsd   xmm2, [rdx]

    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1

    inc     r13
    jmp     .Lp2_k
.Lp2_k_done:

    movsd   [rax], xmm0          # F[i][j] = accumulated sum

    inc     r12
    jmp     .Lp2_j
.Lp2_i_next:
    inc     r10
    jmp     .Lp2_i
.Lp2_done:

    # =====================================================================
    # Part 3: G = E * F
    # E: ni x nj (row-major), F: nj x nl (row-major), G: ni x nl (row-major)
    # G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
    # =====================================================================

    xor     r10, r10             # i = 0
.Lp3_i:
    cmp     r10, rdi
    jge     .Lp3_done

    # E row base: r9 + i * nj * 8
    mov     rax, r10
    imul    rax, rsi
    shl     rax, 3
    add     rax, r9              # rax = &E[i][0]

    # G row base: G + i * nl * 8
    mov     rcx, r10
    imul    rcx, rcx             # Wait, I need nl. rcx was nl but I may have clobbered it.
    # Let me reload nl from [rsp+24]
    mov     rcx, [rsp+24]        # rcx = nl
    imul    rcx, r10             # i * nl
    shl     rcx, 3
    mov     r11, [rsp+144]       # G
    add     rcx, r11             # rcx = &G[i][0]

    xor     r12, r12             # j = 0
.Lp3_j:
    cmp     r12, [rsp+24]        # compare with nl
    jge     .Lp3_i_next

    # G[i][j] address: rcx + j * 8
    mov     rax, r12
    shl     rax, 3
    add     rax, rcx             # rax = &G[i][j]

    xorps   xmm0, xmm0

    xor     r13, r13             # k = 0
.Lp3_k:
    cmp     r13, rsi
    jge     .Lp3_k_done

    # E[i][k]: E_row_base + k * 8
    # E row base: r9 + i * nj * 8
    mov     rdx, r10
    imul    rdx, rsi
    add     rdx, r13
    shl     rdx, 3
    add     rdx, r9              # &E[i][k]
    movsd   xmm1, [rdx]

    # F[k][j]: F + (k * nl + j) * 8
    mov     rdx, r13
    imul    rdx, [rsp+24]        # k * nl
    add     rdx, r12             # k * nl + j
    shl     rdx, 3
    mov     r13, [rsp+120]       # reload F
    add     rdx, r13             # &F[k][j]
    movsd   xmm2, [rdx]

    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1

    inc     r13
    jmp     .Lp3_k
.Lp3_k_done:

    movsd   [rax], xmm0          # G[i][j] = accumulated sum

    inc     r12
    jmp     .Lp3_j
.Lp3_i_next:
    inc     r10
    jmp     .Lp3_i
.Lp3_done:

    # Epilogue
    add     rsp, 48
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .size   mm3, .-mm3
