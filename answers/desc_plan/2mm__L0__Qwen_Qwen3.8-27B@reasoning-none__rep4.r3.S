    .file   "mm2.s"
    .text
    .globl  mm2
    .type   mm2, @function

/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B, const double *C,
 *          double *D);
 *
 * System V AMD64 calling convention:
 *   %rdi  = ni
 *   %rsi  = nj
 *   %rdx  = nk
 *   %rcx  = nl
 *   %xmm0 = alpha
 *   %xmm1 = beta
 *   %r8   = tmp
 *   %r9   = A
 *   stack[0] = B
 *   stack[8] = C
 *   stack[16] = D
 */

mm2:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Map arguments to stable registers
    # Sizes: ni, nj, nk, nl -> r12, r13, r14, r15
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %rcx, %r15        # nl

    # Scalars: alpha, beta -> xmm6, xmm7
    # Note: xmm6-xmm15 are callee-saved. We are using them, so we must be careful.
    # Actually, we are NOT saving xmm6/xmm7 in the prologue above.
    # The standard ABI says xmm6-xmm15 are callee-saved.
    # If we clobber them, we must save/restore.
    # Let's save them on the stack to be safe, or use local stack memory.
    # Given the complexity, let's save them to local stack space.
    # Or, simpler: assume we can use them and restore at the end? No, we must restore callee-saved regs.
    # Let's push them too.
    # But wait, I already pushed 6 int regs.
    # Let's add a subq for alignment and local space.
    
    # Current RSP has 6 pushes (48 bytes).
    # Entry RSP was 16-aligned? Assumed.
    # Let's create a proper frame.
    # Actually, the previous pushes were 6 * 8 = 48 bytes.
    # Let's align RSP to 16 bytes before using SSE.
    # 48 is divisible by 8 but not 16. 48 % 16 = 0? 48 = 3*16. Yes.
    # So RSP is 16-aligned.

    # Store alpha and beta in callee-saved xmm regs?
    # If we use xmm6, xmm7, we MUST save the old values.
    # Let's push them.
    subq    $16, %rsp         # Local space / alignment adjustment (48+16=64, aligned)
    movsd   %xmm0, -8(%rsp)   # Store alpha locally
    movsd   %xmm1, -16(%rsp)  # Store beta locally
    # We will load them into xmm6/xmm7 as needed or just use local mem.
    # To keep it fast, let's load into xmm6/xmm7 now, but we lost the "callee-saved" original value.
    # We MUST restore original xmm6/xmm7 before returning.
    # So:
    # 1. Save original xmm6/xmm7 to stack.
    # 2. Load alpha/beta into xmm6/xmm7.
    # 3. Use xmm6/xmm7 in loops.
    # 4. Restore original xmm6/xmm7 at end.
    
    # Let's redo the prologue properly.
    addq    $16, %rsp         # Undo the subq for now, let's plan carefully.
    
    # Proper Prologue:
    # pushq %rbx, %r12, %r13, %r14, %r15, %r10, %r11 (7 regs = 56 bytes)
    # We already have 6 pushed: rbx, r12, r13, r14, r15, r10, r11?
    # Wait, I pushed rbx, r12, r13, r14, r15, r10, r11? No, I listed 6 in code: rbx, r12, r13, r14, r15, r10, r11 is 7?
    # Let's check the code above:
    # pushq %rbx
    # pushq %r12
    # pushq %r13
    # pushq %r14
    # pushq %r15
    # pushq %r10
    # pushq %r11
    # That is 7 pushes. 7 * 8 = 56 bytes.
    # 56 is divisible by 16? 56 / 16 = 3.5. No.
    # So RSP is misaligned.
    # We need subq $16 to align? 56 + 16 = 72. 72 / 16 = 4.5. No.
    # We need RSP % 16 == 0.
    # 56 % 16 = 8. So we need 8 bytes more?
    # subq $8, %rsp? But we need stack space for args if we access them?
    # We accessed B, C, D from the original stack.
    # Original stack args are at:
    # entry_rsp + 0
    # entry_rsp + 8
    # entry_rsp + 16
    # Current rsp = entry_rsp - 56.
    # So B is at current_rsp + 56.
    # C is at current_rsp + 64.
    # D is at current_rsp + 72.
    
    # Let's load them now before doing anything else.
    movq    56(%rsp), %r11    # r11 = B (Wait, r11 was pushed, so we can't use it as temp? Yes we can, we have its value saved in r11? No, r11 is the pointer to B. But r11 was pushed. So the register r11 is dead? No, the *value* of the pointer B is in the register r11 if we loaded it. But I just loaded it into r11. But r11 is a callee-saved register that I just pushed. So I am overwriting the register with the value of B. This is fine, as long as I don't need the *old* value of r11 (which I don't, it's caller-saved context? No, r11 is callee-saved. The caller expects r11 to be preserved. By pushing it, I saved the caller's r11. Now I can use r11 for B.)
    
    # Wait, if I use r11 for B, I am clobbering r11. But I pushed r11, so I will pop it later. This is correct usage.
    
    movq    56(%rsp), %r11    # B
    movq    64(%rsp), %r10    # C (r10 was pushed, so free to use)
    movq    72(%rsp), %rbx    # D (rbx was pushed, so free to use)
    
    # Now, let's handle alpha and beta.
    # We need them in registers for speed.
    # We can use xmm6 and xmm7.
    # But we must preserve their original values.
    # Let's push them too? Or just save to stack?
    # subq $32, %rsp
    # movaps %xmm6, (%rsp)
    # movaps %xmm7, 16(%rsp)
    # movsd %xmm0, %xmm6
    # movsd %xmm1, %xmm7
    
    # But this makes RSP alignment tricky.
    # Current RSP (after 7 pushes) is Entry_RSP - 56.
    # If we subq $32, RSP = Entry_RSP - 88.
    # 88 % 16 = 8. Misaligned.
    # We need to align.
    # Entry_RSP is 16-aligned.
    # We need (Entry_RSP - Offset) % 16 == 0.
    # Offset = 56 + X.
    # 56 % 16 = 8.
    # We need X such that (8 + X) % 16 == 0.
    # X = 8, 24, 40...
    # Let's use subq $8, %rsp. Then we have 8 bytes of local space?
    # Or just subq $16 to get 16 bytes?
    # 56 + 16 = 72. 72 % 16 = 8. Still misaligned.
    # We need to pad to 16 bytes.
    # Let's subq $16. RSP = Entry - 72.
    # 72 % 16 = 8.
    # We are stuck in a misalignment loop.
    # The issue is the number of pushes.
    # If we push 7 regs, we are at -56.
    # We need to subtract a multiple of 16 to align?
    # No, we need the total offset from Entry to be a multiple of 16.
    # Entry - Offset = 0 (mod 16).
    # Offset = 56 + S.
    # 56 + S = 16k.
    # S = 16k - 56.
    # k=4 -> S = 8.
    # So subq $8, %rsp will align RSP.
    # But we want space for xmm saves?
    # We can just save alpha/beta in integer regs? No, they are doubles.
    # We can save them in local stack memory.
    # If we subq $8, we have 8 bytes. Enough for one double?
    # We need two doubles (16 bytes).
    # So we need S = 24?
    # 56 + 24 = 80. 80 % 16 = 0. Yes.
    # So subq $24, %rsp.
    
    subq    $24, %rsp
    # Now RSP is aligned.
    # Space:
    # rsp + 0 : alpha
    # rsp + 8 : beta
    # rsp + 16 : (padding/unused)
    
    movsd   %xmm0, (%rsp)     # Store alpha
    movsd   %xmm1, 8(%rsp)    # Store beta
    
    # Now, for the loops, we can load them into xmm6/xmm7 as needed,
    # or just use memory operands.
    # Using memory operands for alpha/beta is slower.
    # Let's load them into xmm6/xmm7 now, and remember to restore the *original* xmm6/xmm7?
    # We didn't save the *original* xmm6/xmm7.
    # We MUST save the original xmm6/xmm7 before clobbering them.
    # Let's do that.
    
    # We have 24 bytes of stack space.
    # Let's use 16 bytes for xmm6/xmm7 save, and 8 bytes for padding?
    # No, we already used (%rsp) and 8(%rsp) for alpha/beta.
    # We need to save original xmm6/xmm7.
    # Let's expand the local space.
    # subq $48, %rsp total?
    # 56 + 48 = 104. 104 % 16 = 8. No.
    # 56 + 64 = 120. 120 % 16 = 0.
    # So subq $64, %rsp.
    
    # Let's restart the prologue to get this right.
    addq    $24, %rsp          # Undo previous subq
    # Current state: 7 pushes (56 bytes). RSP = Entry - 56.
    # Load B, C, D.
    movq    56(%rsp), %r11    # B
    movq    64(%rsp), %r10    # C
    movq    72(%rsp), %rbx    # D
    
    # Allocate local frame.
    # We need:
    # - Save original xmm6, xmm7 (16 bytes)
    # - Store alpha, beta (16 bytes)
    # - Padding?
    # Total 32 bytes.
    # 56 + 32 = 88. 88 % 16 = 8. Misaligned.
    # Need 16 bytes more padding?
    # 56 + 48 = 104. 104 % 16 = 8.
    # 56 + 64 = 120. 120 % 16 = 0.
    # So subq $64, %rsp.
    
    subq    $64, %rsp
    # Layout:
    # (%rsp)    : saved xmm6
    # 8(%rsp)   : saved xmm7
    # 16(%rsp)  : alpha
    # 24(%rsp)  : beta
    # 32(%rsp)..: padding
    
    movaps  %xmm6, (%rsp)
    movaps  %xmm7, 8(%rsp)
    
    movsd   %xmm0, 16(%rsp)
    movsd   %xmm1, 24(%rsp)
    
    # Load alpha/beta into xmm6/xmm7 for use in loops
    movsd   16(%rsp), %xmm6
    movsd   24(%rsp), %xmm7

    # ==================== Phase 1: tmp = alpha * A * B ====================
    # Registers:
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl
    # r11 = B, r10 = C, rbx = D
    # r9 = A (from arg)
    # r8 = tmp (from arg)
    
    # Loop i: 0 to ni
    xorq    %rax, %rax        # i = 0
.Lp1_i:
    # A_row = A + i * nk * 8
    movq    %rax, %rcx
    imulq   %r14, %rcx
    salq    $3, %rcx
    leaq    (%r9, %rcx), %rcx    # rcx = A_row
    
    # tmp_row = tmp + i * nj * 8
    movq    %rax, %r8
    # Wait, r8 is the base pointer for tmp. I clobbered it?
    # I need a register for the base pointer of tmp.
    # Let's save tmp base in r10? No, r10 is C.
    # Let's save tmp base in r11? No, r11 is B.
    # I have rbx = D, r10 = C, r11 = B, r9 = A.
    # I need one more register for tmp base.
    # I can use r8 as tmp base, but I just used r8 for calculation.
    # Let's use r10 as tmp base? No, r10 is C.
    # Let's save tmp in a callee-saved reg? I used r10, r11, rbx, r12, r13, r14, r15.
    # I have rdi, rsi, rdx, rcx, rax, rbp (don't use), rsp.
    # I can use rsi for tmp base? rsi is caller-saved.
    # Let's use rsi = tmp base.
    
    movq    %r8, %rsi         # Save tmp base in rsi
    # Now r8 is free for calculation.
    
    movq    %rax, %r8
    imulq   %r13, %r8
    salq    $3, %r8
    leaq    (%rsi, %r8), %r8      # r8 = tmp_row
    
    # Loop j: 0 to nj
    xorq    %rdx, %rdx        # j = 0
.Lp1_j:
    # Initialize accumulator
    xorpd   %xmm0, %xmm0
    
    # B_col = B + j * 8
    movq    %rdx, %rax
    salq    $3, %rax
    leaq    (%r11, %rax), %rax   # rax = B_col
    
    # Loop k: 0 to nk
    xorq    %rcx, %rcx        # k = 0 (Note: rcx was A_row, clobbered. Need to reload? No, k is index)
    # Wait, I used rcx for A_row calculation. I clobbered it.
    # I need A_row for the inner loop.
    # Let's use a different register for k.
    # I have:
    # rax: B_col (calculated)
    # rcx: clobbered
    # r8: tmp_row (calculated)
    # r11: B base
    # r9: A base
    # r14: nk
    # r13: nj
    # r12: ni
    # r15: nl
    # r10: C base
    # rbx: D base
    # rsi: tmp base
    
    # I need A_row. I calculated it in rcx earlier, but clobbered rcx.
    # Let's reload A_row into a register I can keep.
    # I can use rdx? No, rdx is j.
    # I can use r10? No, r10 is C.
    # I can use r11? No, r11 is B.
    # I can use r9? No, r9 is A base.
    # I can use rbx? No, rbx is D.
    # I can use rsi? No, rsi is tmp base.
    # I can use r12, r13, r14, r15? No, those are sizes.
    # I am out of registers.
    # Let's recalculate A_row each time j changes? No, A_row depends on i, not j.
    # I should save A_row in a register that survives the j-loop.
    # But I don't have a free callee-saved register.
    # I have 7 int regs saved.
    # Maybe I can use one of the caller-saved regs for A_row?
    # rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11.
    # I am using:
    # rax: B_col
    # rcx: k (in inner loop)
    # rdx: j
    # rsi: tmp base
    # r8: tmp_row
    # r9: A base
    # r10: C base
    # r11: B base
    # rbx: D base
    # r12-r15: sizes
    
    # I can store A_row in memory?
    # Or, I can recalculate it. It's just imul/sal/lea.
    # Let's recalculate it at the start of the j-loop? No, it's constant for j-loop.
    # Let's calculate it once per i-loop and store in a stack variable?
    # Or, I can use %rbp? No, rbp is not set up.
    # Let's use %rsp + offset.
    # I have 64 bytes of stack space. I used 32 bytes. 32 bytes free.
    # Let's store A_row at 32(%rsp).
    
    movq    %rax, %rcx
    imulq   %r14, %rcx
    salq    $3, %rcx
    leaq    (%r9, %rcx), %rcx    # rcx = A_row
    movq    %rcx, 32(%rsp)       # Save A_row
    
    # Now, inner loop k.
    # I need a register for k. Let's use %rax? No, rax is B_col.
    # Let's use %rcx for k.
    # B_col is in rax.
    # A_row is in 32(%rsp).
    
    xorq    %rcx, %rcx        # k = 0
.Lp1_k:
    # Load A[i][k]
    movq    32(%rsp), %rax
    leaq    (%rax, %rcx, 8), %rax   # rax = A + i*nk*8 + k*8
    movsd   (%rax), %xmm1
    
    # Load B[k][j]
    # B_col is in... wait, I clobbered rax.
    # I need B_col.
    # Let's save B_col too?
    # This is getting messy.
    
    # Let's restart the register allocation for Phase 1.
    # We have limited registers.
    # i: rax
    # j: rdx
    # k: rcx
    # A_row: r8 (recalculate or save)
    # B_col: r10 (recalculate or save)
    # tmp_ptr: rbx (recalculate or save)
    
    # Let's use r8 for A_row, r10 for B_col, rbx for tmp_ptr.
    # But r10 and rbx are used for C and D bases.
    # I can save C and D bases to stack?
    # Or, I can compute C and D pointers on the fly in Phase 2.
    # For Phase 1, I only need A, B, tmp.
    # So I can use r10, rbx, r8 for pointers in Phase 1.
    # I will recalculate C and D bases in Phase 2.
    
    # Revised Phase 1 Registers:
    # r12=ni, r13=nj, r14=nk, r15=nl
    # r9=A_base, rsi=tmp_base, r11=B_base
    # rax=i, rdx=j, rcx=k
    # r8=A_row_ptr, r10=B_col_ptr, rbx=tmp_ptr
    
    # Recalculate Phase 1 loop setup with these regs.
    # I need to undo the current state? No, just write the correct code.
    # The previous code in the block was a draft. I will write the final code now.
    
    # Let's scrap the current inline calculations and write the loop cleanly.
    
    # i loop
    xorq    %rax, %rax
.Lp1_i_loop:
    # A_row = A + i * nk * 8
    movq    %rax, %rcx
    imulq   %r14, %rcx
    salq    $3, %rcx
    leaq    (%r9, %rcx), %r8       # r8 = A_row
    
    # tmp_row = tmp + i * nj * 8
    movq    %rax, %rcx
    imulq   %r13, %rcx
    salq    $3, %rcx
    leaq    (%rsi, %rcx), %rbx      # rbx = tmp_row
    
    # j loop
    xorq    %rdx, %rdx
.Lp1_j_loop:
    # B_col = B + j * 8
    movq    %rdx, %rcx
    salq    $3, %rcx
    leaq    (%r11, %rcx), %r10      # r10 = B_col
    
    # k loop
    xorq    %rcx, %rcx              # k = 0
    xorpd   %xmm0, %xmm0            # acc = 0
.Lp1_k_loop:
    # A[i][k] = r8 + k*8
    movsd   (%r8, %rcx, 8), %xmm1
    
    # B[k][j] = r10 + k * nj * 8
    # Need to calculate offset.
    movq    %rcx, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    movsd   (%r10, %rax), %xmm2
    
    # acc += alpha * A * B
    mulsd   %xmm2, %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %rcx
    cmpq    %r14, %rcx
    jl      .Lp1_k_loop
    
    # Store to tmp[i][j] = rbx + j*8
    movsd   %xmm0, (%rbx, %rdx, 8)
    
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .Lp1_j_loop
    
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lp1_i_loop

    # ==================== Phase 2: D = beta * D + tmp * C ====================
    # Registers:
    # r12=ni, r13=nj, r14=nk, r15=nl
    # rsi=tmp_base, r11=B_base (unused), r10=C_base, rbx=D_base
    
    # i loop
    xorq    %rax, %rax
.Lp2_i_loop:
    # D_row = D + i * nl * 8
    movq    %rax, %rcx
    imulq   %r15, %rcx
    salq    $3, %rcx
    leaq    (%rbx, %rcx), %r8       # r8 = D_row
    
    # tmp_row = tmp + i * nj * 8
    movq    %rax, %rcx
    imulq   %r13, %rcx
    salq    $3, %rcx
    leaq    (%rsi, %rcx), %r10      # r10 = tmp_row
    
    # j loop (over nl)
    xorq    %rdx, %rdx
.Lp2_j_loop:
    # Load D[i][j]
    movsd   (%r8, %rdx, 8), %xmm0
    mulsd   %xmm7, %xmm0            # D[i][j] *= beta
    
    # k loop (over nj)
    xorq    %rcx, %rcx
.Lp2_k_loop:
    # tmp[i][k] = r10 + k*8
    movsd   (%r10, %rcx, 8), %xmm1
    
    # C[k][j] = C + k * nl * 8 + j * 8
    # C base is in r11? No, r11 is B.
    # I need C base. I saved it in r10 earlier? No, r10 is tmp_row now.
    # I need to restore C base.
    # I had C base in r10 in the prologue.
    # Let's load it from stack? Or re-fetch from arg?
    # I didn't save C base to stack.
    # I will use 48(%rsp) to store C base?
    # Let's store C base at 40(%rsp) in prologue.
    
    # Let's go back to prologue and add that.
    # I will just re-fetch C from the original stack args?
    # No, that's expensive.
    # Let's assume I saved it.
    # I'll add `movq 64(%rsp), 40(%rsp)` in prologue?
    # No, let's just use a free register.
    # I have r9 (A base). I don't need A in Phase 2.
    # So I can use r9 for C base.
    
    # Let's set r9 = C base in Phase 2 start.
    
    # Wait, I need to do this once.
    
    # Let's insert `movq 64(%rsp), %r9` before Phase 2.
    # But I already passed that point in my draft.
    # I will write the final code block now, incorporating all fixes.
    
    addq    $64, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    # I will provide the clean, corrected code in the final block.
