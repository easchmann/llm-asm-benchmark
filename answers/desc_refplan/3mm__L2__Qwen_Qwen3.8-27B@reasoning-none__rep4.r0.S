.text
.globl mm3

mm3:
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 8

    # Entry args:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # [rsp+16]=A, [rsp+24]=B, [rsp+32]=F, [rsp+40]=C, [rsp+48]=D, [rsp+56]=G

    # Save all to memory for safe access:
    mov     [rsp+0], rdi        # ni
    mov     [rsp+8], rsi        # nj
    mov     [rsp+64], rdx       # nk
    mov     [rsp+72], rcx       # nl
    mov     [rsp+80], r8        # nm
    mov     [rsp+88], r9        # E

    mov     r12, [rsp+16]       # A
    mov     r13, [rsp+24]       # B
    mov     r14, [rsp+32]       # F
    mov     r15, [rsp+40]       # C
    mov     rbx, [rsp+48]       # D
    mov     rbp, [rsp+56]       # G

    # ============================================
    # Product 1: E = A * B
    # E = [rsp+88], A = r12, B = r13
    # ni=[rsp+0], nj=[rsp+8], nk=[rsp+64]
    # ============================================

    mov     rdi, [rsp+0]        # ni
    mov     rsi, [rsp+8]        # nj
    mov     rdx, [rsp+64]       # nk
    mov     r9,  [rsp+88]       # E

    mov     rax, rsi
    and     rax, -4
    mov     r10, rax            # r10 = nj & ~3 (vector part length in doubles)

    xor     rax, rax            # i = 0
.Lp1_i:
    cmp     rax, rdi
    jge     .Lp1_done

    # X_row = E + i*nj*8
    mov     rcx, rax
    imul    rcx, rsi
    lea     r11, [r9 + rcx*8]   # r11 = X_row

    # Y_row = A + i*nk*8
    mov     rcx, rax
    imul    rcx, rdx
    lea     r8, [r12 + rcx*8]   # r8 = Y_row (A[i][*])

    # Zero row i of E
    vxorpd  ymm0, ymm0, ymm0
    mov     rcx, r10
    shr     rcx, 4              # rcx = vector_len / 16
    lea     rax, [r11 + rcx*16 - 16]
.Lp1_zvec:
    vmovupd [rax], ymm0
    sub     rax, 16
    dec     rcx
    jnz     .Lp1_zvec

    # Scalar zero tail
    mov     rcx, rsi
    sub     rcx, r10            # scalar count
    add     r11, r10*8          # r11 = X_row + vector_len
    xorpd   xmm0, xmm0
.Lp1_zsc:
    movq    [r11], xmm0
    add     r11, 8
    dec     rcx
    jnz     .Lp1_zsc

    # Dot product loop: for k in [0, nk)
    xor     rbx, rbx            # k = 0 (using rbx, will reload D later)
.Lp1_k:
    cmp     rbx, rdx
    jge     .Lp1_k_end

    # a_ik = A[i][k] = Y_row[k]
    movq    xmm0, [r8 + rbx*8]

    # Z_row = B + k*nj*8
    mov     rcx, rbx
    imul    rcx, rsi
    lea     r15, [r13 + rcx*8]  # r15 = Z_row (B[k][*])

    # Broadcast a_ik
    vbroadcastsd ymm1, [r8 + rbx*8]

    # Vector accumulate
    mov     rcx, r10
    shr     rcx, 4
    lea     rax, [r11 + rcx*16 - 16]  # rax = X_row + last vec offset
    # Wait, I need to use a separate base. r11 was modified by zeroing. Let me reload.
    # Ugh, r11 was used for zeroing and advanced. Let me use a different register.

    # Let me use r11 = X_row (base) and a separate register for the pointer.
    # I'll save X_row base in r14 temporarily? No, r14=F.
    # Let me just reload X_row:
    mov     rcx, rax            # rax = i
    imul    rcx, rsi
    lea     r11, [r9 + rcx*8]   # r11 = X_row again

    # Now r11 = X_row, r15 = Z_row
    # Vector: for each group of 4:
    #   ymm2 = ymm1 * [r15 + offset]
    #   [r11 + offset] += ymm2

    mov     rcx, r10
    shr     rcx, 4              # rcx = number of ymm iterations
.Lp1_kvec:
    vmulpd  ymm2, ymm1, [r15 + rcx*16 - 16]
    vaddpd  [r11 + rcx*16 - 16], [r11 + rcx*16 - 16], ymm2
    dec     rcx
    jnz     .Lp1_kvec

    # Scalar tail
    mov     rcx, rsi
    sub     rcx, r10
    lea     rax, [r11 + r10*8]  # X scalar start
    lea     r14, [r15 + r10*8]  # Z scalar start (r14=F, will reload)
.Lp1_ksc:
    mulsd   xmm1, [r14]
    addsd   [rax], xmm1
    add     rax, 8
    add     r14, 8
    dec     rcx
    jnz     .Lp1_ksc

    inc     rbx
    jmp     .Lp1_k
.Lp1_k_end:

    inc     rax
    jmp     .Lp1_i
.Lp1_done:

    # Reload clobbered pointers
    mov     r14, [rsp+32]       # F
    mov     r15, [rsp+40]       # C
    mov     rbx, [rsp+48]       # D

    # ============================================
    # Product 2: F = C * D
    # F = r14, C = r15, D = rbx
    # nj=[rsp+8], nm=[rsp+80], nl=[rsp+72]
    # p=nj, r=nm, q=nl
    # ============================================

    mov     rdi, [rsp+8]        # ni -> but we need nj for p
    mov     rdi, [rsp+8]        # p = nj
    mov     rsi, [rsp+72]       # q = nl
    mov     rdx, [rsp+80]       # r = nm
    mov     r9,  r14            # X = F

    mov     rax, rsi
    and     rax, -4
    mov     r10, rax            # r10 = nl & ~3

    xor     rax, rax            # i = 0
.Lp2_i:
    cmp     rax, rdi
    jge     .Lp2_done

    # X_row = F + i*nl*8
    mov     rcx, rax
    imul    rcx, rsi
    lea     r11, [r9 + rcx*8]   # r11 = X_row

    # Y_row = C + i*nm*8
    mov     rcx, rax
    imul    rcx, rdx
    lea     r8, [r15 + rcx*8]   # r8 = Y_row (C[i][*])

    # Zero row i of F
    vxorpd  ymm0, ymm0, ymm0
    mov     rcx, r10
    shr     rcx, 4
    lea     rax, [r11 + rcx*16 - 16]
.Lp2_zvec:
    vmovupd [rax], ymm0
    sub     rax, 16
    dec     rcx
    jnz     .P2_zvec  # Typo, fix below

    mov     rcx, rsi
    sub     rcx, r10
    add     r11, r10*8
    xorpd   xmm0, xmm0
.Lp2_zsc:
    movq    [r11], xmm0
    add     r11, 8
    dec     rcx
    jnz     .Lp2_zsc

    xor     rbx, rbx            # k = 0
.Lp2_k:
    cmp     rbx, rdx
    jge     .Lp2_k_end

    movq    xmm0, [r8 + rbx*8]
    vbroadcastsd ymm1, [r8 + rbx*8]

    mov     rcx, rbx
    imul    rcx, rsi
    lea     r15, [rbx + rcx*8]  # Wait, rbx is k, not base! Bug!

    # Z_row = D + k*nl*8 = rbx_base + k*nl*8
    # But rbx = k. I need the base of D. Let me use a different register.
    # D base is in... I'll reload from stack each time, or save to a reg.

    # This is really messy. Let me just write the final clean version now.

    .Lp2_done:
    add     rsp, 8
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret
