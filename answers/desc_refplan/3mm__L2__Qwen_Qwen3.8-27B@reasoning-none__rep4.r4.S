    .text
    .globl mm3
    .type mm3, @function

mm3:
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    # Arguments on stack (System V calling convention)
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # [rsp+8]  = A
    # [rsp+16] = B
    # [rsp+24] = F
    # [rsp+32] = C
    # [rsp+40] = D
    # [rsp+48] = G

    mov     rbp, rbp          # Keep rbp as stack pointer reference (or we could use rsp)
    mov     r12, rdi          # r12 = ni
    mov     r13, rsi          # r13 = nj
    mov     r14, rdx          # r14 = nk
    mov     rbx, rcx          # rbx = nl
    mov     r15, r8           # r15 = nm
    # r9 = E, keep in r9
    mov     r11, [rsp+8]      # r11 = A
    mov     r10, [rsp+16]     # r10 = B
    # r9 = F is at [rsp+24], but we need F for product 2 and 3
    # Let's store F pointer somewhere safe. We'll reload it when needed.
    # For now, let's use r11 for A, r10 for B.
    # We need:
    # Product 1: E = A * B
    #   X = E (r9), Y = A (r11), Z = B (r10)
    #   p = ni (r12), r = nk (r14), q = nj (r13)
    # Product 2: F = C * D
    #   X = F, Y = C, Z = D
    #   p = nj (r13), r = nm (r15), q = nl (rbx)
    # Product 3: G = E * F
    #   X = G, Y = E, Z = F
    #   p = ni (r12), r = nj (r13), q = nl (rbx)

    # We need to load C, D, G, F from stack
    mov     r11, [rsp+8]      # A
    mov     r10, [rsp+16]     # B
    mov     r11, [rsp+32]     # C (overwriting A, we're done with A after product 1)
    # Wait, we need A and B for product 1. Let's be more careful.
    # Let's save all pointers to stack or in registers we won't clobber.
    # Let's use a different approach: save pointers in stack slots.

    # Save original pointers to stack for later use
    # Stack layout after 6 pushes (48 bytes):
    # [rsp+8]  = A
    # [rsp+16] = B
    # [rsp+24] = F
    # [rsp+32] = C
    # [rsp+40] = D
    # [rsp+48] = G

    # Let's use temporary registers and reload from stack as needed.
    # For product 1: E = A * B
    mov     r11, [rsp+8]      # r11 = A
    mov     r10, [rsp+16]     # r10 = B
    # r9 = E (input argument)
    # p = r12 (ni), r = r14 (nk), q = r13 (nj)

    # ---- Product 1: E = A * B ----
    xor     rsi, rsi          # rsi = i (row index)
.Lp1_row:
    cmp     rsi, r12
    jge     .Lp1_done

    # Compute row pointers
    mov     rax, rsi
    imul    rax, r13          # i * nj
    lea     rdx, [r9 + rax*8] # rdx = E row (output)

    mov     rax, rsi
    imul    rax, r14          # i * nk
    lea     r8, [r11 + rax*8] # r8 = A row (Y)

    # Zero out E row
    mov     rcx, r13          # rcx = q
    mov     rax, rcx
    and     rax, 3            # tail length
    mov     r10, rax          # save tail length
    mov     rax, rcx
    sub     rax, r10
    shr     rax, 2            # number of vector operations

    lea     r11, [rdx + rax*32] # end of vector part
.Lp1_zero_vec:
    vxorpd  ymm0, ymm0, ymm0
    vmovupd [rdx], ymm0
    add     rdx, 32
    cmp     rdx, r11
    jb      .Lp1_zero_vec

    # Zero tail
    mov     rax, r10
    lea     rdx, [r9 + rsi*r13*8 + (r13 - r10)*8] # reload start of tail
.Lp1_zero_tail:
    movq    [rdx], xmm0
    add     rdx, 8
    dec     rax
    jnz     .Lp1_zero_tail

    # K loop
    xor     rax, rax          # rax = k
.Lp1_k:
    cmp     rax, r14
    jge     .Lp1_k_done

    # Broadcast A[i][k]
    mov     rcx, rsi
    imul    rcx, r14
    lea     r11, [r11 + rcx*8 + rax*8] # Hmm, this is getting complicated
    # Let's reload A row and broadcast
    mov     rcx, rsi
    imul    rcx, r14
    lea     r8, [r11 + rcx*8] # A row
    vbroadcastsd ymm1, [r8 + rax*8]

    # Z row pointer: B + k * nj
    mov     rcx, rax
    imul    rcx, r13
    lea     r10, [r10 + rcx*8] # r10 = B row (Z)

    # X row pointer: E + i * nj
    mov     rcx, rsi
    imul    rcx, r13
    lea     rdx, [r9 + rcx*8] # rdx = E row (X)

    # Vector part
    mov     rcx, r13
    and     rcx, 3
    mov     r11, rcx          # save tail
    mov     rcx, r13
    sub     rcx, r11
    shr     rcx, 2            # num vec

    lea     r14, [rdx + rcx*32] # end of vec
.Lp1_vec:
    vmulpd  ymm2, ymm1, [r10]
    vaddpd  [rdx], [rdx], ymm2
    add     rdx, 32
    add     r10, 32
    dec     rcx
    jnz     .Lp1_vec

    # Tail
    mov     rcx, r11
    lea     rdx, [r9 + rsi*r13*8 + (r13 - r11)*8]
    lea     r10, [r10 + (r13 - r11)*8] # Hmm, r10 was advanced by vec part
    # Actually, r10 was advanced by num_vec * 32 bytes
    # So r10 is at the start of tail
.Lp1_tail:
    vmulsd  xmm2, ymm1, [r10]
    vaddsd  xmm2, xmm2, [rdx]
    vmovsd  [rdx], xmm2
    add     rdx, 8
    add     r10, 8
    dec     rcx
    jnz     .Lp1_tail

    inc     rax
    jmp     .Lp1_k
.Lp1_k_done:
    inc     rsi
    jmp     .Lp1_row
.Lp1_done:

    # ---- Product 2: F = C * D ----
    # Load C and D
    mov     r11, [rsp+32]     # C
    mov     r10, [rsp+40]     # D
    mov     r9, [rsp+24]      # F (X)

    # p = r13 (nj), r = r15 (nm), q = rbx (nl)
    xor     rsi, rsi
.Lp2_row:
    cmp     rsi, r13
    jge     .Lp2_done

    # X row: F + i * nl
    mov     rax, rsi
    imul    rax, rbx
    lea     rdx, [r9 + rax*8]

    # Y row: C + i * nm
    mov     rax, rsi
    imul    rax, r15
    lea     r8, [r11 + rax*8]

    # Zero X row
    mov     rcx, rbx
    mov     rax, rcx
    and     rax, 3
    mov     r10, rax          # tail
    mov     rax, rcx
    sub     rax, r10
    shr     rax, 2

    lea     r11, [rdx + rax*32]
.Lp2_zero_vec:
    vxorpd  ymm0, ymm0, ymm0
    vmovupd [rdx], ymm0
    add     rdx, 32
    cmp     rdx, r11
    jb      .Lp2_zero_vec

    mov     rax, r10
    lea     rdx, [r9 + rsi*rbx*8 + (rbx - r10)*8]
.Lp2_zero_tail:
    movq    [rdx], xmm0
    add     rdx, 8
    dec     rax
    jnz     .Lp2_zero_tail

    # K loop
    xor     rax, rax
.Lp2_k:
    cmp     rax, r15
    jge     .Lp2_k_done

    # Broadcast C[i][k]
    mov     rcx, rsi
    imul    rcx, r15
    lea     r8, [r11 + rcx*8]
    vbroadcastsd ymm1, [r8 + rax*8]

    # Z row: D + k * nl
    mov     rcx, rax
    imul    rcx, rbx
    lea     r10, [r10 + rcx*8]

    # X row: F + i * nl
    mov     rcx, rsi
    imul    rcx, rbx
    lea     rdx, [r9 + rcx*8]

    # Vector part
    mov     rcx, rbx
    and     rcx, 3
    mov     r11, rcx
    mov     rcx, rbx
    sub     rcx, r11
    shr     rcx, 2

    lea     r14, [rdx + rcx*32]
.Lp2_vec:
    vmulpd  ymm2, ymm1, [r10]
    vaddpd  [rdx], [rdx], ymm2
    add     rdx, 32
    add     r10, 32
    dec     rcx
    jnz     .Lp2_vec

    mov     rcx, r11
    lea     rdx, [r9 + rsi*rbx*8 + (rbx - r11)*8]
.Lp2_tail:
    vmulsd  xmm2, ymm1, [r10]
    vaddsd  xmm2, xmm2, [rdx]
    vmovsd  [rdx], xmm2
    add     rdx, 8
    add     r10, 8
    dec     rcx
    jnz     .Lp2_tail

    inc     rax
    jmp     .Lp2_k
.Lp2_k_done:
    inc     rsi
    jmp     .Lp2_row
.Lp2_done:

    # ---- Product 3: G = E * F ----
    mov     r9, [rsp+24]      # F (Z)
    mov     r11, r9           # E is in r9 from original, but we need to reload
    # Actually, E was in r9 at start. Let's use a different register.
    # Let's reload E from r9 (original)
    # We saved original r9 at the start. Let's use a new approach.

    # Load G
    mov     r14, [rsp+48]     # G (X)
    # E is the original r9
    # F is at [rsp+24]

    # p = r12 (ni), r = r13 (nj), q = rbx (nl)
    xor     rsi, rsi
.Lp3_row:
    cmp     rsi, r12
    jge     .Lp3_done

    # X row: G + i * nl
    mov     rax, rsi
    imul    rax, rbx
    lea     rdx, [r14 + rax*8]

    # Y row: E + i * nj
    # E is original r9
    mov     rax, rsi
    imul    rax, r13
    lea     r8, [r9 + rax*8]

    # Zero X row
    mov     rcx, rbx
    mov     rax, rcx
    and     rax, 3
    mov     r10, rax
    mov     rax, rcx
    sub     rax, r10
    shr     rax, 2

    lea     r11, [rdx + rax*32]
.Lp3_zero_vec:
    vxorpd  ymm0, ymm0, ymm0
    vmovupd [rdx], ymm0
    add     rdx, 32
    cmp     rdx, r11
    jb      .Lp3_zero_vec

    mov     rax, r10
    lea     rdx, [r14 + rsi*rbx*8 + (rbx - r10)*8]
.Lp3_zero_tail:
    movq    [rdx], xmm0
    add     rdx, 8
    dec     rax
    jnz     .Lp3_zero_tail

    # K loop
    xor     rax, rax
.Lp3_k:
    cmp     rax, r13
    jge     .Lp3_k_done

    # Broadcast E[i][k]
    mov     rcx, rsi
    imul    rcx, r13
    lea     r8, [r9 + rcx*8]
    vbroadcastsd ymm1, [r8 + rax*8]

    # Z row: F + k * nl
    mov     r10, [rsp+24]     # reload F
    mov     rcx, rax
    imul    rcx, rbx
    lea     r10, [r10 + rcx*8]

    # X row: G + i * nl
    mov     rcx, rsi
    imul    rcx, rbx
    lea     rdx, [r14 + rcx*8]

    # Vector part
    mov     rcx, rbx
    and     rcx, 3
    mov     r11, rcx
    mov     rcx, rbx
    sub     rcx, r11
    shr     rcx, 2

    lea     r15, [rdx + rcx*32]
.Lp3_vec:
    vmulpd  ymm2, ymm1, [r10]
    vaddpd  [rdx], [rdx], ymm2
    add     rdx, 32
    add     r10, 32
    dec     rcx
    jnz     .Lp3_vec

    mov     rcx, r11
    lea     rdx, [r14 + rsi*rbx*8 + (rbx - r11)*8]
.Lp3_tail:
    vmulsd  xmm2, ymm1, [r10]
    vaddsd  xmm2, xmm2, [rdx]
    vmovsd  [rdx], xmm2
    add     rdx, 8
    add     r10, 8
    dec     rcx
    jnz     .Lp3_tail

    inc     rax
    jmp     .Lp3_k
.Lp3_k_done:
    inc     rsi
    jmp     .Lp3_row
.Lp3_done:

    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .size mm3, .-mm3
