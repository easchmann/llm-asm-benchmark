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

    # Arguments (System V ABI for x86-64):
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # Stack: [rsp+16] = A, [rsp+24] = B, [rsp+32] = F, [rsp+40] = C, [rsp+48] = D, [rsp+56] = G
    # After prologue: rsp shifted by 40 (6 pushes) + 48 (sub) = 88
    # So original [rsp+X] is now at [rsp+88+X]
    # A is at original [rsp+16] -> now [rsp+88+16] = [rsp+104]
    # B is at original [rsp+24] -> now [rsp+88+24] = [rsp+112]
    # F is at original [rsp+32] -> now [rsp+88+32] = [rsp+120]
    # C is at original [rsp+40] -> now [rsp+88+40] = [rsp+128]
    # D is at original [rsp+48] -> now [rsp+88+48] = [rsp+136]
    # G is at original [rsp+56] -> now [rsp+88+56] = [rsp+144]

    # Save sizes and pointers to local variables
    mov     qword ptr [rsp+0],  rdi        # ni
    mov     qword ptr [rsp+8],  rsi        # nj
    mov     qword ptr [rsp+16], rdx        # nk
    mov     qword ptr [rsp+24], rcx        # nl
    mov     qword ptr [rsp+32], r8         # nm
    mov     qword ptr [rsp+40], r9         # E

    # Load pointers from the stack
    mov     rbx,  qword ptr [rsp+104]      # A
    mov     r12, qword ptr [rsp+112]       # B
    mov     r13, qword ptr [rsp+120]       # F
    mov     r14, qword ptr [rsp+128]       # C
    mov     r15, qword ptr [rsp+136]       # D
    mov     rax, qword ptr [rsp+144]       # G
    mov     qword ptr [rsp+48], rax        # Save G locally

    # Reload sizes into registers
    mov     rdi, qword ptr [rsp+0]         # rdi = ni
    mov     rsi, qword ptr [rsp+8]         # rsi = nj
    mov     rdx, qword ptr [rsp+16]        # rdx = nk
    mov     rcx, qword ptr [rsp+24]        # rcx = nl
    mov     r8,  qword ptr [rsp+32]        # r8 = nm
    mov     r9,  qword ptr [rsp+40]        # r9 = E
    mov     r10, qword ptr [rsp+48]        # r10 = G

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

    # Save A row base in r11 temporarily? No, let's use a different approach.
    # We'll keep A row base in a local variable or recompute.
    # Let's save A row base in [rsp+0] temporarily, but that's ni.
    # Better: use r15 for A row base? No, r15 is D.
    # Let's restructure: save A row base in a register that we can reuse.
    # We have r11 for i, and we need to keep it. Let's save A_row_base in [rsp+16] (nk) temporarily? 
    # No, let's just recompute or use a dedicated local.
    # Actually, we can save A_row_base in rax and keep it throughout the j loop.

    mov     [rsp+0], rax         # Save A row base temporarily (overwriting ni, but we have rdi)
    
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

    # A[i][k]: A row base (saved in [rsp+0]) + k * 8
    mov     r14, [rsp+0]
    add     r14, r13
    shl     r14, 3
    add     r14, rbx             # &A[i][k]
    movsd   xmm1, [r14]

    # B[k][j]: B + (k*nj + j) * 8
    mov     r14, r13
    imul    r14, rsi
    add     r14, r12
    shl     r14, 3
    add     r14, r12             # Wait, r12 is j, but we overwrote it? No, r12 is j.
    # Correction: r12 is j. But we need B pointer which is in r12 originally. 
    # We overwrote r12 with j. Let's load B from [rsp+112] instead.
    add     r14, qword ptr [rsp+112]       # &B[k][j]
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
    add     rax, r14             # rax = &C[i][0]
    mov     [rsp+0], rax         # Save C row base

    # F row base: r13 + i * nl * 8
    mov     r12, r11
    imul    r12, rcx
    shl     r12, 3
    add     r12, r13             # r12 = &F[i][0]

    xor     r15, r15             # j = 0 (using r15 for j to avoid conflict)
.Lp2_j:
    cmp     r15, rcx
    jge     .Lp2_i_next

    # F[i][j] address: r12 + j * 8
    mov     rax, r15
    shl     rax, 3
    add     rax, r12             # rax = &F[i][j]

    xorps   xmm0, xmm0

    xor     r14, r14             # k = 0
.Lp2_k:
    cmp     r14, r8
    jge     .Lp2_k_done

    # C[i][k]: C row base (saved in [rsp+0]) + k * 8
    mov     rbx, [rsp+0]
    add     rbx, r14
    shl     rbx, 3
    add     rbx, r14             # Wait, this is wrong.
    # C row base is at [rsp+0], which already includes the row offset.
    # We need C_row_base + k * 8. But C pointer is in r14? No, r14 is k now.
    # Let's reload C pointer from stack if needed, or keep it.
    # C pointer is in r14 initially, but we used r14 for k.
    # Let's load C from [rsp+128]
    add     rbx, qword ptr [rsp+128]       # &C[i][k]
    movsd   xmm1, [rbx]

    # D[k][j]: D + (k * nl + j) * 8
    # D pointer is in r15 initially, but we used r15 for j.
    # Let's load D from [rsp+136]
    mov     rbx, r14
    imul    rbx, rcx
    add     rbx, r15
    shl     rbx, 3
    add     rbx, qword ptr [rsp+136]       # &D[k][j]
    movsd   xmm2, [rbx]

    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1

    inc     r14
    jmp     .Lp2_k
.Lp2_k_done:

    movsd   [rax], xmm0          # F[i][j] = accumulated sum

    inc     r15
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
    add     rax, r9              # rax = &E[i][0]
    mov     [rsp+0], rax         # Save E row base

    # G row base: G + i * nl * 8
    mov     r12, r11
    imul    r12, rcx
    shl     r12, 3
    add     r12, r10             # r12 = &G[i][0]

    xor     r15, r15             # j = 0
.Lp3_j:
    cmp     r15, rcx
    jge     .Lp3_i_next

    # G[i][j] address: r12 + j * 8
    mov     rax, r15
    shl     rax, 3
    add     rax, r12             # rax = &G[i][j]

    xorps   xmm0, xmm0

    xor     r14, r14             # k = 0
.Lp3_k:
    cmp     r14, rsi
    jge     .Lp3_k_done

    # E[i][k]: E row base (saved in [rsp+0]) + k * 8
    mov     rbx, [rsp+0]
    add     rbx, r14
    shl     rbx, 3
    add     rbx, r9              # &E[i][k]
    movsd   xmm1, [rbx]

    # F[k][j]: F + (k * nl + j) * 8
    mov     rbx, r14
    imul    rbx, rcx
    add     rbx, r15
    shl     rbx, 3
    add     rbx, r13             # &F[k][j]
    movsd   xmm2, [rbx]

    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1

    inc     r14
    jmp     .Lp3_k
.Lp3_k_done:

    movsd   [rax], xmm0          # G[i][j] = accumulated sum

    inc     r15
    jmp     .Lp3_j
.Lp3_i_next:
    inc     r11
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
