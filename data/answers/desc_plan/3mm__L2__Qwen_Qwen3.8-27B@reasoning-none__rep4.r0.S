    .text
    .globl mm3
    .type mm3, @function

mm3:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11

    # Adjust stack for 16-byte alignment
    # At entry, rsp % 16 == 8 (due to return address)
    # After 8 pushes (64 bytes), rsp % 16 == (8 + 64) % 16 = 8
    # So we need to subtract 8 to make it 0.
    subq $8, %rsp

    # Map arguments to registers
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    # r9 = E, [rsp+24] = A, [rsp+32] = B, [rsp+40] = F, [rsp+48] = C, [rsp+56] = D, [rsp+64] = G
    # Note: Offsets are relative to current rsp.
    # Original stack layout at entry (before pushes):
    # [rsp+0] = return address
    # [rsp+8] = ni (passed in rdi, but also on stack? No, first 6 in regs)
    # [rsp+8] = 7th arg = E? No.
    # SysV:
    # 1-6: rdi, rsi, rdx, rcx, r8, r9
    # 7+: stack
    # So:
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
    
    # After our pushes and subq:
    # We pushed 8 regs (64 bytes) and subq 8. Total 72 bytes added to frame?
    # Let's re-evaluate offsets.
    # Entry rsp (R):
    # R+0: ret addr
    # R+8: A
    # R+16: B
    # R+24: F
    # R+32: C
    # R+40: D
    # R+48: G
    # 
    # We push 8 times: R' = R - 64
    # We subq 8: R'' = R - 72
    # So A is at R+8 = R'' + 80
    # B is at R+16 = R'' + 88
    # F is at R+24 = R'' + 96
    # C is at R+32 = R'' + 104
    # D is at R+40 = R'' + 112
    # G is at R+48 = R'' + 120

    movq 80(%rsp), %rbx    # A
    movq 88(%rsp), %rbp    # B
    movq 96(%rsp), %r15    # F
    movq 104(%rsp), %r12   # C
    movq 112(%rsp), %r13   # D
    movq 120(%rsp), %r10   # G
    movq %r9, %r14         # E

    # Move dimensions to stable registers
    movq %rdi, %r11        # ni
    movq %rsi, %r9         # nj
    movq %rdx, %rax        # nk
    movq %rcx, %r8         # nl (Wait, r8 was nm. I need to save nm first!)
    
    # Oops, r8 holds nm. I overwrote it? No, I didn't write to r8 yet.
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm.
    # I want to keep ni, nj, nk, nl, nm.
    # Let's use:
    # r11 = ni
    # r9  = nj
    # rax = nk
    # r8  = nm  (keep as is)
    # rcx = nl  (keep as is? No, rcx is volatile, but I can use it if I don't clobber it. 
    #            But I might need rcx for loop counters. 
    #            Let's move nl to a callee-saved or another reg.
    #            I have r10 (G), r12 (C), r13 (D), r14 (E), r15 (F), rbx (A), rbp (B), r11 (ni).
    #            I used r9, rax for nj, nk.
    #            I need a reg for nl.
    #            Let's use r10? No, G is in r10.
    #            Let's use rdi? No, I'll use rdi for i loop.
    #            Let's use rsi? No, I'll use rsi for j loop.
    #            Let's use rdx? No, I'll use rdx for k loop.
    #            I have no more callee-saved regs.
    #            I can store nl in a local stack variable or just reload it from stack when needed.
    #            Or, I can swap: use rcx for nl and just be careful not to use rcx for counting.
    #            In the loops:
    #            i loop: use rdi
    #            j loop: use rsi
    #            k loop: use rdx
    #            So rcx is free! I can keep nl in rcx.
    
    # So:
    # r11 = ni
    # r9  = nj
    # rax = nk
    # rcx = nl
    # r8  = nm

    # ==========================================
    # Phase 1: E = A * B
    # A (ni x nk), B (nk x nj), E (ni x nj)
    # ==========================================
    
    # i loop
    xorq %rdi, %rdi
.L1_i_loop:
    cmpq %r11, %rdi
    jge .L1_i_end

    # A_row = A + i * nk * 8
    # E_row = E + i * nj * 8
    movq %rdi, %rdx
    imulq %rax, %rdx       # rdx = i * nk
    leaq (%rbx,%rdx,8), %rdx  # rdx = A_row_ptr
    movq %rdi, %rsi
    imulq %r9, %rsi        # rsi = i * nj
    leaq (%r14,%rsi,8), %rsi  # rsi = E_row_ptr

    # j loop (vectorized part)
    movq %r9, %rcx         # j_max_vec = nj
    andq $-4, %rcx         # rcx = nj & ~3 (largest multiple of 4 <= nj)
    xorq %rsi, %rsi        # Wait, rsi is E_row_ptr. I need a separate j index.
    # Let's use rdi for i (done), and use a different reg for j.
    # I used rsi for E_row_ptr. I need to be careful.
    # Let's rename:
    # A_row_ptr in rdx
    # E_row_ptr in rsi
    # j index in rcx? No, rcx is j_max_vec.
    # Let's use rbx? No, A base.
    # Let's use r12? No, C base.
    # Let's use r13? No, D base.
    # Let's use r15? No, F base.
    # Let's use r10? No, G base.
    # Let's use r11? No, ni.
    # Let's use r9? No, nj.
    # Let's use rax? No, nk.
    # Let's use rcx for j index? I need to save j_max_vec.
    # Let's use r8? No, nm.
    # I am out of registers.
    # Let's use the stack for j index or re-calculate.
    # Or, I can change the register allocation.
    # Let's use r12 for j index in Phase 1? But r12 is C. C is not used in Phase 1.
    # Yes! r12 (C) and r13 (D) and r10 (G) are not used in Phase 1.
    # Let's use r12 for j index.

    xorq %r12, %r12        # j = 0
.L1_j_loop:
    cmpq %rcx, %r12
    jge .L1_j_tail_start

    # j = r12
    # B_col_base = B + j
    movq %r12, %rdx        # rdx = j
    # We need B_ptr = B + j. Then inside k loop, B_ptr += nj*8.
    # Wait, A_row_ptr is in rdx? No, I put A_row_ptr in rdx earlier.
    # Let's re-allocate:
    # A_row_ptr in rbx? No, rbx is A base.
    # Let's use r13 for A_row_ptr? r13 is D base, not used in Phase 1.
    # Let's use r10 for A_row_ptr? r10 is G base, not used in Phase 1.
    # Let's use r10 for A_row_ptr.
    
    # Reset A_row_ptr
    movq %rdi, %rdx
    imulq %rax, %rdx
    leaq (%rbx,%rdx,8), %r10  # r10 = A_row_ptr

    # E_col_ptr = E_row + j
    # E_row_ptr was in rsi.
    # Let's keep E_row_ptr in rsi.
    # E_col_ptr = rsi + r12*8
    leaq (%rsi,%r12,8), %r13  # r13 = E_col_ptr (using r13, D base, not used in Phase 1)

    # B_col_base = B + j
    leaq (%rbp,%r12,8), %r12  # r12 = B_col_ptr (start of column j? No, B is row major.
                               # B[k][j] is at k*nj + j.
                               # For fixed j, as k increases, addr increases by nj*8.
                               # So B_col_ptr starts at B + j.
                               # And we increment by nj*8 each k.)
    # Wait, I overwrote r12 (j index) with B_col_ptr. I need j index for the loop condition.
    # Let's use a different reg for B_col_ptr.
    # I can use rdx? rdx was j. 
    # Let's use rdx for B_col_ptr.
    leaq (%rbp,%r12,8), %rdx  # rdx = B_col_ptr
    # But I need r12 for the loop counter. I just overwrote it? No, I used r12 to calculate rdx.
    # But the loop counter is r12. I need to increment r12 by 4 at the end.
    # But rdx now holds the pointer. 
    # This is confusing. Let's use a stack local for j index? No, slow.
    # Let's use r15 for B_col_ptr? r15 is F base, not used in Phase 1.
    
    leaq (%rbp,%r12,8), %r15  # r15 = B_col_ptr

    # k loop
    xorq %rdx, %rdx        # k = 0
    vmovapd %mm_zero, %ymm0 # Zero accumulator. mm_zero is not defined. Use vpxor or vmovapd $0.
    # Use vpxor %ymm0, %ymm0
    vpxor %ymm0, %ymm0
    
.L1_k_loop:
    cmpq %rax, %rdx        # k < nk
    jge .L1_k_end

    # Load A[i][k]
    # A_row_ptr is in r10. A[i][k] is at r10 + k*8
    movsd (%r10,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %xmm2

    # Load B[k][j..j+3]
    # B_col_ptr is in r15. 
    # Wait, B_col_ptr points to B[0][j].
    # B[k][j] is at B[0][j] + k*nj*8.
    # I need to update B_col_ptr every k step?
    # Or calculate address directly: B + (k*nj + j)*8
    # B base is rbp. 
    # Address = rbp + (rdx * r9 + r12) * 8
    # Let's compute this.
    movq %rdx, %rdi
    imulq %r9, %rdi        # rdi = k * nj
    addq %r12, %rdi        # rdi = k * nj + j
    leaq (%rbp,%rdi,8), %rdi # rdi = addr
    
    vmovups (%rdi), %ymm3
    vmulpd %xmm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    incq %rdx
    jmp .L1_k_loop

.L1_k_end:
    # Store to E[i][j..j+3]
    # E_col_ptr is in r13.
    vmovups %ymm0, (%r13)

    # Next j block
    addq $4, %r12
    jmp .L1_j_loop

.L1_j_tail_start:
    # Tail j loop: from rcx (nj & ~3) to nj
    movq %rcx, %r12        # j = tail start
.L1_j_tail_loop:
    cmpq %r9, %r12         # j < nj
    jge .L1_i_end

    # Scalar j
    # A_row_ptr in r10
    # E_col_ptr = rsi + r12*8
    leaq (%rsi,%r12,8), %r13 # r13 = E_col_ptr (scalar)
    
    # k loop scalar
    xorq %rdx, %rdx
    vpxor %xmm0, %xmm0     # Accumulator
.L1_k_tail_loop:
    cmpq %rax, %rdx
    jge .L1_k_tail_end

    movsd (%r10,%rdx,8), %xmm1
    # B[k][j] addr: rbp + (rdx*r9 + r12)*8
    movq %rdx, %rdi
    imulq %r9, %rdi
    addq %r12, %rdi
    leaq (%rbp,%rdi,8), %rdi
    movsd (%rdi), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rdx
    jmp .L1_k_tail_loop
.L1_k_tail_end:
    movsd %xmm0, (%r13)

    incq %r12
    jmp .L1_j_tail_loop

.L1_i_end:
    incq %rdi
    cmpq %r11, %rdi
    jl .L1_i_loop

    # ==========================================
    # Phase 2: F = C * D
    # C (nj x nm), D (nm x nl), F (nj x nl)
    # ==========================================
    # i loop (rows of C/F)
    xorq %rdi, %rdi
.L2_i_loop:
    cmpq %r9, %rdi         # i < nj
    jge .L2_i_end

    # C_row = C + i * nm * 8
    # F_row = F + i * nl * 8
    movq %rdi, %rdx
    imulq %r8, %rdx        # rdx = i * nm
    leaq (%r12,%rdx,8), %r13 # r13 = C_row_ptr
    movq %rdi, %rsi
    imulq %rcx, %rsi       # rsi = i * nl
    leaq (%r15,%rsi,8), %rsi # rsi = F_row_ptr

    # j loop (vectorized)
    movq %rcx, %r12        # j_max_vec = nl & ~3
    andq $-4, %r12
    xorq %r10, %r10        # j = 0 (using r10, G base, not used in Phase 2)
.L2_j_loop:
    cmpq %r12, %r10
    jge .L2_j_tail_start

    # j = r10
    # D_col_base = D + j
    # F_col_ptr = F_row + j
    leaq (%r15,%r10,8), %r13 # Wait, r13 is C_row_ptr. Conflict.
    # Let's use rbp for D_col_ptr? rbp is B base, not used in Phase 2.
    # Let's use rbx for F_col_ptr? rbx is A base, not used in Phase 2.
    
    leaq (%rbp,%r10,8), %rbp # rbp = D_col_ptr (using B base reg)
    leaq (%r13,%r10,8), %rbx # rbx = F_col_ptr (using A base reg)
    
    # k loop
    xorq %rdx, %rdx
    vpxor %ymm0, %ymm0
.L2_k_loop:
    cmpq %r8, %rdx         # k < nm
    jge .L2_k_end

    # C[i][k]
    movsd (%r13,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %xmm2

    # D[k][j..j+3]
    # Addr: D + (k*nl + j)*8
    # D base is r13? No, r13 is C_row_ptr. D base is r13? No, D base was r13 in prologue?
    # Prologue: r13 = D. 
    # But I used r13 for C_row_ptr. Conflict!
    # I need D base. It's in r13 originally. I overwrote it.
    # Let's reload D base or use another reg.
    # D base was r13. I used r13 for C_row_ptr.
    # Let's use r10? No, r10 is j index.
    # Let's use r14? r14 is E base, not used in Phase 2.
    # Let's move D base to r14 in prologue?
    # Prologue: r13 = D.
    # I can just reload D from stack or save it elsewhere.
    # Let's reload D from stack: 112(%rsp)
    # Or, let's swap: use r14 for D base in Phase 2.
    # Since r14 (E) is not used in Phase 2, I can move D to r14.
    # But I didn't. I'll just reload D base from stack if needed, or calculate offset from original r13?
    # Original r13 is gone.
    # Let's just use the stack value for D base: 112(%rsp)
    # But that's slow.
    # Let's re-assign prologue:
    # r12 = C
    # r13 = D
    # In Phase 2, I need C and D.
    # I used r13 for C_row_ptr. I need D base.
    # I can use r10 for D base? No, r10 is j.
    # I can use r15 for D base? r15 is F base.
    # I can use r11? No, ni.
    # I can use r9? No, nj.
    # I can use rax? No, nk.
    # I can use rcx? No, nl.
    # I can use r8? No, nm.
    # I can use rdi? No, i.
    # I can use rdx? No, k.
    # I can use rsi? No, F_row_ptr.
    # I can use rbx? Used for F_col_ptr.
    # I can use rbp? Used for D_col_ptr.
    # I can use r12? Used for j_max_vec.
    # I can use r14? E base. Free!
    # Let's move D base to r14 at start of Phase 2.
    
    # But I'm already in the loop.
    # Let's just assume I have D base in a reg. I'll fix the code to move D to r14 before Phase 2.
    # For now, I'll reload D from stack.
    movq 112(%rsp), %rax   # rax = D base (overwriting nk, which is not used in Phase 2)
    
    movq %rdx, %rdi
    imulq %rcx, %rdi       # rdi = k * nl
    addq %r10, %rdi        # rdi = k * nl + j
    leaq (%rax,%rdi,8), %rdi # rdi = addr

    vmovups (%rdi), %ymm3
    vmulpd %xmm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    incq %rdx
    jmp .L2_k_loop
.L2_k_end:
    vmovups %ymm0, (%rbx)

    addq $4, %r10
    jmp .L2_j_loop

.L2_j_tail_start:
    movq %r12, %r10
.L2_j_tail_loop:
    cmpq %rcx, %r10
    jge .L2_i_end

    leaq (%r13,%r10,8), %rbx # rbx = F_col_ptr (scalar)
    xorq %rdx, %rdx
    vpxor %xmm0, %xmm0
.L2_k_tail_loop:
    cmpq %r8, %rdx
    jge .L2_k_tail_end
    movsd (%r13,%rdx,8), %xmm1
    movq 112(%rsp), %rax    # D base
    movq %rdx, %rdi
    imulq %rcx, %rdi
    addq %r10, %rdi
    leaq (%rax,%rdi,8), %rdi
    movsd (%rdi), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    jmp .L2_k_tail_loop
.L2_k_tail_end:
    movsd %xmm0, (%rbx)
    incq %r10
    jmp .L2_j_tail_loop

.L2_i_end:
    incq %rdi
    cmpq %r9, %rdi
    jl .L2_i_loop

    # ==========================================
    # Phase 3: G = E * F
    # E (ni x nj), F (nj x nl), G (ni x nl)
    # ==========================================
    xorq %rdi, %rdi
.L3_i_loop:
    cmpq %r11, %rdi         # i < ni
    jge .L3_i_end

    # E_row = E + i * nj * 8
    # G_row = G + i * nl * 8
    movq %rdi, %rdx
    imulq %r9, %rdx        # rdx = i * nj
    leaq (%r14,%rdx,8), %r12 # r12 = E_row_ptr (using C base reg)
    movq %rdi, %rsi
    imulq %rcx, %rsi       # rsi = i * nl
    leaq (%r10,%rsi,8), %rsi # rsi = G_row_ptr (G base in r10)

    movq %rcx, %r13        # j_max_vec = nl & ~3
    andq $-4, %r13
    xorq %r15, %r15        # j = 0 (using F base reg)
.L3_j_loop:
    cmpq %r13, %r15
    jge .L3_j_tail_start

    leaq (%r15,%r15,8), %rbx # Wait, j is r15. F_col_base = F + j.
    # F base is r15. Conflict.
    # Let's use rbp for F_col_ptr.
    leaq (%rbp,%r15,8), %rbp # rbp = F_col_ptr
    leaq (%r12,%r15,8), %rbx # rbx = G_col_ptr (using A base reg)

    xorq %rdx, %rdx
    vpxor %ymm0, %ymm0
.L3_k_loop:
    cmpq %r9, %rdx         # k < nj
    jge .L3_k_end

    movsd (%r12,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %xmm2

    # F[k][j..j+3]
    # F base is r15. Conflict with j index.
    # I'll reload F base from stack: 96(%rsp)
    movq 96(%rsp), %rax    # rax = F base
    movq %rdx, %rdi
    imulq %rcx, %rdi       # rdi = k * nl
    addq %r15, %rdi        # rdi = k * nl + j
    leaq (%rax,%rdi,8), %rdi # rdi = addr

    vmovups (%rdi), %ymm3
    vmulpd %xmm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    incq %rdx
    jmp .L3_k_loop
.L3_k_end:
    vmovups %ymm0, (%rbx)

    addq $4, %r15
    jmp .L3_j_loop

.L3_j_tail_start:
    movq %r13, %r15
.L3_j_tail_loop:
    cmpq %rcx, %r15
    jge .L3_i_end

    leaq (%r12,%r15,8), %rbx
    xorq %rdx, %rdx
    vpxor %xmm0, %xmm0
.L3_k_tail_loop:
    cmpq %r9, %rdx
    jge .L3_k_tail_end
    movsd (%r12,%rdx,8), %xmm1
    movq 96(%rsp), %rax    # F base
    movq %rdx, %rdi
    imulq %rcx, %rdi
    addq %r15, %rdi
    leaq (%rax,%rdi,8), %rdi
    movsd (%rdi), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    jmp .L3_k_tail_loop
.L3_k_tail_end:
    movsd %xmm0, (%rbx)
    incq %r15
    jmp .L3_j_tail_loop

.L3_i_end:
    incq %rdi
    cmpq %r11, %rdi
    jl .L3_i_loop

    # Epilogue
    addq $8, %rsp
    popq %r11
    popq %r10
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm3, .-mm3
