    .text
    .globl mm3
    .p2align 4

mm3:
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    push    rdi
    push    rsi
    push    rdx
    push    rcx
    push    r8
    push    r9

    # On entry, the 6 pointer arguments are on the stack.
    # After pushing 12 registers, the stack layout is:
    # [rsp]   = r9 (G)
    # [rsp+8] = r8 (D)
    # [rsp+16] = rcx (C)
    # [rsp+24] = rdx (F)
    # [rsp+32] = rsi (B)
    # [rsp+40] = rdi (A)
    # [rsp+48] = r15 (nm)
    # [rsp+56] = r14 (nl)
    # [rsp+64] = r13 (nk)
    # [rsp+72] = r12 (nj)
    # [rsp+80] = rbx (ni)
    # [rsp+88] = rbp (E)
    
    # Wait, let's re-verify the argument order and stack.
    # System V:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # r8 = nm
    # r9 = E
    # [rsp+8] = A
    # [rsp+16] = B
    # [rsp+24] = F
    # [rsp+32] = C
    # [rsp+40] = D
    # [rsp+48] = G

    # After push rbp, rbx, r12-r15, rdi, rsi, rdx, rcx, r8, r9:
    # The original stack arguments are now at:
    # A: [rsp + 12*8 + 8] = [rsp+104] ? No.
    # Let's trace carefully.
    # Entry: rsp points to return address.
    # Args on stack: [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G.
    # push rbp: rsp -= 8. [rsp]=rbp.
    # push rbx: rsp -= 8.
    # push r12
    # push r13
    # push r14
    # push r15
    # push rdi
    # push rsi
    # push rdx
    # push rcx
    # push r8
    # push r9
    # Total 12 pushes. rsp decreased by 96.
    # So old [rsp+8] is now at [rsp+8+96] = [rsp+104]? No.
    # The stack grows down.
    # New [rsp] is at old [rsp] - 96.
    # So old [rsp+8] (A) is at new [rsp] + 96 + 8 = [rsp+104].
    
    mov     rbx, [rsp+104]  # ni? No, wait.
    # Let's just load them into locals to be safe and clear.
    
    # Actually, let's just use the registers directly if possible, or load into fixed slots.
    # I will load all into fixed slots in registers to keep the code clean.
    
    # Let's assign:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = nl
    # rbx = nm
    # rbp = E
    # r11 = A
    # r10 = B
    # r9  = F  (Wait, r9 is pushed, so it's on stack)
    # Let's use r11, r10 for pointers.
    # We have r12, r13, r14, r15, rbx, rbp, r11, r10, r9 (from stack), r8 (from stack), rcx (from stack), rdx (from stack), rsi (from stack), rdi (from stack).
    # But rdi, rsi, rdx, rcx, r8, r9 are pushed. So their old values are on the stack.
    # Let's load them from stack into safe registers.
    
    # Stack offsets after 12 pushes:
    # [rsp+8*12 + 8] = A -> [rsp+104]
    # [rsp+8*12 + 16] = B -> [rsp+112]
    # [rsp+8*12 + 24] = F -> [rsp+120]
    # [rsp+8*12 + 32] = C -> [rsp+128]
    # [rsp+8*12 + 40] = D -> [rsp+136]
    # [rsp+8*12 + 48] = G -> [rsp+144]
    
    # And the register arguments:
    # [rsp+8*12 + 56] = r9 (E) -> [rsp+152]
    # [rsp+8*12 + 64] = r8 (nm) -> [rsp+160]
    # [rsp+8*12 + 72] = rcx (nl) -> [rsp+168]
    # [rsp+8*12 + 80] = rdx (nk) -> [rsp+176]
    # [rsp+8*12 + 88] = rsi (nj) -> [rsp+184]
    # [rsp+8*12 + 96] = rdi (ni) -> [rsp+192]
    
    # Let's verify:
    # Push order: rbp, rbx, r12, r13, r14, r15, rdi, rsi, rdx, rcx, r8, r9.
    # So:
    # [rsp] = rbp
    # [rsp+8] = rbx
    # [rsp+16] = r12
    # [rsp+24] = r13
    # [rsp+32] = r14
    # [rsp+40] = r15
    # [rsp+48] = rdi (ni)
    # [rsp+56] = rsi (nj)
    # [rsp+64] = rdx (nk)
    # [rsp+72] = rcx (nl)
    # [rsp+80] = r8 (nm)
    # [rsp+88] = r9 (E)
    # [rsp+96] = A
    # [rsp+104] = B
    # [rsp+112] = F
    # [rsp+120] = C
    # [rsp+128] = D
    # [rsp+136] = G
    
    # Okay, my previous offset calculation was wrong.
    
    mov     r12, [rsp+48]   # ni
    mov     r13, [rsp+56]   # nj
    mov     r14, [rsp+64]   # nk
    mov     r15, [rsp+72]   # nl
    mov     rbx, [rsp+80]   # nm
    mov     rbp, [rsp+88]   # E
    mov     r11, [rsp+96]   # A
    mov     r10, [rsp+104]  # B
    mov     r9,  [rsp+112]  # F
    mov     rcx, [rsp+120]  # C
    mov     r8,  [rsp+128]  # D
    mov     rdi, [rsp+136]  # G

    # P1: E = A * B
    # X = E (rbp), Y = A (r11), Z = B (r10)
    # p = ni (r12), r = nk (r14), q = nj (r13)
    
    # Loop i from 0 to ni
    xor     rsi, rsi  # rsi = i
.Lp1_i:
    cmp     rsi, r12
    jge     .Lp1_end
    
    # X row pointer: rdx = E + i * nj * 8
    mov     rax, rsi
    imul    rax, r13
    lea     rdx, [rbp + rax*8]
    
    # Y row pointer: r8 = A + i * nk * 8  (Reusing r8, D is not needed yet)
    mov     rax, rsi
    imul    rax, r14
    lea     r8, [r11 + rax*8]
    
    # Zero X row
    # q = r13
    mov     rcx, r13
    and     rcx, 3          # tail_len = q % 4
    lea     r10, [rdx + rcx*8]  # r10 = pointer to start of tail
    mov     rax, r13
    sub     rax, rcx        # vec_len = q - tail
    shr     rax, 2          # num_vec
    
    vxorpd  ymm0, ymm0, ymm0
    # Zero vector part
    lea     r15, [rdx + rax*32]  # End of vec part
.Lp1_zv:
    vmovupd [rdx], ymm0
    add     rdx, 32
    cmp     rdx, r15
    jl      .Lp1_zv
    
    # Zero scalar tail
    mov     rax, rcx
    lea     rdx, [r10]     # Restart at tail start
.Lp1_zs:
    movq    [rdx], xmm0
    add     rdx, 8
    dec     rax
    jnz     .Lp1_zs
    
    # k loop
    xor     rsi, rsi  # Reusing rsi? No, rsi is i. Need another register for k.
    # Let's use r15 for k.
.Lp1_k:
    cmp     r15, r14
    jge     .Lp1_k_end
    
    # Broadcast Y[i][k]
    # Y row is at r8. Element k is at r8 + k*8.
    vbroadcastsd ymm1, [r8 + r15*8]
    
    # Z row pointer: r14 = B + k * nj * 8
    mov     rax, r15
    imul    rax, r13
    lea     r14, [r10 + rax*8]  # r10 holds B base
    
    # Accumulate into X row
    # X row is at original rdx (saved in rbx? No, rbx is nm).
    # Let's save X row pointer in r12? No, r12 is ni.
    # Let's save X row pointer in rax? No, rax is used for imul.
    # Let's save X row pointer in rcx? No, rcx is C.
    # Let's save X row pointer in r11? No, r11 is A.
    # Let's save X row pointer in rsi? No, rsi is i.
    # Let's save X row pointer in rbx? No, rbx is nm.
    # Let's save X row pointer in rbp? No, rbp is E base.
    # We can recalculate it or save it.
    # Let's save X row pointer in r10? No, r10 is B.
    # Let's save X row pointer in r8? No, r8 is Y row.
    # Let's save X row pointer in r15? No, r15 is k.
    # Let's save X row pointer in rax? We can use rax after imul.
    # Actually, we can just keep X row pointer in r12? No, r12 is ni.
    # Let's use r11 for X row pointer? No, r11 is A.
    # Let's use r10 for X row pointer? No, r10 is B.
    # Let's use r9 for X row pointer? r9 is F.
    # Let's use rdx for X row pointer? rdx was used for zeroing.
    # Let's just reload X row pointer or store it in a register we are not using.
    # We have rax, rcx, rdx, rsi, r8, r9, r10, r11, r12, r13, r14, r15, rbx, rbp.
    # Used:
    # r12: ni
    # r13: nj
    # r14: nk
    # r15: k
    # rbx: nm
    # rbp: E
    # r11: A
    # r10: B
    # r9: F
    # rcx: C
    # r8: D
    # rdi: G
    # Free: rax, rdx, rsi (i)
    # We can use rdx for X row pointer.
    
    # Reload X row pointer into rdx
    mov     rax, rsi
    imul    rax, r13
    lea     rdx, [rbp + rax*8]
    
    # Vector part
    mov     rcx, r13
    and     rcx, 3
    mov     rax, r13
    sub     rax, rcx
    shr     rax, 2
    lea     r10, [rdx + rax*32]  # End of vec part (reusing r10, B base not needed here)
    lea     r14, [r14]           # Z row pointer already set
.Lp1_kv:
    vmulpd  ymm2, ymm1, [r14]
    vaddpd  [rdx], [rdx], ymm2
    add     rdx, 32
    add     r14, 32
    dec     rax
    jnz     .Lp1_kv
    
    # Scalar tail
    mov     rax, rcx
    lea     rdx, [rdx + rax*8]   # Wait, rdx was advanced by vec part.
    # rdx is now at end of vec part. Tail starts there.
    # But we need to reset rdx to tail start.
    # Tail start is X_row + vec_len * 8.
    # vec_len = r13 - rcx.
    # So rdx = X_row + (r13 - rcx) * 8.
    # We lost X_row.
    # Let's reload X_row again.
    mov     rsi, rsi  # No
    # Let's save X_row in r12? No.
    # Let's just calculate it.
    # X_row = E + i * nj * 8.
    mov     rax, rsi
    imul    rax, r13
    lea     r11, [rbp + rax*8]   # r11 = X_row. But r11 is A.
    # We can overwrite r11 temporarily.
    lea     rdx, [r11 + (r13 - rcx)*8]  # This is tail start
    lea     r14, [r14 + (r13 - rcx)*8]  # r14 is now at end of vec part of Z row.
                                        # Tail start of Z row is Z_row + vec_len * 8.
    .Lp1_ks:
    vmulsd  xmm2, ymm1, [r14]
    vaddsd  xmm2, xmm2, [rdx]
    vmovsd  [rdx], xmm2
    add     rdx, 8
    add     r14, 8
    dec     rax
    jnz     .Lp1_ks
    
    inc     r15
    jmp     .Lp1_k
.Lp1_k_end:
    inc     rsi
    jmp     .Lp1_i
.Lp1_end:

    # P2: F = C * D
    # X = F (r9), Y = C (rcx), Z = D (r8)
    # p = nj (r13), r = nm (rbx), q = nl (r15)
    
    xor     rsi, rsi
.Lp2_i:
    cmp     rsi, r13
    jge     .Lp2_end
    
    # X row: F + i * nl * 8
    mov     rax, rsi
    imul    rax, r15
    lea     r10, [r9 + rax*8]   # r10 = X row
    
    # Y row: C + i * nm * 8
    mov     rax, rsi
    imul    rax, rbx
    lea     r11, [rcx + rax*8]  # r11 = Y row
    
    # Zero X row
    mov     rcx, r15
    and     rcx, 3
    mov     rax, r15
    sub     rax, rcx
    shr     rax, 2
    
    vxorpd  ymm0, ymm0, ymm0
    lea     r14, [r10 + rax*32]
.Lp2_zv:
    vmovupd [r10], ymm0
    add     r10, 32
    cmp     r10, r14
    jl      .Lp2_zv
    mov     rax, rcx
    lea     r10, [r10]  # r10 is at end of vec. Tail starts here.
.Lp2_zs:
    movq    [r10], xmm0
    add     r10, 8
    dec     rax
    jnz     .Lp2_zs
    
    # k loop
    xor     r15, r15  # Reusing r15 for k? r15 is nl.
    # Let's use r14 for k.
.Lp2_k:
    cmp     r14, rbx
    jge     .Lp2_k_end
    
    vbroadcastsd ymm1, [r11 + r14*8]
    
    # Z row: D + k * nl * 8
    mov     rax, r14
    imul    rax, r15
    lea     r13, [r8 + rax*8]   # r13 = Z row. r13 was nj.
    
    # X row pointer
    mov     rax, rsi
    imul    rax, r15
    lea     r12, [r9 + rax*8]   # r12 = X row. r12 was ni.
    
    # Vector part
    mov     rcx, r15
    and     rcx, 3
    mov     rax, r15
    sub     rax, rcx
    shr     rax, 2
    lea     r10, [r12 + rax*32]
.Lp2_kv:
    vmulpd  ymm2, ymm1, [r13]
    vaddpd  [r12], [r12], ymm2
    add     r12, 32
    add     r13, 32
    dec     rax
    jnz     .Lp2_kv
    
    # Scalar tail
    mov     rax, rcx
    lea     r12, [r12]
    lea     r13, [r13]
.Lp2_ks:
    vmulsd  xmm2, ymm1, [r13]
    vaddsd  xmm2, xmm2, [r12]
    vmovsd  [r12], xmm2
    add     r12, 8
    add     r13, 8
    dec     rax
    jnz     .Lp2_ks
    
    inc     r14
    jmp     .Lp2_k
.Lp2_k_end:
    inc     rsi
    jmp     .Lp2_i
.Lp2_end:

    # P3: G = E * F
    # X = G (rdi), Y = E (rbp), Z = F (r9)
    # p = ni (r12), r = nj (r13), q = nl (r15)
    # Note: r12, r13, r15 might be clobbered. Let's reload.
    mov     r12, [rsp+48]  # ni
    mov     r13, [rsp+56]  # nj
    mov     r15, [rsp+72]  # nl
    
    xor     rsi, rsi
.Lp3_i:
    cmp     rsi, r12
    jge     .Lp3_end
    
    # X row: G + i * nl * 8
    mov     rax, rsi
    imul    rax, r15
    lea     r10, [rdi + rax*8]
    
    # Y row: E + i * nj * 8
    mov     rax, rsi
    imul    rax, r13
    lea     r11, [rbp + rax*8]
    
    # Zero X row
    mov     rcx, r15
    and     rcx, 3
    mov     rax, r15
    sub     rax, rcx
    shr     rax, 2
    
    vxorpd  ymm0, ymm0, ymm0
    lea     r14, [r10 + rax*32]
.Lp3_zv:
    vmovupd [r10], ymm0
    add     r10, 32
    cmp     r10, r14
    jl      .Lp3_zv
    mov     rax, rcx
    lea     r10, [r10]
.Lp3_zs:
    movq    [r10], xmm0
    add     r10, 8
    dec     rax
    jnz     .Lp3_zs
    
    # k loop
    xor     r14, r14
.Lp3_k:
    cmp     r14, r13
    jge     .Lp3_k_end
    
    vbroadcastsd ymm1, [r11 + r14*8]
    
    # Z row: F + k * nl * 8
    mov     rax, r14
    imul    rax, r15
    lea     r13, [r9 + rax*8]
    
    # X row pointer
    mov     rax, rsi
    imul    rax, r15
    lea     r12, [rdi + rax*8]
    
    # Vector part
    mov     rcx, r15
    and     rcx, 3
    mov     rax, r15
    sub     rax, rcx
    shr     rax, 2
    lea     r10, [r12 + rax*32]
.Lp3_kv:
    vmulpd  ymm2, ymm1, [r13]
    vaddpd  [r12], [r12], ymm2
    add     r12, 32
    add     r13, 32
    dec     rax
    jnz     .Lp3_kv
    
    # Scalar tail
    mov     rax, rcx
    lea     r12, [r12]
    lea     r13, [r13]
.Lp3_ks:
    vmulsd  xmm2, ymm1, [r13]
    vaddsd  xmm2, xmm2, [r12]
    vmovsd  [r12], xmm2
    add     r12, 8
    add     r13, 8
    dec     rax
    jnz     .Lp3_ks
    
    inc     r14
    jmp     .Lp3_k
.Lp3_k_end:
    inc     rsi
    jmp     .Lp3_i
.Lp3_end:

    vzeroupper
    pop     r9
    pop     r8
    pop     rcx
    pop     rdx
    pop     rsi
    pop     rdi
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret
