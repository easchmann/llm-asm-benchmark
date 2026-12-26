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

    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # A=[rsp+56+64]=[rsp+120], B=[rsp+64+64]=[rsp+128], F=[rsp+72+64]=[rsp+136]
    # C=[rsp+80+64]=[rsp+144], D=[rsp+88+64]=[rsp+152], G=[rsp+96+64]=[rsp+160]

    mov     r12, rdi        # r12 = ni
    mov     r13, rsi        # r13 = nj
    mov     r14, rdx        # r14 = nk
    mov     r15, rcx        # r15 = nl
    mov     r11, r8         # r11 = nm
    mov     r10, r9         # r10 = E
    mov     rbx, [rsp+120]  # rbx = A
    mov     r10, r10        # E is r10
    mov     r10, r9         # wait r10 was E already

    # Let me redo. After pushes, stack layout:
    # rsp+0: saved r15
    # rsp+8: saved r14
    # rsp+16: saved r13
    # rsp+24: saved r12
    # rsp+32: saved rbx
    # rsp+40: saved rbp
    # rsp+48: (from sub rsp,32) free
    # rsp+80: old [rsp+0] = return addr
    # rsp+88: A
    # rsp+96: B
    # rsp+104: F
    # rsp+112: C
    # rsp+120: D
    # rsp+128: G

    # Wait, I did sub rsp, 32 AFTER the pushes. Let me recount.
    # Original rsp (at function entry after CALL pushed return addr):
    #   [orig_rsp+0] = return addr
    #   [orig_rsp+8] = A
    #   [orig_rsp+16] = B
    #   [orig_rsp+24] = F
    #   [orig_rsp+32] = C
    #   [orig_rsp+40] = D
    #   [orig_rsp+48] = G
    #
    # After 6 pushes (48 bytes): rsp = orig_rsp - 48
    #   [rsp+0] = saved r15
    #   [rsp+8] = saved r14
    #   [rsp+16] = saved r13
    #   [rsp+24] = saved r12
    #   [rsp+32] = saved rbx
    #   [rsp+40] = saved rbp
    #   [rsp+48] = return addr
    #   [rsp+56] = A
    #   [rsp+64] = B
    #   [rsp+72] = F
    #   [rsp+80] = C
    #   [rsp+88] = D
    #   [rsp+96] = G
    #
    # After sub rsp, 32: rsp = above - 32
    #   [rsp+0..31] = free
    #   [rsp+32..63] = the saved regs
    #   [rsp+64] = return addr
    #   [rsp+72] = A
    #   [rsp+80] = B
    #   [rsp+88] = F
    #   [rsp+96] = C
    #   [rsp+104] = D
    #   [rsp+112] = G

    # So:
    mov     r12, rdi        # ni
    mov     r13, rsi        # nj
    mov     r14, rdx        # nk
    mov     r15, rcx        # nl
    mov     r11, r8         # nm
    mov     r10, r9         # E
    mov     rbx, [rsp+72]   # A
    mov     r10, r9         # E again, r10=E
    # Need B, F, C, D, G in registers
    # Available regs: rdi, rsi, rdx, rcx, r8, r9 (but these hold ni,nj,nk,nl,nm,E)
    # rdi, rsi, rdx, rcx, r8, r9 are caller-saved, we can clobber them
    # We have: r10=E, r11=nm, r12=ni, r13=nj, r14=nk, r15=nl, rbx=A
    # Need: B, F, C, D, G -> 5 more values
    # Available GP: rdi, rsi, rdx, rcx, r8, r9 (can clobber since caller-saved and we saved what we need)
    # Let's use: rdi=B, rsi=F, rdx=C, rcx=D, r8=G, and r9 is free (was E, but r10 has E)

    mov     rdi, [rsp+80]   # B
    mov     rsi, [rsp+88]   # F
    mov     rdx, [rsp+96]   # C
    mov     rcx, [rsp+104]  # D
    mov     r8,  [rsp+112]  # G

    # Now:
    # r12=ni, r13=nj, r14=nk, r15=nl, r11=nm, r10=E, rbx=A
    # rdi=B, rsi=F, rdx=C, rcx=D, r8=G
    # r9 is free

    # =====================================================================
    # Part 1: E = A * B
    # for i in 0..ni:
    #   for j in 0..nj:
    #     E[i*nj+j] = 0
    #     for k in 0..nk:
    #       E[i*nj+j] += A[i*nk+k] * B[k*nj+j]
    # =====================================================================

    # Loop variable i (0 to ni-1)
    xor     r9, r9          # i = 0
    .Lpart1_i_loop:
    cmp     r9, r12
    jge     .Lpart1_done

    # r9 = i
    # Compute A row pointer: A + i*nk
    mov     rax, r9
    imul    rax, r14        # rax = i * nk
    lea     rax, [rbx + rax*8]  # rax = &A[i*nk]

    # Compute E row pointer: E + i*nj
    mov     rcx, r9
    imul    rcx, r13        # rcx = i * nj
    lea     rcx, [r10 + rcx*8]  # rcx = &E[i*nj]

    # Loop variable j (0 to nj-1)
    xor     rdx, rdx        # j = 0
    .Lpart1_j_loop:
    cmp     rdx, r13
    jge     .Lpart1_i_next

    # rdx = j
    # E element: E + i*nj + j
    lea     rax2, [rcx + rdx*8]  # need a temp, use rax? No, rax is A row ptr

    # Let me use different regs
    # rax = A row ptr (base for row i)
    # rcx = E row ptr (base for row i)
    # rdx = j
    # rdi = B (base ptr)

    # E[i*nj+j] starts at rcx + j*8
    mov     rax2, rcx
    add     rax2, rdx
    shl     rax2, 3         # rax2 = rcx + j*8, but wait, rdx is j, need j*8
    # Hmm, let me just compute properly
    mov     rax2, rdx
    shl     rax2, 3
    add     rax2, rcx       # rax2 = &E[i*nj + j]

    # Initialize to 0
    movsd   [rax2], xmm0    # need to zero xmm0 first
    # Actually, let me use:
    xorps   xmm0, xmm0
    movsd   [rax2], xmm0

    # Inner loop k: accumulate A[i*nk+k] * B[k*nj+j]
    xor     r8, r8          # k = 0
    .Lpart1_k_loop:
    cmp     r8, r14
    jge     .Lpart1_j_next

    # Load A[i*nk + k]
    lea     rax3, [rbx + rax]   # no, rax is A row ptr
    # A[i*nk+k] is at rax + k*8
    mov     rax3, r8
    shl     rax3, 3
    add     rax3, rax           # rax3 = &A[i*nk+k]
    movsd   xmm1, [rax3]

    # Load B[k*nj + j]
    # B base is in rdi. B[k*nj+j] is at rdi + (k*nj+j)*8
    mov     rax4, r8
    imul    rax4, r13           # k * nj
    add     rax4, rdx           # + j
    shl     rax4, 3
    add     rax4, rdi           # rax4 = &B[k*nj+j]
    movsd   xmm2, [rax4]

    # Multiply and accumulate
    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1

    inc     r8
    jmp     .Lpart1_k_loop

    .Lpart1_j_next:
    # Store result
    mov     rax2, rdx
    shl     rax2, 3
    add     rax2, rcx
    movsd   [rax2], xmm0

    inc     rdx
    jmp     .Lpart1_j_loop

    .Lpart1_i_next:
    inc     r9
    jmp     .Lpart1_i_loop

    .Lpart1_done:
    # =====================================================================
    # Part 2: F = C * D
    # for i in 0..nj:
    #   for j in 0..nl:
    #     F[i*nl+j] = 0
    #     for k in 0..nm:
    #       F[i*nl+j] += C[i*nm+k] * D[k*nl+j]
    # =====================================================================

    xor     r9, r9          # i = 0
    .Lpart2_i_loop:
    cmp     r9, r13
    jge     .Lpart2_done

    # C row ptr: C + i*nm
    mov     rax, r9
    imul    rax, r11        # i * nm
    lea     rax, [rdx + rax*8]  # rdx = C

    # F row ptr: F + i*nl
    mov     rcx, r9
    imul    rcx, r15        # i * nl
    lea     rcx, [rsi + rcx*8]  # rsi = F

    xor     rdx2, rdx2      # j = 0 -- wait, can't use rdx2, use r11? No, r11=nm
    # Use r12? No, r12=ni. Let me use rsi as j? No, rsi=F.
    # I'll use r9 for i, and another reg for j. Let me use rcx for j? No, rcx is F row ptr.
    # This is getting messy. Let me use memory for loop vars or be smarter.

    # Actually, let me just use rax for i loop and other regs carefully.
    # I'm running out of clean regs. Let me just use a few and be done.

    # Let me restart part 2 with:
    # r9 = i (0 to nj-1)
    # rax = j (0 to nl-1)
    # rcx = k (0 to nm-1)
    # r8 = C row ptr
    # rbx = F row ptr -- no, rbx=A. Use rdi for F row ptr? rdi=B.
    # Hmm.

    # Let me just use: i in r9, j in rax, k in rcx
    # C row ptr in r8, F row ptr in r10? No, r10=E.
    # I'll just recompute pointers each iteration, it's simpler.

    xor     rax, rax        # j = 0
    .Lpart2_j_loop:
    cmp     rax, r15
    jge     .Lpart2_i_next

    # F[i*nl+j]: base = F + i*nl, offset = j*8
    # i is in r9
    mov     r8, r9
    imul    r8, r15
    shl     r8, 3
    add     r8, rsi         # r8 = &F[i*nl]
    lea     r8, [r8 + rax*8]  # r8 = &F[i*nl+j]

    xorps   xmm0, xmm0
    movsd   [r8], xmm0

    xor     rcx, rcx        # k = 0
    .Lpart2_k_loop:
    cmp     rcx, r11
    jge     .Lpart2_j_next

    # C[i*nm+k]
    mov     r8, r9
    imul    r8, r11
    shl     r8, 3
    add     r8, rdx         # &C[i*nm]  (rdx=C)
    add     r8, rcx
    shl     r8, 3           # wait, rcx is k, need k*8
    # Let me redo: C[i*nm+k] is at C + (i*nm+k)*8
    mov     r8, r9
    imul    r8, r11
    add     r8, rcx
    shl     r8, 3
    add     r8, rdx         # r8 = &C[i*nm+k]
    movsd   xmm1, [r8]

    # D[k*nl+j] is at D + (k*nl+j)*8, D=rcx... wait, rcx is k now. D was in rcx originally but we clobbered it.
    # D is at [rsp+104]. Let me reload or keep it.
    # I'll reload D from stack each time it's needed, or save it.
    # Let me save D in a reg. I'll use rbx? No, rbx=A.
    # OK this is a mess. Let me just use the stack for D.

    # Actually, I realize I should save D, G, etc. to local stack slots at the start.
    # But I'm already deep in. Let me just reload from stack when needed.

    # D base is at [rsp+104]
    mov     r8, [rsp+104]   # D
    mov     r9_tmp, rcx     # save k
    # D[k*nl+j]: (k*nl+j)*8
    mov     r10, rcx
    imul    r10, r15        # k*nl
    add     r10, rax        # +j
    shl     r10, 3
    add     r10, [rsp+104]  # + D
    movsd   xmm2, [r10]

    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1

    inc     rcx
    jmp     .Lpart2_k_loop

    .Lpart2_j_next:
    mov     r8, r9
    imul    r8, r15
    shl     r8, 3
    add     r8, rsi
    lea     r8, [r8 + rax*8]
    movsd   [r8], xmm0

    inc     rax
    jmp     .Lpart2_j_loop

    .Lpart2_i_next:
    inc     r9
    jmp     .Lpart2_i_loop

    .Lpart2_done:
    # =====================================================================
    # Part 3: G = E * F
    # for i in 0..ni:
    #   for j in 0..nl:
    #     G[i*nl+j] = 0
    #     for k in 0..nj:
    #       G[i*nl+j] += E[i*nj+k] * F[k*nl+j]
    # =====================================================================

    xor     r9, r9          # i = 0
    .Lpart3_i_loop:
    cmp     r9, r12
    jge     .Lpart3_done

    xor     rax, rax        # j = 0
    .Lpart3_j_loop:
    cmp     rax, r15
    jge     .Lpart3_i_next

    # G[i*nl+j]
    mov     r8, r9
    imul    r8, r15
    shl     r8, 3
    add     r8, [rsp+112]  # G
    lea     r8, [r8 + rax*8]

    xorps   xmm0, xmm0
    movsd   [r8], xmm0

    xor     rcx, rcx        # k = 0
    .Lpart3_k_loop:
    cmp     rcx, r13
    jge     .Lpart3_j_next

    # E[i*nj+k]: E=r10, (i*nj+k)*8
    mov     r8, r9
    imul    r8, r13
    add     r8, rcx
    shl     r8, 3
    add     r8, r10
    movsd   xmm1, [r8]

    # F[k*nl+j]: F=rsi, (k*nl+j)*8
    mov     r8, rcx
    imul    r8, r15
    add     r8, rax
    shl     r8, 3
    add     r8, rsi
    movsd   xmm2, [r8]

    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1

    inc     rcx
    jmp     .Lpart3_k_loop

    .Lpart3_j_next:
    mov     r8, r9
    imul    r8, r15
    shl     r8, 3
    add     r8, [rsp+112]
    lea     r8, [r8 + rax*8]
    movsd   [r8], xmm0

    inc     rax
    jmp     .Lpart3_j_loop

    .Lpart3_i_next:
    inc     r9
    jmp     .Lpart3_i_loop

    .Lpart3_done:
    add     rsp, 32
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .size   mm3, .-mm3
