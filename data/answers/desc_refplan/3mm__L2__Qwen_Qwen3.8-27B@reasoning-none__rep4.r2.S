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

    mov     r14q, [rsp+8]    # ni
    mov     r15q, [rsp+16]   # nj
    mov     r13q, [rsp+24]   # nk
    mov     r12q, [rsp+32]   # nl
    mov     rbxq,  [rsp+40]  # nm
    mov     rbpq,  [rsp+48]  # E
    mov     rdiq, [rsp+56]   # A
    mov     rsiqu, [rsp+64]  # B
    mov     rdxq, [rsp+72]   # F
    mov     rcxq, [rsp+80]   # C
    mov     r8q,  [rsp+88]   # D
    mov     r9q,  [rsp+96]   # G

    # P1: E = A*B
    # A is ni x nk, B is nk x nj, E is ni x nj
    # p = ni, r = nk, q = nj
    mov     r10q, r15q
    and     r10q, -4

.Lp1_i:
    cmp     r11q, r14q
    jge     .Lp1_end
    # r11 = i
    # X row: E[i*ni + j] -> r12 = E + i*ni*8
    # But wait, E is ni x nj, so row i starts at i*nj*8
    # Y row: A[i*nk + k] -> r8 = A + i*nk*8
    # Z is B, r12 holds start of Z? No, r12 holds row of X.
    # Let's re-read plan:
    # rbx is row index i (but I used r11)
    # r13 points at row i of X
    # r14 at row i of Y
    # rbp is inner index k
    # r15 points at current row of Z
    # r12 holds start of Z
    # rax is col index j
    # r10 = q & -4

    # Let's stick to my register usage in previous code to be consistent, but fix syntax.
    # Previous code used:
    # r11 = i
    # r12 = row pointer of X
    # r8 = row pointer of Y
    # rsi = B (Z)
    # rax = j or k?
    # Let's re-verify the logic of P1 in previous code.
    # It zeroed X row.
    # Then looped k (rax) from 0 to nk.
    # Inside, broadcast A[i][k] (ymm1).
    # Then looped j in vector steps.
    # The vector part was broken/incomplete in previous code.

    # Let's rewrite P1 cleanly.
    # p = ni (r14), q = nj (r15), r = nk (r13)
    # X = E (rbp), Y = A (rdi), Z = B (rsi)
    
.Lp1_i_loop:
    cmp     r11q, r14q
    jge     .Lp1_done
    # i = r11
    # Compute X row start: r12 = rbp + r11 * r15 * 8
    mov     raxq, r11q
    imul    raxq, r15q
    lea     r12q, [rbpq + raxq*8]
    
    # Compute Y row start: r8 = rdi + r11 * r13 * 8
    mov     raxq, r11q
    imul    raxq, r13q
    lea     r8q, [rdiq + raxq*8]
    
    # Zero out X row (q elements)
    vxorpd  ymm0, ymm0, ymm0
    mov     raxq, r10q
    shr     raxq, 4      # number of 256-bit vectors
    lea     rcxq, [r12q + raxq*32 - 32]
.Lp1_zv:
    vmovupd [rcxq], ymm0
    sub     rcxq, 32
    dec     raxq
    jnz     .Lp1_zv
    
    # Zero scalar tail
    mov     raxq, r15q
    sub     raxq, r10q
    lea     rcxq, [r12q + r10q*8]
.Lp1_zs:
    movq    [rcxq], xmm0
    add     rcxq, 8
    dec     raxq
    jnz     .Lp1_zs
    
    # k loop
    xor     raxq, raxq   # k = 0
.Lp1_k:
    cmp     raxq, r13q
    jge     .Lp1_k_end
    
    # Broadcast Y[i][k]
    # Y row is at r8, element k is at r8 + k*8
    vbroadcastsd ymm1, [r8q + raxq*8]
    
    # Z row k is at rsi + k * q * 8
    mov     rcxq, raxq
    imul    rcxq, r15q
    lea     rcxq, [rsiq + rcxq*8]
    
    # Vector part: j from 0 to r10 step 4
    mov     r10q_temp, r10q
    shr     r10q_temp, 4
    lea     r13q, [r12q]          # X row pointer
    lea     r14q, [rcxq]          # Z row pointer
.Lp1_kv:
    # X[j..j+3] += Yval * Z[j..j+3]
    vmulpd  ymm2, ymm1, [r14q]
    vaddpd  [r13q], [r13q], ymm2
    add     r13q, 32
    add     r14q, 32
    dec     r10q_temp
    jnz     .Lp1_kv
    
    # Scalar tail: j from r10 to q
    mov     raxq_temp, r15q
    sub     raxq_temp, r10q
    lea     r13q, [r12q + r10q*8]   # X tail start
    lea     r14q, [rcxq + r10q*8]   # Z tail start
.Lp1_ks:
    vmulsd  xmm1, [r14q]   # Wait, ymm1 holds the broadcast. Need to use scalar part of ymm1? 
                           # vbroadcastsd puts value in all 4. So [r14q] is scalar multiply?
                           # vmulsd xmm1, ymm1, [r14q] is not valid syntax? 
                           # Actually, vmulsd dst, src1, src2. src1 can be ymm.
                           # But we need to add to memory.
                           # vaddsd [mem], [mem], xmm? No, AVX doesn't have memory destination for vaddsd with two memory operands?
                           # vaddsd xmm1, [r14q], [r13q]? No, result must be xmm.
                           # So: vmovsd xmm2, [r13q]; vmulsd xmm2, ymm1, [r14q]; vaddsd xmm2, xmm2, [r13q]; vmovsd [r13q], xmm2
                           # Or: vaddsd xmm1, [r13q], ymm1 ? No, operand order is dst, src1, src2.
                           # Let's use:
                           # vmovsd xmm2, [r13q]
                           # vmulsd xmm2, xmm2, ymm1  # xmm2 = X[j] * Y[i][k]
                           # vaddsd xmm2, xmm2, [r14q] # xmm2 = X[j]*Y + Z[j] ?? No, we want X[j] + Y*Z[j]
                           # So: vmulsd xmm2, ymm1, [r14q] # xmm2 = Y * Z[j]
                           # vaddsd [r13q], [r13q], xmm2? No.
                           # vaddsd xmm1, [r13q], xmm2? 
                           # Let's do:
                           # vmulsd xmm2, ymm1, [r14q]
                           # vaddsd xmm2, xmm2, [r13q]
                           # vmovsd [r13q], xmm2
    vmulsd  xmm2, ymm1, [r14q]
    vaddsd  xmm2, xmm2, [r13q]
    vmovsd  [r13q], xmm2
    add     r13q, 8
    add     r14q, 8
    dec     raxq_temp
    jnz     .Lp1_ks
    
.Lp1_k_end:
    inc     r11q
    cmp     r11q, r14q
    jl      .Lp1_i_loop
.Lp1_done:

    # P2: F = C*D
    # C is nj x nm, D is nm x nl, F is nj x nl
    # p = nj (r15), r = nm (rbx), q = nl (r12)
    # X = F (rdx), Y = C (rcx), Z = D (r8)
    mov     r10q, r12q
    and     r10q, -4
    xor     r11q, r11q
.Lp2_i_loop:
    cmp     r11q, r15q
    jge     .Lp2_done
    # i = r11
    # X row: F + i*nl*8
    mov     raxq, r11q
    imul    raxq, r12q
    lea     r12q, [rdxq + raxq*8]
    
    # Y row: C + i*nm*8
    mov     raxq, r11q
    imul    raxq, rbxq
    lea     r8q, [rcxq + raxq*8]
    
    # Zero X row
    vxorpd  ymm0, ymm0, ymm0
    mov     raxq, r10q
    shr     raxq, 4
    lea     rcxq, [r12q + raxq*32 - 32]
.Lp2_zv:
    vmovupd [rcxq], ymm0
    sub     rcxq, 32
    dec     raxq
    jnz     .Lp2_zv
    mov     raxq, r12q
    sub     raxq, r10q
    lea     rcxq, [r12q + r10q*8]
.Lp2_zs:
    movq    [rcxq], xmm0
    add     rcxq, 8
    dec     raxq
    jnz     .Lp2_zs
    
    # k loop
    xor     raxq, raxq
.Lp2_k:
    cmp     raxq, rbxq
    jge     .Lp2_k_end
    
    vbroadcastsd ymm1, [r8q + raxq*8]
    
    # Z row: D + k*nl*8
    mov     rcxq, raxq
    imul    rcxq, r12q
    lea     rcxq, [r8q + rcxq*8]  # Wait, r8 was C row. D is in r8? No, D is in r8q from setup?
    # Setup: r8 = D? No.
    # Initial: r8 = D. But I overwrote r8 with C row.
    # D is at r8q? Let's check initial setup.
    # r8 = [rsp+88] which is D. Yes.
    # But I used r8 as C row pointer in P2. I need a different register for D.
    # D pointer is r8. C pointer is rcx.
    # I overwrote r8. I need to preserve D pointer.
    # Let's use r9 for D? No, r9 is G.
    # Let's use r14 for Z base? r14 was used for ni? No, r14 is ni.
    # Let's use r10 for D? No, r10 is q&-4.
    # Let's use r13? r13 is nk.
    # Let's re-plan registers for P2.
    # ni=r14, nj=r15, nk=r13, nl=r12, nm=rbx
    # E=rbp, A=rdi, B=rsi, F=rdx, C=rcx, D=r8, G=r9
    # I can use r11 for i, rax for k.
    # I need pointers for X row, Y row, Z row.
    # r12 = X row.
    # r8 = Y row (overwrites D base, but I can reload D base from r8? No, r8 is overwritten).
    # I must not overwrite D base.
    # Let's use r14 for D base? No, r14 is ni.
    # I can save D base to r15? No, r15 is nj.
    # I can use r13? No, r13 is nk.
    # I can use rbx? No, rbx is nm.
    # I can use rsi? No, rsi is B.
    # I can use rdi? No, rdi is A.
    # I can use rdx? No, rdx is F.
    # I can use rcx? No, rcx is C.
    # I can use r9? No, r9 is G.
    # I can use r10? r10 is q&-4.
    # I can use r11? r11 is i.
    # I can use r12? r12 is X row.
    # I can use r13? r13 is nk.
    # I can use r14? r14 is ni.
    # I can use r15? r15 is nj.
    # I can use rbp? No, rbp is E.
    # I can use rbx? No, rbx is nm.
    # I can use rax? rax is k.
    # I can use rcx? No, rcx is C.
    # I can use r8? r8 is D.
    # So I have no free general purpose register.
    # I must use one of the ones holding sizes/pointers and restore it.
    # Let's save D base to r10? No, r10 is used for q&-4.
    # Let's compute D base each time? D + k*nl*8.
    # D is in r8. If I overwrite r8, I lose D.
    # So I must not overwrite r8.
    # I will use r13 for Y row? No, r13 is nk.
    # I will use r14 for Y row? No, r14 is ni.
    # I will use r15 for Y row? No, r15 is nj.
    # I will use r12 for X row, r13 for Y row? But r13 is nk.
    # I can save nk to r14? No, r14 is ni.
    # I can save ni to r15? No, r15 is nj.
    # I can save nj to r13? No, r13 is nk.
    # I can save nk to r12? No, r12 is nl.
    # I can save nl to r11? No, r11 is i.
    # I can save nm to r10? No, r10 is q&-4.
    # I can save q&-4 to memory?
    # Or I can recompute q&-4.
    # Let's recompute q&-4 for each i. It's cheap.
    # So I can use r10 for Z row pointer?
    # Let's use:
    # r12 = X row
    # r13 = Y row (save nk to r14? No, r14 is ni)
    # Let's save sizes to stack if needed?
    # Or just use r13 for Y row and save nk elsewhere.
    # Let's save nk to r15? No, r15 is nj.
    # Let's save nj to r14? No, r14 is ni.
    # Let's save ni to r13? No, r13 is nk.
    # Let's save nk to r12? No, r12 is nl.
    # Let's save nl to r11? No, r11 is i.
    # Let's save nm to r10? No, r10 is q&-4.
    # I think the cleanest is to use memory for one of the pointers.
    # Or use r10 for Z row, and recompute q&-4.
    # Let's do that.
    
    # Redo P2 with this strategy:
    # r11 = i
    # r12 = X row (F)
    # r13 = Y row (C) -- overwrites nk, but we can reload nk from where?
    # We need nk? No, we need nm for k loop limit.
    # k loop limit is nm (rbx).
    # So we don't need nk in P2.
    # So we can use r13 for Y row.
    # Z row (D) is in r8. We need D base.
    # We can use r10 for Z row pointer.
    # q&-4 is r12&-4? No, q is nl (r12).
    # Let's use r14 for q&-4? No, r14 is ni.
    # Let's just compute r10 = r12 & -4 each time.
    
    # OK, P2:
    mov     r10q, r12q
    and     r10q, -4
    xor     r11q, r11q
.Lp2_i_loop:
    cmp     r11q, r15q
    jge     .Lp2_done
    # i = r11
    # X row: F + i*nl*8
    mov     raxq, r11q
    imul    raxq, r12q
    lea     r12q, [rdxq + raxq*8]
    
    # Y row: C + i*nm*8
    mov     raxq, r11q
    imul    raxq, rbxq
    lea     r13q, [rcxq + raxq*8]
    
    # Zero X row
    vxorpd  ymm0, ymm0, ymm0
    mov     raxq, r10q
    shr     raxq, 4
    lea     rcxq, [r12q + raxq*32 - 32]
.Lp2_zv:
    vmovupd [rcxq], ymm0
    sub     rcxq, 32
    dec     raxq
    jnz     .Lp2_zv
    mov     raxq, r12q
    sub     raxq, r10q
    lea     rcxq, [r12q + r10q*8]
.Lp2_zs:
    movq    [rcxq], xmm0
    add     rcxq, 8
    dec     raxq
    jnz     .Lp2_zs
    
    # k loop
    xor     raxq, raxq
.Lp2_k:
    cmp     raxq, rbxq
    jge     .Lp2_k_end
    
    vbroadcastsd ymm1, [r13q + raxq*8]
    
    # Z row: D + k*nl*8
    mov     rcxq, raxq
    imul    rcxq, r12q
    lea     r10q, [r8q + rcxq*8]  # r8 is D
    
    # Vector part
    mov     r14q, r10q
    shr     r14q, 4
    lea     r15q, [r12q]          # X row pointer
    lea     rcxq, [r10q]          # Z row pointer
.Lp2_kv:
    vmulpd  ymm2, ymm1, [rcxq]
    vaddpd  [r15q], [r15q], ymm2
    add     r15q, 32
    add     rcxq, 32
    dec     r14q
    jnz     .Lp2_kv
    
    # Scalar tail
    mov     r14q, r12q
    sub     r14q, r10q
    lea     r15q, [r12q + r10q*8]
    lea     rcxq, [r10q + r10q*8]
.Lp2_ks:
    vmulsd  xmm2, ymm1, [rcxq]
    vaddsd  xmm2, xmm2, [r15q]
    vmovsd  [r15q], xmm2
    add     r15q, 8
    add     rcxq, 8
    dec     r14q
    jnz     .Lp2_ks
    
.Lp2_k_end:
    inc     r11q
    cmp     r11q, r15q
    jl      .Lp2_i_loop
.Lp2_done:

    # P3: G = E*F
    # E is ni x nj, F is nj x nl, G is ni x nl
    # p = ni (r14), r = nj (r15), q = nl (r12)
    # X = G (r9), Y = E (rbp), Z = F (rdx)
    mov     r10q, r12q
    and     r10q, -4
    xor     r11q, r11q
.Lp3_i_loop:
    cmp     r11q, r14q
    jge     .Lp3_done
    # i = r11
    # X row: G + i*nl*8
    mov     raxq, r11q
    imul    raxq, r12q
    lea     r12q, [r9q + raxq*8]
    
    # Y row: E + i*nj*8
    mov     raxq, r11q
    imul    raxq, r15q
    lea     r13q, [rbpq + raxq*8]
    
    # Zero X row
    vxorpd  ymm0, ymm0, ymm0
    mov     raxq, r10q
    shr     raxq, 4
    lea     rcxq, [r12q + raxq*32 - 32]
.Lp3_zv:
    vmovupd [rcxq], ymm0
    sub     rcxq, 32
    dec     raxq
    jnz     .Lp3_zv
    mov     raxq, r12q
    sub     raxq, r10q
    lea     rcxq, [r12q + r10q*8]
.Lp3_zs:
    movq    [rcxq], xmm0
    add     rcxq, 8
    dec     raxq
    jnz     .Lp3_zs
    
    # k loop
    xor     raxq, raxq
.Lp3_k:
    cmp     raxq, r15q
    jge     .Lp3_k_end
    
    vbroadcastsd ymm1, [r13q + raxq*8]
    
    # Z row: F + k*nl*8
    mov     rcxq, raxq
    imul    rcxq, r12q
    lea     r10q, [rdxq + rcxq*8]  # rdx is F
    
    # Vector part
    mov     r14q, r10q
    shr     r14q, 4
    lea     r15q, [r12q]          # X row pointer
    lea     rcxq, [r10q]          # Z row pointer
.Lp3_kv:
    vmulpd  ymm2, ymm1, [rcxq]
    vaddpd  [r15q], [r15q], ymm2
    add     r15q, 32
    add     rcxq, 32
    dec     r14q
    jnz     .Lp3_kv
    
    # Scalar tail
    mov     r14q, r12q
    sub     r14q, r10q
    lea     r15q, [r12q + r10q*8]
    lea     rcxq, [r10q + r10q*8]
.Lp3_ks:
    vmulsd  xmm2, ymm1, [rcxq]
    vaddsd  xmm2, xmm2, [r15q]
    vmovsd  [r15q], xmm2
    add     r15q, 8
    add     rcxq, 8
    dec     r14q
    jnz     .Lp3_ks
    
.Lp3_k_end:
    inc     r11q
    cmp     r11q, r14q
    jl      .Lp3_i_loop
.Lp3_done:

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
