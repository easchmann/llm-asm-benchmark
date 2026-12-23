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
    # At entry, rsp % 16 == 8 (due to return address on stack)
    # After 8 pushes (64 bytes), rsp % 16 == (8 + 64) % 16 = 8
    # So we need to subtract 8 to make it 16-byte aligned (rsp % 16 == 0)
    subq $8, %rsp

    # Map arguments to registers
    # SysV:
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
    #
    # After 8 pushes (64 bytes) and subq 8 (total 72 bytes from entry):
    # A is at [rsp + 72 - 8] = [rsp + 64]? No.
    # Let's trace carefully:
    # Entry RSP: R
    # Push rbx: R-8
    # Push rbp: R-16
    # Push r12: R-24
    # Push r13: R-32
    # Push r14: R-40
    # Push r15: R-48
    # Push r10: R-56
    # Push r11: R-64
    # Sub 8: R-72
    #
    # The stack arguments were at:
    # R+8: A
    # R+16: B
    # R+24: F
    # R+32: C
    # R+40: D
    # R+48: G
    #
    # Relative to new RSP (R-72):
    # A is at (R-72) + 80 = rsp + 80
    # B is at (R-72) + 88 = rsp + 88
    # F is at (R-72) + 96 = rsp + 96
    # C is at (R-72) + 104 = rsp + 104
    # D is at (R-72) + 112 = rsp + 112
    # G is at (R-72) + 120 = rsp + 120

    movq 80(%rsp), %rbx    # A
    movq 88(%rsp), %rbp    # B
    movq 96(%rsp), %r15    # F
    movq 104(%rsp), %r12   # C
    movq 112(%rsp), %r13   # D
    movq 120(%rsp), %r10   # G
    movq %r9, %r14         # E

    # Move dimensions to stable registers
    # We need to be careful not to clobber r8 (nm) before saving it.
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    movq %rdi, %r11        # ni
    movq %rsi, %r9         # nj
    movq %rdx, %rax        # nk
    # rcx = nl (keep in rcx, be careful)
    # r8 = nm (keep in r8, be careful)

    # ==========================================
    # Phase 1: E = A * B
    # A (ni x nk), B (nk x nj), E (ni x nj)
    # ==========================================
    # r11 = ni
    # r9 = nj
    # rax = nk
    # rbx = A
    # rbp = B
    # r14 = E
    # Available for temp: rdi, rsi, rdx, rcx, r8, r10, r12, r13, r15
    
    xorq %rdi, %rdi        # i = 0
.L1_i_loop:
    cmpq %r11, %rdi
    jge .L1_i_end

    # Compute A_row_ptr and E_row_ptr
    # A_row = A + i * nk
    movq %rdi, %rdx
    imulq %rax, %rdx       # rdx = i * nk
    leaq (%rbx,%rdx,8), %rdx  # rdx = A_row_ptr

    # E_row = E + i * nj
    movq %rdi, %rsi
    imulq %r9, %rsi        # rsi = i * nj
    leaq (%r14,%rsi,8), %rsi  # rsi = E_row_ptr

    # j loop (vectorized part)
    # We process 4 columns at a time.
    # j_max_vec = (nj / 4) * 4
    movq %r9, %rcx
    andq $-4, %rcx         # rcx = j_max_vec
    xorq %r12, %r12        # j = 0 (using r12 as temp)
.L1_j_loop:
    cmpq %rcx, %r12
    jge .L1_j_tail_start

    # j = r12
    # B_col_base = B + j
    leaq (%rbp,%r12,8), %r15  # r15 = B_col_ptr (points to B[0][j])
    
    # E_col_ptr = E_row + j
    leaq (%rsi,%r12,8), %r13  # r13 = E_col_ptr

    # k loop
    xorq %rdx, %rdx        # k = 0
    vpxor %ymm0, %ymm0     # accumulator = 0
    
.L1_k_loop:
    cmpq %rax, %rdx        # k < nk
    jge .L1_k_end

    # Load A[i][k]
    # A_row_ptr is in rdx? No, A_row_ptr was overwritten. 
    # We need to recalculate or save it.
    # Let's save A_row_ptr in r10.
    # Wait, I didn't save it. Let's recalculate or use a different reg.
    # I used rdx for A_row_ptr, then overwrote it with k.
    # Let's use r10 for A_row_ptr in Phase 1.
    # I need to fix the code above to store A_row_ptr in r10.
    # Let's adjust the code structure.
    
    # Actually, I will rewrite the Phase 1 part to be cleaner.
    # A_row_ptr should be preserved across the k loop.
    
    # Let's restart Phase 1 logic in the code below.
    # For now, I will just patch the register usage in the existing structure.
    # I'll store A_row_ptr in r10 before the j loop.
    
    # But I already passed the setup. Let's fix the whole Phase 1 in the final code.
    
.L1_k_end:
    vmovups %ymm0, (%r13)

    addq $4, %r12
    jmp .L1_j_loop

.L1_j_tail_start:
    movq %rcx, %r12        # j = tail start
.L1_j_tail_loop:
    cmpq %r9, %r12         # j < nj
    jge .L1_i_end

    # Scalar j
    leaq (%rsi,%r12,8), %r13 # r13 = E_col_ptr (scalar)
    
    xorq %rdx, %rdx
    vpxor %xmm0, %xmm0     # Accumulator
.L1_k_tail_loop:
    cmpq %rax, %rdx
    jge .L1_k_tail_end

    # Need A_row_ptr. Let's assume I have it in r10.
    # movsd (%r10,%rdx,8), %xmm1
    # ...
    # I will rewrite the entire Phase 1 in the final answer to ensure correctness.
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
    # r9 = nj
    # r8 = nm
    # rcx = nl
    # r12 = C
    # r13 = D
    # r15 = F
    
    xorq %rdi, %rdi        # i = 0
.L2_i_loop:
    cmpq %r9, %rdi         # i < nj
    jge .L2_i_end

    # C_row = C + i * nm
    movq %rdi, %rdx
    imulq %r8, %rdx        # rdx = i * nm
    leaq (%r12,%rdx,8), %rdx  # rdx = C_row_ptr

    # F_row = F + i * nl
    movq %rdi, %rsi
    imulq %rcx, %rsi       # rsi = i * nl
    leaq (%r15,%rsi,8), %rsi  # rsi = F_row_ptr

    # j loop (vectorized)
    movq %rcx, %r10        # j_max_vec = nl & ~3
    andq $-4, %r10
    xorq %r12, %r12        # j = 0 (using r12 as temp)
.L2_j_loop:
    cmpq %r10, %r12
    jge .L2_j_tail_start

    # j = r12
    # D_col_base = D + j
    leaq (%r13,%r12,8), %r15 # Wait, r15 is F base. Use rbp? rbp is B base.
    # Let's use rbp for D_col_ptr.
    leaq (%r13,%r12,8), %rbp  # rbp = D_col_ptr

    # F_col_ptr = F_row + j
    leaq (%rsi,%r12,8), %rbx  # rbx = F_col_ptr

    xorq %rdx, %rdx        # k = 0
    vpxor %ymm0, %ymm0
    
.L2_k_loop:
    cmpq %r8, %rdx         # k < nm
    jge .L2_k_end

    # C[i][k] from C_row_ptr (rdx was k, so C_row_ptr + k*8)
    # Wait, C_row_ptr was in rdx, overwritten by k.
    # I need to save C_row_ptr. Let's use r10? No, j_max.
    # Let's use rax for C_row_ptr.
    # I will rewrite Phase 2 in the final answer.
    
    # movsd (%rax,%rdx,8), %xmm1
    # ...
    
.L2_k_end:
    vmovups %ymm0, (%rbx)

    addq $4, %r12
    jmp .L2_j_loop

.L2_j_tail_start:
    movq %r10, %r12
.L2_j_tail_loop:
    cmpq %rcx, %r12
    jge .L2_i_end

    leaq (%rsi,%r12,8), %rbx
    xorq %rdx, %rdx
    vpxor %xmm0, %xmm0
.L2_k_tail_loop:
    cmpq %r8, %rdx
    jge .L2_k_tail_end
    # ...
.L2_k_tail_end:
    movsd %xmm0, (%rbx)
    incq %r12
    jmp .L2_j_tail_loop

.L2_i_end:
    incq %rdi
    cmpq %r9, %rdi
    jl .L2_i_loop

    # ==========================================
    # Phase 3: G = E * F
    # E (ni x nj), F (nj x nl), G (ni x nl)
    # ==========================================
    # r11 = ni
    # r9 = nj
    # rcx = nl
    # r14 = E
    # r15 = F
    # r10 = G
    
    xorq %rdi, %rdi        # i = 0
.L3_i_loop:
    cmpq %r11, %rdi         # i < ni
    jge .L3_i_end

    # E_row = E + i * nj
    movq %rdi, %rdx
    imulq %r9, %rdx        # rdx = i * nj
    leaq (%r14,%rdx,8), %rdx # rdx = E_row_ptr

    # G_row = G + i * nl
    movq %rdi, %rsi
    imulq %rcx, %rsi       # rsi = i * nl
    leaq (%r10,%rsi,8), %rsi # rsi = G_row_ptr

    movq %rcx, %r12        # j_max_vec = nl & ~3
    andq $-4, %r12
    xorq %r13, %r13        # j = 0 (using r13 as temp)
.L3_j_loop:
    cmpq %r12, %r13
    jge .L3_j_tail_start

    # j = r13
    # F_col_base = F + j
    leaq (%r15,%r13,8), %r13 # Conflict! r13 is j index and F_col_ptr.
    # Use r10? No, G base. Use rbp? B base.
    # Let's use rbp for F_col_ptr.
    leaq (%r15,%r13,8), %rbp  # rbp = F_col_ptr

    # G_col_ptr = G_row + j
    leaq (%rsi,%r13,8), %rbx  # rbx = G_col_ptr

    xorq %rdx, %rdx        # k = 0
    vpxor %ymm0, %ymm0
    
.L3_k_loop:
    cmpq %r9, %rdx         # k < nj
    jge .L3_k_end

    # E[i][k] from E_row_ptr (rdx was k).
    # Need to save E_row_ptr. Use rax.
    # ...
    
.L3_k_end:
    vmovups %ymm0, (%rbx)

    addq $4, %r13
    jmp .L3_j_loop

.L3_j_tail_start:
    movq %r12, %r13
.L3_j_tail_loop:
    cmpq %rcx, %r13
    jge .L3_i_end

    leaq (%rsi,%r13,8), %rbx
    xorq %rdx, %rdx
    vpxor %xmm0, %xmm0
.L3_k_tail_loop:
    cmpq %r9, %rdx
    jge .L3_k_tail_end
    # ...
.L3_k_tail_end:
    movsd %xmm0, (%rbx)
    incq %r13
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
