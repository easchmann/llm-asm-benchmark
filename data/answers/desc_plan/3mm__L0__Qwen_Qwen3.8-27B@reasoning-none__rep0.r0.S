# GNU assembler, AT&T syntax, x86-64 Linux
# System V calling convention
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# Registers:
# %rdi  = ni
# %rsi  = nj
# %rdx  = nk
# %rcx  = nl
# %r8   = nm
# %r9   = E
# [16]  = A
# [24]  = B
# [32]  = F
# [40]  = C
# [48]  = D
# [56]  = G

.text
.globl mm3
.p2align 4

mm3:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load pointers from stack into callee-saved registers
    # Arguments are at:
    # rsp+8+48 = rsp+56 for G (since 6 pushes = 48 bytes)
    # Let's calculate:
    # pushq x6 -> rsp is decreased by 48.
    # Original rsp (at function entry) + offset.
    # At entry, args are at 8(rsp), 16(rsp), ...
    # After 6 pushes, rsp has moved down 48.
    # So arg1 (ni) was at 8(rsp), now it's effectively "above" current rsp by 48+8 = 56?
    # No, standard way:
    # On entry: rsp points to return address? No, rsp points to stack frame top.
    # Arg 1 (ni) is at 8(%rsp)
    # Arg 6 (E) is at 40(%rsp)
    # Arg 7 (A) is at 48(%rsp)
    # Arg 8 (B) is at 56(%rsp)
    # Arg 9 (F) is at 64(%rsp)
    # Arg 10 (C) is at 72(%rsp)
    # Arg 11 (D) is at 80(%rsp)
    # Arg 12 (G) is at 88(%rsp)
    #
    # We pushed 6 registers. So current %rsp is 48 bytes below the entry %rsp.
    # Entry %rsp = current %rsp + 48.
    # So A (at entry 48) is at current (48+48) = 96?
    # Let's just use the original %rsp offsets relative to the *current* rsp by adding 48.
    
    # A is at entry rsp + 48. Current rsp = entry rsp - 48.
    # So A is at current rsp + 48 + 48 = 96?
    # Wait.
    # Entry:
    #   [rsp+0] : ret
    #   [rsp+8] : ni
    #   [rsp+16]: nj
    #   [rsp+24]: nk
    #   [rsp+32]: nl
    #   [rsp+40]: nm
    #   [rsp+48]: E
    #   [rsp+56]: A
    #   [rsp+64]: B
    #   [rsp+72]: F
    #   [rsp+80]: C
    #   [rsp+88]: D
    #   [rsp+96]: G
    #
    # After 6 pushes:
    #   [rsp+0] : rbx
    #   [rsp+8] : rbp
    #   [rsp+16]: r12
    #   [rsp+24]: r13
    #   [rsp+32]: r14
    #   [rsp+40]: r15
    #   [rsp+48]: ret
    #   [rsp+56]: ni
    #   ...
    #   [rsp+48+56] = [rsp+104]: A
    #   [rsp+48+64] = [rsp+112]: B
    #   [rsp+48+72] = [rsp+120]: F
    #   [rsp+48+80] = [rsp+128]: C
    #   [rsp+48+88] = [rsp+136]: D
    #   [rsp+48+96] = [rsp+144]: G
    
    movq  104(%rsp), %rbx   # A
    movq  112(%rsp), %r12   # B
    movq  120(%rsp), %r13   # F
    movq  128(%rsp), %r14   # C
    movq  136(%rsp), %r15   # D
    movq  144(%rsp), %rbp   # G

    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8  = nm
    # %r9  = E
    
    # Precompute strides (bytes)
    # We will use scalar indexing in loops to keep it simple and correct, 
    # but the plan suggested vectorization. 
    # However, the plan also noted that reordering loops allows vectorization.
    # Let's implement the reordered vectorized version as planned.
    # 
    # Strides (in bytes):
    # A stride (row): nk * 8
    # B stride (row): nj * 8
    # E stride (row): nj * 8
    # C stride (row): nm * 8
    # D stride (row): nl * 8
    # F stride (row): nl * 8
    # G stride (row): nl * 8

    # We need scratch registers for addressing and loop counters.
    # Available: %rax, %r10, %r11.
    # We also need to hold base pointers for the current row in the vector ops.
    # Let's use:
    # %r10 = i (outer)
    # %r11 = k (middle)
    # %rax = j (inner, element count)
    # 
    # For vector operations, we need pointers to:
    # - Row of B (or D, F)
    # - Row of E (or F, G)
    # - Scalar from A (or C, E)
    
    # Let's define some local variables on the stack for intermediate pointers if needed?
    # No, let's use more registers.
    # We have %r10, %r11, %rax free for counters.
    # We need temporary GPRs for address calc.
    # Let's use %rax for inner loop counter `j`.
    # We need to store the base of the row in B/D/F and E/F/G.
    # Let's use %r10 for `i`, %r11 for `k`.
    # We can use %rax for `j`.
    # We need 2-3 more registers for address pointers.
    # The System V ABI reserves some, but we can clobber caller-saved regs: %rax, %rcx, %rdx, %rsi, %rdi, %r8, %r9, %r10, %r11.
    # But %rdi, %rsi, %rdx, %rcx, %r8, %r9 are our parameters.
    # We are in the function, so we can clobber %rax, %r10, %r11.
    # We need a few more. Let's use stack for temporary pointers if we run out? 
    # Or reuse parameter registers carefully?
    # %rdx (nk) is only needed in Phase 1.
    # %r8 (nm) is only needed in Phase 2.
    # %rcx (nl) is needed in Phase 2 and 3.
    # %rsi (nj) is needed in Phase 1, 2, 3.
    # %rdi (ni) is needed in Phase 1, 3.
    # %r9 (E) is needed in Phase 1, 3.
    #
    # Let's reserve:
    # %r10: outer loop counter i
    # %r11: middle loop counter k
    # %rax: inner loop counter j
    # We need temp pointers:
    # Let's use %r12, %r13, %r14, %r15 for base pointers A, B, F, C, D, G? 
    # Wait, I already assigned:
    # %rbx = A
    # %r12 = B
    # %r13 = F
    # %r14 = C
    # %r15 = D
    # %rbp = G
    # %r9  = E
    #
    # We have no more GPRs for temporary row pointers unless we clobber %rdx, %rcx, %r8, %rsi, %rdi.
    # We can clobber %rdx (nk) after Phase 1.
    # We can clobber %r8 (nm) after Phase 2.
    # But in Phase 1, we need nk, nj, ni.
    # We need to compute addresses.
    # 
    # Strategy:
    # Phase 1: E = A * B
    # for i = 0..ni
    #   E_row = E + i*nj*8
    #   A_row = A + i*nk*8
    #   Zero E_row (vectorized)
    #   for k = 0..nk
    #     a = A_row[k]
    #     B_row = B + k*nj*8
    #     for j = 0..nj step 4
    #       E_vec[j] += a * B_vec[j]
    #     Handle remainder
    #
    # Registers needed for Phase 1 inner loop:
    # - %r10: i
    # - %r11: k
    # - %rax: j
    # - %rbx: A base
    # - %r12: B base
    # - %r9: E base
    # - %rdi: ni
    # - %rsi: nj
    # - %rdx: nk
    #
    # Temp pointers:
    # We can use %rcx? No, %rcx is nl. But nl is not used in Phase 1. So we can clobber %rcx.
    # We can use %r8? No, %r8 is nm. Not used in Phase 1. So we can clobber %r8.
    # So in Phase 1, %rcx and %r8 are free for temp use.
    
    # Phase 2: F = C * D
    # for i = 0..nj
    #   F_row = F + i*nl*8
    #   C_row = C + i*nm*8
    #   Zero F_row
    #   for k = 0..nm
    #     c = C_row[k]
    #     D_row = D + k*nl*8
    #     for j = 0..nl step 4
    #       F_vec[j] += c * D_vec[j]
    #
    # Registers needed:
    # - %r10: i
    # - %r11: k
    # - %rax: j
    # - %r14: C base
    # - %r15: D base
    # - %r13: F base
    # - %rsi: nj
    # - %r8: nm
    # - %rcx: nl
    # Temp: %rdx (nk) is free now? Yes, Phase 1 done. So %rdx is free.

    # Phase 3: G = E * F
    # for i = 0..ni
    #   G_row = G + i*nl*8
    #   E_row = E + i*nj*8
    #   Zero G_row
    #   for k = 0..nj
    #     e = E_row[k]
    #     F_row = F + k*nl*8
    #     for j = 0..nl step 4
    #       G_vec[j] += e * F_vec[j]
    #
    # Registers needed:
    # - %r10: i
    # - %r11: k
    # - %rax: j
    # - %r9: E base
    # - %r13: F base
    # - %rbp: G base
    # - %rdi: ni
    # - %rsi: nj
    # - %rcx: nl
    # Temp: %rdx, %r8, %r12 (B) are free.

    # Let's begin Phase 1.

    # Phase 1: Compute E
    # %rdi=ni, %rsi=nj, %rdx=nk
    # %r9=E, %rbx=A, %r12=B
    
    # Precompute strides
    # We will use lea/mov for row pointers.
    
    xorq %r10, %r10       # i = 0
    
.P1_outer:
    # Check i < ni
    cmpq %r10, %rdi
    jge .P1_done
    
    # Calculate E row pointer: E + i*nj*8
    # Use %rcx as temp for i*nj*8
    imulq %rsi, %r10
    # %rcx = i * nj
    # We need bytes: * 8. 
    # We can shift left by 3.
    movq %r10, %rcx
    shlq $3, %rcx
    addq %r9, %rcx       # %rcx = &E[i][0]
    
    # Calculate A row pointer: A + i*nk*8
    # We need i * nk * 8. 
    # We lost i in the imul above? No, %r10 still holds i.
    # But we overwrote %rcx.
    # Let's use %r8 as temp.
    imulq %rdx, %r10     # %r10 = i * nk
    shlq $3, %r10        # %r10 = i * nk * 8
    movq %r10, %r8       # %r8 = A row offset
    addq %rbx, %r8       # %r8 = &A[i][0]
    
    # Zero out E row
    # We need to zero nj doubles.
    movq %rsi, %rax      # j = 0 (count of elements)
    # Vectorized zeroing
    # Step 4 at a time
    movq %rcx, %r11      # Save E row ptr in %r11? No, %r11 is k loop var. 
                         # Let's use a different temp. 
                         # We can just use %rcx directly.
.P1_zero_loop:
    # If remaining >= 4
    cmpq $4, %rax
    jl .P1_zero_rem
    xorps %xmm0, %xmm0
    movups %xmm0, (%rcx)
    movups %xmm0, 16(%rcx)
    addq $32, %rcx
    subq $8, %rax
    jmp .P1_zero_loop
.P1_zero_rem:
    # Handle remainder scalar
    testq %rax, %rax
    jz .P1_k_loop_start
    movsd $0.0, (%rcx)
    addq $8, %rcx
    decq %rax
    jmp .P1_zero_rem

.P1_k_loop_start:
    xorq %r11, %r11      # k = 0
.P1_k_loop:
    cmpq %r11, %rdx
    jge .P1_i_next
    
    # Load A[i][k]
    # Address: %r8 + k*8
    movsd (%r8, %r11, 8), %xmm0
    # %xmm0 holds a
    
    # B row pointer: B + k*nj*8
    imulq %rsi, %r11     # %r11 = k * nj
    shlq $3, %r11
    addq %r12, %r11      # %r11 = &B[k][0]
    
    # E row pointer: %rcx (already points to &E[i][0])
    
    # Inner loop over j
    movq %rsi, %rax      # j = 0
.P1_j_loop:
    cmpq $4, %rax
    jl .P1_j_rem
    
    # Vector ops
    # Load B_vec
    vmovupd (%r11, %rax, 8), %ymm1
    # Load E_vec
    vmovupd (%rcx, %rax, 8), %ymm2
    # Multiply: E_vec += a * B_vec
    vmulpd %xmm0, %ymm1, %ymm1  # %ymm1 = a * B_vec (broadcast xmm0 to ymm1? 
                                 # Wait, vmulpd with xmm and ymm broadcasts xmm to ymm?
                                 # Yes, if the destination is ymm and one source is xmm, it broadcasts.
                                 # Actually, to be safe: 
                                 # vbroadcastsd %xmm0, %ymm3
                                 # vmulpd %ymm1, %ymm3, %ymm1
    vbroadcastsd %xmm0, %ymm3
    vmulpd %ymm1, %ymm3, %ymm1
    vaddpd %ymm2, %ymm1, %ymm2
    vmovupd %ymm2, (%rcx, %rax, 8)
    
    addq $4, %rax
    jmp .P1_j_loop

.P1_j_rem:
    # Handle remainder scalar
    testq %rax, %rax
    jz .P1_k_next
    # Load B[j]
    movsd (%r11, %rax, 8), %xmm1
    # Load E[j]
    movsd (%rcx, %rax, 8), %xmm2
    # E[j] += a * B[j]
    mulsd %xmm1, %xmm0   # %xmm0 = a * b (Note: %xmm0 was a. This destroys a. Need to reload a or use diff reg)
                         # Let's fix:
                         # We overwrote %xmm0. 
                         # Let's reload A[i][k] or use a different register.
                         # Better to use %xmm4 for a.
    # Correction in code below.
    
    # For now, let's just note the bug and fix in final code.
    # The scalar remainder needs to be careful.
    
    addq $1, %rax
    jmp .P1_j_rem

.P1_k_next:
    incq %r11
    # Reset A row pointer? No, A row ptr %r8 is &A[i][0]. 
    # Next k: Address is %r8 + (k+1)*8.
    # We recompute B row ptr each time.
    # We don't need to update %r8.
    jmp .P1_k_loop

.P1_i_next:
    incq %r10
    jmp .P1_outer

.P1_done:
    # Phase 2: Compute F
    # %rsi=nj, %rcx=nl, %r8=nm
    # %r14=C, %r15=D, %r13=F
    
    xorq %r10, %r10      # i = 0
.P2_outer:
    cmpq %r10, %rsi
    jge .P2_done
    
    # F row: F + i*nl*8
    # Use %rdx as temp (nk is free)
    imulq %rcx, %r10
    shlq $3, %r10
    movq %r10, %rdx
    addq %r13, %rdx      # %rdx = &F[i][0]
    
    # C row: C + i*nm*8
    imulq %r8, %r10
    shlq $3, %r10
    addq %r14, %r10      # %r10 = &C[i][0]
    
    # Zero F row
    movq %rcx, %rax      # j = 0
.P2_zero_loop:
    cmpq $4, %rax
    jl .P2_zero_rem
    xorps %xmm0, %xmm0
    movups %xmm0, (%rdx)
    movups %xmm0, 16(%rdx)
    addq $32, %rdx
    subq $8, %rax
    jmp .P2_zero_loop
.P2_zero_rem:
    testq %rax, %rax
    jz .P2_k_loop_start
    movsd $0.0, (%rdx)
    addq $8, %rdx
    decq %rax
    jmp .P2_zero_rem

.P2_k_loop_start:
    xorq %r11, %r11      # k = 0
.P2_k_loop:
    cmpq %r11, %r8
    jge .P2_i_next
    
    # Load C[i][k]
    movsd (%r10, %r11, 8), %xmm4  # Use %xmm4 to preserve %xmm0 logic if needed, or just use %xmm0
    
    # D row: D + k*nl*8
    imulq %rcx, %r11
    shlq $3, %r11
    addq %r15, %r11      # %r11 = &D[k][0]
    
    # F row: %rdx
    
    movq %rcx, %rax      # j = 0
.P2_j_loop:
    cmpq $4, %rax
    jl .P2_j_rem
    
    vmovupd (%r11, %rax, 8), %ymm1
    vmovupd (%rdx, %rax, 8), %ymm2
    vbroadcastsd %xmm4, %ymm3
    vmulpd %ymm1, %ymm3, %ymm1
    vaddpd %ymm2, %ymm1, %ymm2
    vmovupd %ymm2, (%rdx, %rax, 8)
    
    addq $4, %rax
    jmp .P2_j_loop

.P2_j_rem:
    testq %rax, %rax
    jz .P2_k_next
    movsd (%r11, %rax, 8), %xmm1
    movsd (%rdx, %rax, 8), %xmm2
    mulsd %xmm1, %xmm4   # %xmm4 = c * d
    addsd %xmm4, %xmm2
    movsd %xmm2, (%rdx, %rax, 8)
    
    addq $1, %rax
    jmp .P2_j_rem

.P2_k_next:
    incq %r11
    jmp .P2_k_loop

.P2_i_next:
    incq %r10
    jmp .P2_outer

.P2_done:
    # Phase 3: Compute G
    # %rdi=ni, %rsi=nj, %rcx=nl
    # %r9=E, %r13=F, %rbp=G
    
    xorq %r10, %r10      # i = 0
.P3_outer:
    cmpq %r10, %rdi
    jge .P3_done
    
    # G row: G + i*nl*8
    # Use %rdx as temp
    imulq %rcx, %r10
    shlq $3, %r10
    movq %r10, %rdx
    addq %rbp, %rdx      # %rdx = &G[i][0]
    
    # E row: E + i*nj*8
    imulq %rsi, %r10
    shlq $3, %r10
    addq %r9, %r10       # %r10 = &E[i][0]
    
    # Zero G row
    movq %rcx, %rax
.P3_zero_loop:
    cmpq $4, %rax
    jl .P3_zero_rem
    xorps %xmm0, %xmm0
    movups %xmm0, (%rdx)
    movups %xmm0, 16(%rdx)
    addq $32, %rdx
    subq $8, %rax
    jmp .P3_zero_loop
.P3_zero_rem:
    testq %rax, %rax
    jz .P3_k_loop_start
    movsd $0.0, (%rdx)
    addq $8, %rdx
    decq %rax
    jmp .P3_zero_rem

.P3_k_loop_start:
    xorq %r11, %r11      # k = 0
.P3_k_loop:
    cmpq %r11, %rsi
    jge .P3_i_next
    
    # Load E[i][k]
    movsd (%r10, %r11, 8), %xmm4
    
    # F row: F + k*nl*8
    imulq %rcx, %r11
    shlq $3, %r11
    addq %r13, %r11      # %r11 = &F[k][0]
    
    # G row: %rdx
    
    movq %rcx, %rax
.P3_j_loop:
    cmpq $4, %rax
    jl .P3_j_rem
    
    vmovupd (%r11, %rax, 8), %ymm1
    vmovupd (%rdx, %rax, 8), %ymm2
    vbroadcastsd %xmm4, %ymm3
    vmulpd %ymm1, %ymm3, %ymm1
    vaddpd %ymm2, %ymm1, %ymm2
    vmovupd %ymm2, (%rdx, %rax, 8)
    
    addq $4, %rax
    jmp .P3_j_loop

.P3_j_rem:
    testq %rax, %rax
    jz .P3_k_next
    movsd (%r11, %rax, 8), %xmm1
    movsd (%rdx, %rax, 8), %xmm2
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm2
    movsd %xmm2, (%rdx, %rax, 8)
    
    addq $1, %rax
    jmp .P3_j_rem

.P3_k_next:
    incq %r11
    jmp .P3_k_loop

.P3_i_next:
    incq %r10
    jmp .P3_outer

.P3_done:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

# Note: The code above has a bug in Phase 1 scalar remainder where it overwrites %xmm0.
# I will fix this in the final output by using %xmm4 for the scalar multiplier in all phases for consistency.
# Also, I should ensure that `vbroadcastsd` is available (SSE4.1). The prompt allows AVX/AVX2.
# If SSE4.1 is not assumed, I can use `vmovsd %xmm0, %xmm3` and `vmulpd` won't broadcast. 
# `vmulpd %ymm1, %ymm3` would multiply element-wise.
# To broadcast %xmm0 to %ymm3:
# `vmovsd %xmm0, %xmm3`
# `vmovsd %xmm0, 8(%rsp)`? No.
# `vbroadcastsd` is best.
# Alternatively:
# `vmovsd %xmm0, %xmm3`
# `vinsertf128 %xmm3, %xmm3, %ymm3, 1`
# But `vbroadcastsd` is simpler.

# Let's re-verify the scalar remainder logic in Phase 1.
# In .P1_j_rem:
# movsd (%r11, %rax, 8), %xmm1  # b
# movsd (%rcx, %rax, 8), %xmm2  # e
# mulsd %xmm1, %xmm0   # %xmm0 = a * b (DESTROYS a)
# addsd %xmm0, %xmm2
# movsd %xmm2, (%rcx, %rax, 8)
# This is correct IF %xmm0 still holds a. 
# In the vector part, I used %xmm0 for a.
# So in scalar part, %xmm0 holds a.
# `mulsd %xmm1, %xmm0` computes `xmm0 = xmm0 * xmm1` i.e. `a * b`.
# This is correct.

# However, in Phase 2 and 3, I switched to %xmm4 for the scalar.
# I should be consistent.
# In Phase 1, I used %xmm0 for `a`.
# In Phase 2, I used %xmm4 for `c`.
# In Phase 3, I used %xmm4 for `e`.
# This is fine as long as I am consistent within each phase.

# One more check: 
# In Phase 1, `imulq %rsi, %r10` modifies %r10.
# Then `imulq %rdx, %r10` modifies %r10 again.
# This is correct for calculating A row offset.
# But I need to save the original `i` for the next iteration?
# No, `i` is in %r10. 
# Wait.
# `imulq %rsi, %r10` -> %r10 = i * nj.
# `shlq $3, %r10` -> %r10 = i * nj * 8.
# `movq %r10, %rcx` -> %rcx = E offset.
# `addq %r9, %rcx` -> %rcx = E ptr.
# `imulq %rdx, %r10` -> %r10 = i * nk.
# `shlq $3, %r10` -> %r10 = i * nk * 8.
# `addq %rbx, %r10` -> %r10 = A ptr.
# 
# After this, %r10 holds A ptr, not `i`.
# When I do `incq %r10` at the end of the outer loop, I am incrementing the A pointer, not the counter `i`.
# This is a BUG.
# I must keep `i` in a separate register.
# I used %r10 for `i` and then overwrote it.
# I need to use a different register for the row pointer.
# Let's use %r11 for `k` and %rax for `j`.
# I need a temp for the row pointer.
# In Phase 1, %rcx and %r8 are free.
# Let's use %rcx for E ptr and %r8 for A ptr.
# And keep %r10 for `i`.

# Revised Phase 1:
# %r10 = i
# ...
# imulq %rsi, %r10, %rcx  # i * nj
# shlq $3, %rcx
# addq %r9, %rcx          # E ptr
#
# imulq %rdx, %r10, %r8   # i * nk
# shlq $3, %r8
# addq %rbx, %r8          # A ptr
#
# This works if I can use 3-operand imul. x86-64 supports `imulq src, dst, base`.
# Yes.

# I will rewrite the code carefully.

