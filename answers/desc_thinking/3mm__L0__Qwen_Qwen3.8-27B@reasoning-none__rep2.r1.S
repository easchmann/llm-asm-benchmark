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
    sub     rsp, 32

    # Original rsp (after CALL):
    #   [orig_rsp+0]  = return addr
    #   [orig_rsp+8]  = A
    #   [orig_rsp+16] = B
    #   [orig_rsp+24] = F
    #   [orig_rsp+32] = C
    #   [orig_rsp+40] = D
    #   [orig_rsp+48] = G
    #
    # After 6 pushes (48 bytes): rsp = orig_rsp - 48
    #   [rsp+48] = return addr
    #   [rsp+56] = A
    #   [rsp+64] = B
    #   [rsp+72] = F
    #   [rsp+80] = C
    #   [rsp+88] = D
    #   [rsp+96] = G
    #
    # After sub rsp, 32: rsp = orig_rsp - 80
    #   [rsp+80] = return addr
    #   [rsp+88] = A
    #   [rsp+96] = B
    #   [rsp+104] = F
    #   [rsp+112] = C
    #   [rsp+120] = D
    #   [rsp+128] = G

    # Load sizes into callee-saved registers
    mov     r12, rdi        # r12 = ni
    mov     r13, rsi        # r13 = nj
    mov     r14, rdx        # r14 = nk
    mov     r15, rcx        # r15 = nl
    mov     r11, r8         # r11 = nm

    # Load pointers
    mov     r10, r9         # r10 = E
    mov     rbx, [rsp+88]   # rbx = A
    mov     rdi, [rsp+96]   # rdi = B
    mov     rsi, [rsp+104]  # rsi = F
    mov     rdx, [rsp+112]  # rdx = C
    mov     rcx, [rsp+120]  # rcx = D
    mov     r8,  [rsp+128]  # r8  = G

    # =====================================================================
    # Part 1: E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    # =====================================================================

    xor     r9, r9          # i = 0
.Lpart1_i:
    cmp     r9, r12
    jge     .Lpart1_done

    # r9 = i
    # A row: A + i*nk*8
    mov     rax, r9
    imul    rax, r14
    shl     rax, 3
    add     rax, rbx        # rax = &A[i*nk]

    # E row: E + i*nj*8
    mov     r11, r9         # temp for i*nj
    imul    r11, r13
    shl     r11, 3
    add     r11, r10        # r11 = &E[i*nj]

    xor     rax, rax        # j = 0
.Lpart1_j:
    cmp     rax, r13
    jge     .Lpart1_i_next

    # E element pointer: r11 + j*8
    mov     rcx, rax
    shl     rcx, 3
    add     rcx, r11        # rcx = &E[i*nj+j]

    # Initialize accumulator to 0
    xorps   xmm0, xmm0

    # Inner k loop
    xor     r8, r8          # k = 0
.Lpart1_k:
    cmp     r8, r14
    jge     .Lpart1_k_done

    # A[i*nk + k]: (rax saved as A row base, but we used rax for j)
    # A row base was in rax, but we overwrote it. Recompute or save.
    # Let's save A row base in rbx? No, rbx = A base.
    # Recompute: A + i*nk*8 + k*8
    mov     r11, r9
    imul    r11, r14
    add     r11, r8
    shl     r11, 3
    add     r11, rbx        # r11 = &A[i*nk+k]
    movsd   xmm1, [r11]

    # B[k*nj + j]: B + (k*nj+j)*8
    mov     r11, r8
    imul    r11, r13
    add     r11, rax
    shl     r11, 3
    add     r11, rdi        # r11 = &B[k*nj+j]
    movsd   xmm2, [r11]

    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1

    inc     r8
    jmp     .Lpart1_k
.Lpart1_k_done:

    movsd   [rcx], xmm0

    inc     rax
    jmp     .Lpart1_j

.Lpart1_i_next:
    inc     r9
    jmp     .Lpart1_i
.Lpart1_done:

    # =====================================================================
    # Part 2: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    # =====================================================================

    xor     r9, r9          # i = 0 (over nj)
.Lpart2_i:
    cmp     r9, r13
    jge     .Lpart2_done

    # C row: C + i*nm*8
    mov     rax, r9
    imul    rax, r11
    shl     rax, 3
    add     rax, rdx        # rax = &C[i*nm]

    # F row: F + i*nl*8
    mov     r11, r9
    imul    r11, r15
    shl     r11, 3
    add     r11, rsi        # r11 = &F[i*nl]

    xor     rcx, rcx        # j = 0 (over nl)
.Lpart2_j:
    cmp     rcx, r15
    jge     .Lpart2_i_next

    # F element: r11 + j*8
    mov     r8, rcx
    shl     r8, 3
    add     r8, r11         # r8 = &F[i*nl+j]

    xorps   xmm0, xmm0

    # Inner k loop (over nm)
    xor     rax, rax        # k = 0
.Lpart2_k:
    cmp     rax, r11
    jge     .Lpart2_k_done

    # Wait, r11 is F row base now. I need nm in a register.
    # r11 was nm originally but I reused it. Let me use a different approach.
    # Actually I need to reload nm or use a different register.
    # Let me use rdi for k? No, rdi = B.
    # This is getting complicated. Let me use memory for loop bounds.
    # Actually, let me just use r8 for k and recompute.

    # C[i*nm + k]: C + (i*nm+k)*8
    mov     r11, r9
    imul    r11, [rsp-24]   # No, I didn't save nm to stack.
    # Let me save nm to a local slot at the beginning.
    # Actually, I'll just reload nm from r8 (original nm was in r8, but I overwrote it).
    # I need to restructure. Let me save all sizes to local slots.

    # Let me redo this more carefully by saving sizes to stack.
    jmp     .Lpart2_fix     # placeholder

    .size   mm3, .-mm3
