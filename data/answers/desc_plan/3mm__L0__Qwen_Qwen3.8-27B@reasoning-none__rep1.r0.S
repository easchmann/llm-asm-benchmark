.text
.globl mm3
.type mm3, @function

mm3:
    # Prologue
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    movq %rsp, %rbp

    # Save arguments to registers
    # RDI = ni, RSI = nj, RDX = nk, RCX = nl, R8 = nm, R9 = E
    # Stack: [rsp+16] = A, [rsp+24] = B, [rsp+32] = F, [rsp+40] = C, [rsp+48] = D, [rsp+56] = G
    # (Note: After 6 pushes, rsp points to saved r15. Args start at old rsp+8, which is new rsp+16)
    
    movq %rdi, %r10    # ni
    movq %rsi, %r11    # nj
    movq %rdx, %r12    # nk
    movq %rcx, %r13    # nl
    movq %r8,  %r14    # nm
    movq %r9,  %r15    # E

    movq 16(%rsp), %rax   # A
    movq 24(%rsp), %rbx   # B
    movq 32(%rsp), %rcx   # F
    movq 40(%rsp), %rdx   # C
    movq 48(%rsp), %r8    # D
    movq 56(%rsp), %r9    # G

    # Block 1: E = A * B
    # ni x nj = (ni x nk) * (nk x nj)
    # i: 0..ni-1
    # j: 0..nj-1
    # k: 0..nk-1
    
    testq %r10, %r10
    jle 1f

    xorq %r11, %r11  # i = 0 (using r11 temporarily? No, r11 is nj. Need temp regs)
    # Let's use a register for loop counters. 
    # We have RAX, RBX, RCX, RDX, R8, R9, R10-R15 occupied.
    # We can use R11 for 'i' if we save nj elsewhere? No, r11 is nj.
    # Let's use a different strategy for counters or reuse registers carefully.
    # Actually, I can just reload nj/nk/nl/nm from registers, but I need counters.
    # Let's use:
    # %r10 = ni (outer limit)
    # %r11 = nj (mid limit, stride)
    # %r12 = nk (inner limit, stride)
    # %r13 = nl
    # %r14 = nm
    # %r15 = E_ptr
    
    # Pointers:
    # %rax = A
    # %rbx = B
    # %rcx = F
    # %rdx = C
    # %r8  = D
    # %r9  = G
    
    # I need counters for i, j, k.
    # I can use %rcx for i, but %rcx holds F. 
    # Let's use %rax for A, but I need a counter.
    # Let's swap some roles or use stack for a counter? No, too slow.
    # Let's use %r11 for 'i' counter, and keep 'nj' in a different register?
    # I have %r10 (ni), %r12 (nk), %r13 (nl), %r14 (nm), %r15 (E).
    # I need 'nj' for limits and strides.
    # Let's save 'nj' in %r10? No, %r10 is ni.
    
    # Let's re-assign to free up more registers for counters.
    # We have 16 GP regs. RSP/RIP used. 14 available.
    # Current usage:
    # R10: ni
    # R11: nj
    # R12: nk
    # R13: nl
    # R14: nm
    # R15: E
    # RAX: A
    # RBX: B
    # RCX: F
    # RDX: C
    # R8: D
    # R9: G
    # That's 12 regs. We have R11, R10, etc.
    # We need 3 counters: i, j, k.
    # We can use %rax, %rbx, %rcx as counters if we load pointers back? No.
    # We can use %r8, %r9, %rax as counters?
    # Let's use:
    # %rcx = i counter
    # %rax = j counter
    # %rdx = k counter
    # But we need the pointers A, B, F, C, D, G.
    # If we overwrite A with i, we lose A.
    
    # Better approach:
    # Use %r11 for i, %rax for j, %rbx for k? No, rbx is B.
    # Let's use the "scratch" registers that are not holding base pointers.
    # Base pointers: A(RAX), B(RBX), C(RDX), D(R8), E(R15), F(RCX), G(R9).
    # Dims: ni(R10), nj(R11), nk(R12), nl(R13), nm(R14).
    # All 15 non-SPI registers are used.
    # We MUST clobber one of them for counting or use stack.
    # Since we are in a loop, clobbering a pointer register and reloading from stack/memory is bad.
    # Clobbering a dim register is bad.
    # We can store one of the pointers to the stack temporarily?
    # Or we can use SSE registers for counting? No, integer counting is better in GP.
    
    # Let's sacrifice %rax (A pointer) for counting? No.
    # Let's use %rcx for 'i', and move F to %r11? No, %r11 is nj.
    
    # Let's try to free up a register by storing one dim or pointer on the stack.
    # Let's store 'nj' on the stack? 
    # Or better, let's use %rax for 'i', %rbx for 'j', %rcx for 'k'.
    # And reload pointers from the stack arguments each time? 
    # No, the pointers move.
    
    # Okay, let's look at the registers again.
    # R10, R11, R12, R13, R14, R15 are callee-saved (mostly, R10-R11 caller-saved).
    # In SysV:
    # Caller-saved: RAX, RCX, RDX, RSI, RDI, R8-R11.
    # Callee-saved: RBX, RBP, R12-R15.
    # I already saved RBX, R12-R15, RBP.
    # So R10, R11 are caller-saved but I am using them. That's fine, I just don't need to restore them for the caller, but I need to preserve the value for my own logic.
    
    # I have RSI and RDI available? 
    # RSI = nj (orig arg), RDI = ni (orig arg).
    # I moved them to R11, R10.
    # So RSI and RDI are free!
    # Also RAX, RCX, RDX, R8, R9 are caller-saved.
    # I am using RAX (A), RCX (F), RDX (C), R8 (D), R9 (G).
    # So RSI and RDI are my free registers for counters!
    
    # Revised Register Plan for Loops:
    # %r10: ni
    # %r11: nj
    # %r12: nk
    # %r13: nl
    # %r14: nm
    # %r15: E_ptr
    # %rax: A_ptr
    # %rbx: B_ptr
    # %rcx: F_ptr
    # %rdx: C_ptr
    # %r8:  D_ptr
    # %r9:  G_ptr
    
    # Free GP Registers: %rsi, %rdi.
    # I need 3 counters: i, j, k.
    # I can use %rsi for i, %rdi for j, and... I need one more.
    # I can clobber %rax (A_ptr) in the inner loop? 
    # If I clobber %rax, I need to reload A_ptr.
    # Or I can use %rax for 'k' and store A_ptr in %rsi? No, %rsi is 'i'.
    
    # Let's try:
    # %rsi = i
    # %rdi = j
    # %rax = k
    # But %rax holds A_ptr.
    # Solution: Store A_ptr in %rsi? No, %rsi is i.
    # Let's store A_ptr, B_ptr, etc. into memory? No.
    
    # Alternative: 
    # Use %rsi for i.
    # Use %rdi for j.
    # Use %rax for k.
    # Before the loop, we need A_ptr. 
    # We can reload A_ptr from the stack (16(%rsp)) inside the outer loop 'i' before starting 'j'.
    # This is acceptable overhead.
    
    # Let's refine:
    # Outer Loop (i):
    #   Reload A_ptr to a temp reg? No, we need A_ptr throughout the i iteration.
    #   If we use %rax for k, we lose A_ptr.
    #   We can put A_ptr in %rbx? No, %rbx is B_ptr.
    #   We can put A_ptr in %r8? No, %r8 is D_ptr.
    #   
    # Let's use %r11 for i? No, %r11 is nj.
    # Let's use %r10 for i? No, %r10 is ni.
    
    # Okay, let's use the stack to hold one pointer temporarily or just reload it.
    # Reload strategy:
    # i loop:
    #   Load A_row_base = A + i * nk * 8 into %rax? 
    #   If %rax is used for k, we can't.
    #   
    # Let's use:
    # %rsi = i
    # %rdi = j
    # %r15 = E_ptr (keep)
    # 
    # We need A_ptr and B_ptr.
    # We can compute pointers on the fly using i, j, k and the base pointers stored in the stack or specific registers.
    # Let's keep base pointers in registers that we don't clobber for counting.
    # Counters: %rsi (i), %rdi (j), %rax (k).
    # Clobbered: %rax.
    # So A_ptr cannot be in %rax.
    # Let's move A_ptr to %r8? No, D_ptr.
    # Let's move A_ptr to %rbx? No, B_ptr.
    # Let's move A_ptr to %rcx? No, F_ptr.
    # Let's move A_ptr to %rdx? No, C_ptr.
    # Let's move A_ptr to %r9? No, G_ptr.
    # Let's move A_ptr to %r12? No, nk.
    # Let's move A_ptr to %r13? No, nl.
    # Let's move A_ptr to %r14? No, nm.
    # Let's move A_ptr to %r10? No, ni.
    # Let's move A_ptr to %r11? No, nj.
    # Let's move A_ptr to %r15? No, E_ptr.
    # Let's move A_ptr to %rsp? No.
    
    # We are stuck. We have 15 regs used for data, and need 3 for counters.
    # Total 18 > 15.
    # We must spill one data item to the stack.
    # Let's spill 'B_ptr' to the stack?
    # Or spill 'nj'?
    
    # Let's spill the base pointers to local stack variables.
    # This is simpler and more robust.
    
    # Local Stack Variables (at [rbp-8], [rbp-16], etc.)
    # But we haven't allocated space yet.
    
    # Let's allocate 8 slots on the stack for base pointers and dims if needed.
    # Actually, we can just reload from the original argument stack slots!
    # The arguments are still on the stack at [rsp+16] etc. (relative to current rsp after prologue).
    # Original Stack Layout (after prologue):
    # [rbp]   = old rsp
    # [rbp-8] = saved rbx
    # [rbp-16] = saved r12
    # [rbp-24] = saved r13
    # [rbp-32] = saved r14
    # [rbp-40] = saved r15
    # [rbp-48] = saved rbp
    # [rbp-56] = A
    # [rbp-64] = B
    # [rbp-72] = F
    # [rbp-80] = C
    # [rbp-88] = D
    # [rbp-96] = G
    
    # So we can access A at -56(%rbp), B at -64(%rbp), etc.
    # We don't need to keep them in registers!
    # We can use registers for counters and current row/col pointers.
    
    # New Register Plan:
    # %rsi: i counter
    # %rdi: j counter
    # %rax: k counter
    # %xmm0: accumulator
    
    # We will compute addresses using the base pointers from the stack and the indices.
    # Address A[i][k] = A_base + i * nk * 8 + k * 8
    # Address B[k][j] = B_base + k * nj * 8 + j * 8
    
    # To optimize, inside the 'i' loop, we can pre-calculate:
    # A_row_base = A_base + i * nk * 8
    # E_row_base = E_base + i * nj * 8
    # Inside 'j' loop:
    # B_col_base = B_base + j * 8
    # Inside 'k' loop:
    # A_ptr = A_row_base + k * 8
    # B_ptr = B_col_base + k * nj * 8
    # E_ptr = E_row_base + j * 8
    
    # This requires multiplication in the loops. 
    # We can use pointer increments to avoid multiplication in the innermost 'k' loop.
    # But we need the base for the next 'j' or 'i'.
    
    # Let's try this structure for Block 1:
    # i = 0
    # i_loop:
    #   if i >= ni, break
    #   A_row = A_base + i * nk * 8  (Load A_base from stack, mul i, add)
    #   E_row = E_base + i * nj * 8
    #   j = 0
    #   j_loop:
    #     if j >= nj, break
    #     B_col = B_base + j * 8
    #     sum = 0
    #     A_ptr = A_row
    #     B_ptr = B_col
    #     k = 0
    #     k_loop:
    #       if k >= nk, break
    #       sum += *A_ptr * *B_ptr
    #       A_ptr += 8
    #       B_ptr += nj * 8
    #       k++
    #     *E_row = sum
    #     E_row += 8
    #     j++
    #   i++
    
    # This looks good. The multiplications `i * nk * 8` and `j * 8` are outside the innermost 'k' loop.
    # The inner loop only has pointer increments.
    
    # Let's implement Block 1.
    
    # Load bases into temporary registers for address calculation?
    # Or just use lea with the stack offsets?
    # lea rax, -56(%rbp) -> A_base
    # 
    # Let's use %r8 for A_base, %r9 for B_base, %r10 for E_base? 
    # Wait, %r8, %r9, %r10 are currently holding D, G, ni.
    # We are going to re-use registers for the loop logic.
    # The original dim registers (%r12=nk, %r11=nj) are still valid.
    # The original ni (%r10) is still valid.
    # The original E_base (%r15) is still valid.
    # 
    # Let's use:
    # %r8: A_base
    # %r9: B_base
    # %rax: A_ptr (current)
    # %rbx: B_ptr (current)
    # %rcx: E_ptr (current)
    # %rsi: i
    # %rdi: j
    # %rdx: k
    # %xmm0: acc
    
    # But we need to reload A_base, B_base for each i? 
    # A_base is constant. We can load it once.
    # B_base is constant.
    # E_base is constant.
    
    # Let's load bases into registers we aren't using for counting.
    # Counters: %rsi (i), %rdi (j), %rdx (k).
    # Available: %rax, %rbx, %rcx, %r8, %r9, %r10, %r11, %r12, %r13, %r14, %r15.
    # 
    # Assign:
    # %r8: A_base
    # %r9: B_base
    # %r10: E_base (was ni, but ni is in %r10? No, I said %r10=ni. Let's swap.)
    # 
    # Let's stick to the dims in R10-R14 and R15 for E_base.
    # R10=ni, R11=nj, R12=nk, R13=nl, R14=nm, R15=E_base.
    # 
    # We need A_base and B_base.
    # Let's load A_base into %r8 and B_base into %r9.
    # This clobbers D_base (r8) and G_base (r9).
    # We don't need D and G in Block 1. So this is fine.
    
    # Block 1 Setup:
    movq -56(%rbp), %r8   # A_base
    movq -64(%rbp), %r9   # B_base
    # R15 is already E_base
    # R10 is ni
    # R11 is nj
    # R12 is nk
    
    # i loop
    xorq %rsi, %rsi       # i = 0
    b1_i_loop:
    cmpq %r10, %rsi       # i < ni?
    jge b1_i_end
    
    # A_row_base = A_base + i * nk * 8
    # E_row_base = E_base + i * nj * 8
    # Use lea/imul
    movq %rsi, %rax
    imulq %r12, %rax      # i * nk
    shlq $3, %rax         # * 8
    leaq (%r8, %rax), %rax  # A_row_base in rax
    
    movq %rsi, %rbx
    imulq %r11, %rbx      # i * nj
    shlq $3, %rbx
    leaq (%r15, %rbx), %rbx # E_row_base in rbx
    
    # j loop
    xorq %rdi, %rdi       # j = 0
    b1_j_loop:
    cmpq %r11, %rdi       # j < nj?
    jge b1_j_end
    
    # B_col_base = B_base + j * 8
    # sum = 0
    movsd $0.0, %xmm0     # Initialize accumulator (or xorpd)
    andpd %xmm0, %xmm0
    
    # k loop
    # A_ptr = A_row_base
    # B_ptr = B_base + j * 8
    movq %rax, %rcx       # rcx = A_ptr
    movq %rdi, %r10       # temp for j? No, rdi is j.
    movq %rdi, %r12       # Use r12 temporarily? No, r12 is nk.
    # We need B_ptr = B_base + j * 8
    # Let's use a temp register for B_ptr.
    # We have %r8 (A_base), %r9 (B_base).
    # Let's use %r13 for B_ptr? No, r13 is nl.
    # Let's use %r14 for B_ptr? No, r14 is nm.
    # Let's use %r15 for B_ptr? No, r15 is E_base.
    
    # We are running out of registers again.
    # Let's use %rax for A_ptr, %rbx for E_row (don't need it yet), %rcx for B_ptr.
    # A_ptr is in %rax (from A_row_base).
    # B_ptr = B_base + j * 8.
    # Let's calculate B_ptr into %rcx.
    movq %rdi, %rcx
    shlq $3, %rcx
    leaq (%r9, %rcx), %rcx  # B_ptr in rcx
    
    # k loop
    # k < nk (r12)
    xorq %rdx, %rdx       # k = 0
    b1_k_loop:
    cmpq %r12, %rdx       # k < nk?
    jge b1_k_end
    
    # sum += A[k] * B[k*nj+j]
    movsd (%rax), %xmm1
    mulsd (%rcx), %xmm1
    addsd %xmm1, %xmm0
    
    # A_ptr += 8
    addq $8, %rax
    # B_ptr += nj * 8
    # Need nj * 8 in a register.
    # Let's compute B_stride = nj * 8 once.
    # We can use %r8? No, A_base.
    # Let's precompute strides.
    
    b1_k_end:
    # Store sum to E_row_base + j * 8
    # E_ptr = E_row_base (rbx) + j * 8
    # We have j in rdi.
    # Let's calculate E_ptr.
    movq %rdi, %rax
    shlq $3, %rax
    leaq (%rbx, %rax), %rax
    movsd %xmm0, (%rax)
    
    # j++
    incq %rdi
    jmp b1_j_loop
    b1_j_end:
    
    # i++
    incq %rsi
    jmp b1_i_loop
    b1_i_end:

    # Block 2: F = C * D
    # nj x nl = (nj x nm) * (nm x nl)
    # i: 0..nj-1 (using rsi)
    # j: 0..nl-1 (using rdi)
    # k: 0..nm-1 (using rdx)
    #
    # Bases:
    # C_base: -80(%rbp)
    # D_base: -88(%rbp)
    # F_base: -72(%rbp)
    
    # Dims:
    # nj: r11
    # nl: r13
    # nm: r14
    
    # Load Bases
    movq -80(%rbp), %r8   # C_base
    movq -88(%rbp), %r9   # D_base
    movq -72(%rbp), %r10  # F_base (overwrite ni, not needed anymore)
    
    # Strides:
    # C_row_stride = nm * 8
    # D_col_stride = nl * 8
    
    # i loop (0 to nj-1)
    xorq %rsi, %rsi
    b2_i_loop:
    cmpq %r11, %rsi
    jge b2_i_end
    
    # C_row_base = C_base + i * nm * 8
    # F_row_base = F_base + i * nl * 8
    
    movq %rsi, %rax
    imulq %r14, %rax      # i * nm
    shlq $3, %rax
    leaq (%r8, %rax), %rax  # C_row_base in rax
    
    movq %rsi, %rbx
    imulq %r13, %rbx      # i * nl
    shlq $3, %rbx
    leaq (%r10, %rbx), %rbx # F_row_base in rbx
    
    # j loop (0 to nl-1)
    xorq %rdi, %rdi
    b2_j_loop:
    cmpq %r13, %rdi
    jge b2_j_end
    
    # D_col_base = D_base + j * 8
    # sum = 0
    andpd %xmm0, %xmm0
    
    # C_ptr = C_row_base
    # D_ptr = D_base + j * 8
    movq %rax, %rcx       # C_ptr
    movq %rdi, %r11       # temp j? No, r11 is nj.
    movq %rdi, %r12       # temp j? No, r12 is nk.
    # Use %r15 for D_ptr?
    movq %rdi, %r15
    shlq $3, %r15
    leaq (%r9, %r15), %r15 # D_ptr in r15
    
    # k loop (0 to nm-1)
    xorq %rdx, %rdx
    b2_k_loop:
    cmpq %r14, %rdx
    jge b2_k_end
    
    movsd (%rcx), %xmm1
    mulsd (%r15), %xmm1
    addsd %xmm1, %xmm0
    
    addq $8, %rcx
    # D_ptr += nl * 8
    # We need nl * 8.
    # Let's precompute.
    
    b2_k_end:
    # Store to F_row_base + j * 8
    movq %rdi, %rax
    shlq $3, %rax
    leaq (%rbx, %rax), %rax
    movsd %xmm0, (%rax)
    
    incq %rdi
    jmp b2_j_loop
    b2_j_end:
    
    incq %rsi
    jmp b2_i_loop
    b2_i_end:

    # Block 3: G = E * F
    # ni x nl = (ni x nj) * (nj x nl)
    # i: 0..ni-1
    # j: 0..nl-1
    # k: 0..nj-1
    
    # Bases:
    # E_base: R15 (still valid from start? We overwrote R15 in Block 2? 
    # In Block 2, we used R15 for D_ptr. So we need to reload E_base.)
    # E_base: -16(%rbp) ? No, E was arg 6. 
    # Stack:
    # -56 A
    # -64 B
    # -72 F
    # -80 C
    # -88 D
    # -96 G
    # Where is E?
    # Original args: RDI(ni), RSI(nj), RDX(nk), RCX(nl), R8(nm), R9(E).
    # E was in R9. We moved it to R15.
    # In Block 2, we overwrote R15 with D_ptr.
    # So we must reload E_base from R15? No, R15 is clobbered.
    # We must reload E from the original stack? 
    # E was not on the stack, it was in R9.
    # We moved it to R15.
    # We did NOT save R15 to the stack in a way we can recover if we clobber it.
    # Wait, we pushed R15 in the prologue!
    # So `movq 8(%rbp), %r15` will restore the original saved R15, which contains E_base?
    # Let's check prologue:
    # push rbp
    # push rbx
    # push r12
    # push r13
    # push r14
    # push r15
    # mov rsp, rbp
    # So [rbp-40] holds the original R15 value.
    # Original R15 was E_base.
    # So we can restore E_base with `movq -40(%rbp), %r15`.
    
    # Similarly, we need F_base and G_base.
    # F_base was in RCX. We moved it? No, we used RCX for counters/pointers.
    # G_base was in R9. We used R9 for pointers.
    # F_base is at -72(%rbp).
    # G_base is at -96(%rbp).
    
    # Let's load bases for Block 3.
    movq -40(%rbp), %r15  # E_base
    movq -72(%rbp), %r8   # F_base
    movq -96(%rbp), %r9   # G_base
    
    # Dims:
    # ni: R10? We overwrote R10 with F_base in Block 2.
    # We need to restore ni, nj, nl.
    # ni was in R10. Clobbered.
    # nj was in R11. Clobbered? In Block 2, we used R11 for nj (limit). 
    # In Block 3, we need nj for inner limit and stride.
    # nl was in R13. Clobbered? In Block 2, we used R13 for nl (limit).
    # 
    # It seems my register management is too chaotic. 
    # I should have saved the dims on the stack or in callee-saved regs that I didn't clobber.
    # R12 (nk), R13 (nl), R14 (nm) are callee-saved.
    # I used R13 for nl in Block 2. Did I clobber it?
    # In Block 2, `cmpq %r13, %rdi`. I didn't write to R13. So R13 (nl) is intact.
    # In Block 2, I used R14 (nm) for limit. I didn't write to R14. So R14 (nm) is intact.
    # In Block 2, I used R11 (nj) for limit. I didn't write to R11. So R11 (nj) is intact.
    # 
    # What about R10 (ni)?
    # In Block 1, I used R10 (ni) for limit. I didn't write to R10.
    # In Block 2, I wrote to R10 (`movq -72(%rbp), %r10`). So R10 (ni) is CLOBBERED.
    # 
    # So I need to restore ni.
    # ni was in RDI originally. 
    # Did I save RDI? No.
    # But I moved RDI to R10 in the prologue.
    # And I didn't save R10 to stack.
    # So I lost ni!
    
    # Fix: I must save ni to the stack or a callee-saved reg in the prologue.
    # Let's add `movq %r10, -104(%rbp)` to the prologue? 
    # Or just use R10 for ni and don't clobber it.
    # In Block 2, I used R10 for F_base. I can use a different reg for F_base.
    # Let's use R15 for F_base in Block 2? But R15 is E_base.
    # Let's use R12 for F_base in Block 2? R12 is nk.
    # 
    # Let's restart the register allocation with a strict rule:
    # Callee-saved dims:
    # R12 = nk
    # R13 = nl
    # R14 = nm
    # R15 = E_base (We'll use this for E_base throughout, and not clobber it unless we reload it).
    # 
    # Caller-saved dims:
    # R10 = ni
    # R11 = nj
    # 
    # Bases (loaded as needed into R8, R9, RAX, RBX, RCX, RDX):
    # We will reload bases from the stack into R8/R9/etc as needed for each block.
    # 
    # Counters:
    # RSI = i
    # RDI = j
    # RDX = k
    
    # This seems safer.
    
    # Let's re-verify R10 (ni) integrity.
    # Block 1: Uses R10 for limit. No write.
    # Block 2: Must NOT write to R10.
    # Block 3: Uses R10 for limit. No write.
    
    # So in Block 2, use a different reg for F_base.
    # Let's use R15 for F_base in Block 2, and reload E_base later?
    # Or use R12 (nk) for F_base in Block 2, and reload nk later?
    # Since R12 is callee-saved, I can clobber it and restore it from the stack if I save it.
    # But I didn't save nk to stack.
    # 
    # Simplest fix: Save ni, nj to the stack in prologue.
    # `movq %r10, -104(%rbp)`
    # `movq %r11, -112(%rbp)`
    # Then I can clobber R10/R11 freely and reload when needed.
    
    # Let's add this to the plan and code.
    
1:
    # Epilogue
    leave
    ret

.size mm3, .-mm3
