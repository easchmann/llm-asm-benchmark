/* x86-64 Linux, System V calling convention */
/* 
 * void mm2(long ni, long nj, long nk, long nl, 
 *          double alpha, double beta, 
 *          double *tmp, const double *A, const double *B, const double *C, double *D)
 *
 * Args:
 * %rdi = ni
 * %rsi = nj
 * %rdx = nk
 * %rcx = nl
 * %xmm0 = alpha
 * %xmm1 = beta
 * %r8  = tmp
 * %r9  = A
 * (%rsp) = B
 * (%rsp+8) = C
 * (%rsp+16) = D
 */

.text
.globl mm2
.p2align 4
mm2:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Map arguments to callee-saved registers for stability
    movq    %rdi, %rbx      # ni
    movq    %rsi, %r12      # nj
    movq    %rdx, %r13      # nk
    movq    %rcx, %r14      # nl
    
    # Move pointers to caller-saved registers for immediate use
    movq    %r8, %r10       # tmp ptr
    movq    %r9, %r11       # A ptr
    movq    (%rsp), %r8     # B ptr
    movq    8(%rsp), %r9    # C ptr
    movq    16(%rsp), %r15  # D ptr

    # alpha is in %xmm0, beta is in %xmm1. We must preserve these.
    # Since there are no callee-saved XMM registers, we will rely on not clobbering them.
    # However, we use %xmm0 and %xmm1 as constants throughout the loops.

    # Check for trivial cases or just proceed with loops
    # ni, nj, nk, nl >= 1

    # ---------------------------------------------------------
    # Phase 1: tmp = A * B
    # tmp[i][j] = sum_k A[i][k] * B[k][j]
    # Loop i: 0..ni-1
    #   Zero tmp[i][0..nj-1]
    #   Loop k: 0..nk-1
    #     a = A[i][k]
    #     Loop j: 0..nj-1 (vectorized by 4)
    #       tmp[i][j] += a * B[k][j]
    # ---------------------------------------------------------

    # Outer loop i
    xorl    %eax, %eax      # i = 0

.Lp1_i_loop:
    # ptr_A_row = A + i * nk * 8
    movq    %r13, %rcx
    imulq   %rbx, %rcx      # rcx = i * nk
    salq    $3, %rcx        # rcx = i * nk * 8
    leaq    (%r11, %rcx), %rdi  # %rdi = A[i]

    # ptr_tmp_row = tmp + i * nj * 8
    movq    %r12, %rcx
    imulq   %rbx, %rcx      # rcx = i * nj
    salq    $3, %rcx        # rcx = i * nj * 8
    leaq    (%r10, %rcx), %rdx  # %rdx = tmp[i]

    # Zero out tmp[i][0..nj-1]
    # We can vectorize this zeroing
    movq    %r12, %rcx      # j loop counter for zeroing, but let's use a separate loop or just memset-like
    # Since nj is small on average or variable, simple vector store of 0s
    xorps   %xmm2, %xmm2    # 0.0
    movdqa  %xmm2, %xmm3    # ensure 0s

    # Zero tmp row
    # nj elements. 
    # Let's do a simple loop for zeroing to avoid complex remainder handling here, 
    # or vectorize if nj is large.
    # Given the constraints, a simple scalar loop is safe but slow. 
    # Let's vectorize the zeroing.
    movq    %r12, %rcx      # count = nj
    # Number of full 4-vectors
    shrq    $2, %rcx        # nj / 4
    # Wait, we need the original nj later. We have %r12.
    # Let's use %r10 for the zeroing loop index? No, %r10 is tmp base.
    # Let's use %r10 as current pointer for zeroing? 
    # %rdx is tmp[i] base.
    
    # Actually, let's just initialize in the first k-iteration? 
    # No, we need to zero before summing.
    
    # Zeroing loop
    # We'll use %r8 for the count of vectors (nj/4)
    movq    %r12, %r8
    shrq    $2, %r8         # r8 = nj / 4
    movq    %r8, %r9        # save count in r9? No, r9 is C ptr.
    # Let's use a register we don't need for pointers right now.
    # We need r8 (B), r9 (C), r10 (tmp), r11 (A), r15 (D).
    # We have rax (i), rbx (ni), r12 (nj), r13 (nk), r14 (nl).
    # Free: rcx, rdx, rdi, rs i? No rsi is nj originally but we have r12.
    # Let's use %rcx for vector count in zeroing.
    # But we need %rdx for the pointer.
    
    # Let's just do a scalar zero loop for simplicity and correctness first, then optimize if needed.
    # Actually, vector zeroing is easy:
    # while (nj >= 4) { store 4 zeros; nj-=4; ptr+=32 }
    
    movq    %r12, %rcx      # nj
    movq    %rdx, %r10      # r10 = current tmp ptr? No, r10 is base tmp.
    # Let's use %rax for i, so we can use %r10? No.
    # Let's save tmp base in %r10.
    # Current ptr: let's use %r11? No, A.
    # Let's use %r10 for base, and a local pointer in %r11? No.
    # 
    # Let's re-allocate local pointers for Phase 1:
    # %rdi = A[i]
    # %rdx = tmp[i]
    # We will zero %rdx..%rdx+nj*8
    
    # Zeroing with AVX
    # vzero = 0
    vpxor   %ymm2, %ymm2    # ymm2 = 0
    
    movq    %r12, %rcx      # count = nj
    # Number of 4-double vectors
    shrq    $2, %rcx        # rcx = nj/4
    # Loop
    .Lzero_vec_loop:
    testq   %rcx, %rcx
    je      .Lzero_vec_done
    vmovups %ymm2, (%rdx)
    addq    $32, %rdx
    decq    %rcx
    jmp     .Lzero_vec_loop

.Lzero_vec_done:
    # Handle remainder of zeroing (nj % 4)
    movq    %r12, %rcx
    andq    $3, %rcx        # rcx = nj % 4
    .Lzero_rem_loop:
    testq   %rcx, %rcx
    je      .Lzero_rem_done
    vmovsd  %xmm2, (%rdx)   # store scalar 0 (upper bits don't matter for correctness if we only read 0)
    # Actually, to be safe, store 64-bit 0.
    movq    $0, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jmp     .Lzero_rem_loop

.Lzero_rem_done:
    # Now %rdx points to end of tmp row. We need to reset it to start for the k-loop.
    # We have %r10 as base tmp. %rbx as i.
    # Let's recalculate tmp row start pointer.
    movq    %r12, %rcx
    imulq   %rbx, %rcx
    salq    $3, %rcx
    leaq    (%r10, %rcx), %rdx  # %rdx = tmp[i]

    # Inner loop k: 0..nk-1
    xorl    %ecx, %ecx      # k = 0

.Lp1_k_loop:
    # Load A[i][k]
    movsd   0(%rdi), %xmm3  # xmm3 = a_ik
    
    # Check if a_ik is zero? Optional.
    # 
    # Loop j: 0..nj-1
    # We need to access B[k][j].
    # B is nk x nj. Row k of B starts at B + k * nj * 8.
    movq    %r12, %rdi      # ddi = nj
    imulq   %rcx, %rdi      # rdi = k * nj
    salq    $3, %rdi        # rdi = k * nj * 8
    leaq    (%r8, %rdi), %r9   # %r9 = B[k] row pointer (using r9 temporarily)
    # Wait, %r9 was C ptr. We saved C in %r9. We need C in Phase 2.
    # We must not clobber %r9 (C) and %r8 (B) and %r15 (D).
    # Let's use %r10 for B row pointer? No, %r10 is tmp base.
    # Let's use %r11 for B row pointer? No, %r11 is A base.
    # We have %rax (i), %rbx (ni), %r12 (nj), %r13 (nk), %r14 (nl).
    # %rcx (k).
    # Free: %rdi, %rsi, %rdx, %r8, %r9, %r10, %r11, %r15 are used/needed.
    # %r8 = B base, %r9 = C base, %r10 = tmp base, %r11 = A base, %r15 = D base.
    # We can use %rdi, %rdx, %rsi for pointers in inner loops.
    
    # Let's use %rsi for B row pointer.
    leaq    (%r8, %rdi), %rsi  # %rsi = B[k]
    
    # %rdx = tmp[i] (start of row)
    
    # Loop j vectorized
    movq    %r12, %rdi      # j counter
    # Vector part
    shrq    $2, %rdi        # rdi = nj / 4
    
    .Lp1_j_vec_loop:
    testq   %rdi, %rdi
    je      .Lp1_j_vec_done
    
    # Load 4 doubles from B[k][j..j+3]
    vmovupd (%rsi), %ymm1   # ymm1 = B values
    # Broadcast a_ik
    vbroadcastsd %xmm3, %ymm0  # ymm0 = a_ik? 
    # Wait, %xmm0 is alpha! We cannot clobber %xmm0.
    # We must use a different register for the broadcast.
    # Let's use %ymm4 for the product.
    # Load a_ik into %xmm3 (already done).
    # Broadcast to %ymm4?
    vbroadcastsd %xmm3, %ymm4  # ymm4 = a_ik
    
    # Multiply
    vmulpd  %ymm1, %ymm4, %ymm0  # ymm0 = a_ik * B? NO. ymm0 is alpha.
    # Use %ymm5 for result.
    vmulpd  %ymm1, %ymm4, %ymm5  # ymm5 = a_ik * B
    
    # Load current tmp values
    vmovupd (%rdx), %ymm1   # ymm1 = tmp[i][j..j+3]
    
    # Add
    vaddpd  %ymm5, %ymm1, %ymm5  # ymm5 = tmp + product
    
    # Store back
    vmovupd %ymm5, (%rdx)
    
    # Update pointers
    addq    $32, %rdx
    addq    $32, %rsi
    
    decq    %rdi
    jmp     .Lp1_j_vec_loop

.Lp1_j_vec_done:
    # Remainder
    movq    %r12, %rdi
    andq    $3, %rdi        # rdi = nj % 4
    
    .Lp1_j_rem_loop:
    testq   %rdi, %rdi
    je      .Lp1_j_rem_done
    
    # Scalar multiply-add
    # Load B[k][j]
    movsd   (%rsi), %xmm1
    # Load tmp[i][j]
    movsd   (%rdx), %xmm0   # NO, %xmm0 is alpha.
    # Use %xmm2.
    movsd   (%rdx), %xmm2
    # tmp += a * b
    # xmm2 += xmm3 * xmm1
    vmulpd  %xmm3, %xmm1, %xmm1  # xmm1 = a * b
    vaddpd  %xmm1, %xmm2, %xmm2  # xmm2 = tmp + a*b
    movsd   %xmm2, (%rdx)
    
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rdi
    jmp     .Lp1_j_rem_loop

.Lp1_j_rem_done:
    # End of j loop for this k.
    
    # Update A pointer (next k)
    addq    $8, %rdi        # %rdi = A[i] pointer
    # Note: %rdi was used for j count, so we reloaded A[i] at start of k-loop?
    # Yes, at start of .Lp1_k_loop we have %rdi = A[i] + k*8?
    # No, at start of .Lp1_k_loop, %rdi was set to A[i] + k*8?
    # Let's check.
    # At top of .Lp1_k_loop:
    #   movsd 0(%rdi), %xmm3
    #   ...
    #   addq $8, %rdi
    # This works if %rdi is the pointer to current A[i][k].
    # At the start of the i-loop, %rdi was set to A[i].
    # So yes, %rdi acts as the iterator for A row.
    
    incq    %rcx            # k++
    cmpq    %r13, %rcx      # k < nk?
    jl      .Lp1_k_loop

    # End of k loop for this i.
    
    incq    %rax            # i++
    cmpq    %rbx, %rax      # i < ni?
    jl      .Lp1_i_loop

    # ---------------------------------------------------------
    # Phase 2: D = beta * D + alpha * (tmp * C)
    # D[i][l] = beta * D[i][l] + alpha * sum_j tmp[i][j] * C[j][l]
    # Loop i: 0..ni-1
    #   Loop l: 0..nl-1 (vectorized by 4)
    #     vD = D[i][l..l+3] * beta
    #     vSum = 0
    #     Loop j: 0..nj-1
    #       t = tmp[i][j]
    #       vC = C[j][l..l+3]
    #       vSum += t * vC
    #     vD += vSum * alpha
    #     Store D
    # ---------------------------------------------------------

    xorl    %eax, %eax      # i = 0

.Lp2_i_loop:
    # ptr_tmp_row = tmp + i * nj * 8
    movq    %r12, %rcx
    imulq   %rbx, %rcx
    salq    $3, %rcx
    leaq    (%r10, %rcx), %rdx  # %rdx = tmp[i]

    # ptr_D_row = D + i * nl * 8
    movq    %r14, %rcx
    imulq   %rbx, %rcx
    salq    $3, %rcx
    leaq    (%r15, %rcx), %rsi  # %rsi = D[i]

    # Loop l vectorized
    movq    %r14, %rdi      # l count
    shrq    $2, %rdi        # rdi = nl / 4

.Lp2_l_vec_loop:
    testq   %rdi, %rdi
    je      .Lp2_l_vec_done

    # Load D[i][l..l+3]
    vmovupd (%rsi), %ymm0   # ymm0 = D
    # Multiply by beta
    vmulpd  %xmm1, %ymm0, %ymm0  # ymm0 = D * beta
    
    # Initialize vSum = 0
    vpxor   %ymm1, %ymm1    # ymm1 = 0
    
    # Base pointers for inner j loop
    # ptr_tmp = %rdx (start of row)
    # ptr_C_base for current l block: C + l * 8
    # We need C[j][l..l+3].
    # C is nj x nl. Row j starts at C + j * nl * 8.
    # Offset for l is l * 8.
    # Current l offset is (nl - (rdi*4 + ...))? 
    # Let's maintain a pointer to the current l-column in C.
    # Start of l block: 0.
    # We will iterate l in steps of 4.
    # Let's use %r10 as offset? No, %r10 is base.
    # Let's calculate C pointer for current l.
    # l_offset = (initial_nl_count - current_rdi) * 4? 
    # It's easier to use an incrementing pointer.
    
    # Let's use %r8 for B? No, B is done.
    # We can use %r8 as a temporary pointer for C row.
    # But we need C base (%r9).
    
    # Let's use %r10 for the current l offset in bytes?
    # Or just calculate C[j] + l_offset.
    
    # Let's use %r10 to hold the current l offset (in elements, or bytes).
    # We are in the vector loop for l. 
    # Let's assume we track the pointer into the row of C.
    # ptr_C_l = C + l * 8.
    # As l increases by 4, ptr_C_l increases by 32.
    
    # Let's initialize ptr_C_l for this block.
    # We don't have the current l index directly, but we can derive it.
    # Or just keep a pointer %r10 that starts at C and advances by 32 each outer l iteration?
    # No, %r9 is C base.
    # Let's use %r10 to point to C[0][l_current].
    
    # At start of .Lp2_l_vec_loop, we need to know l.
    # Let's restructure: use a loop counter for l that we increment.
    # We used %rdi for the count of vector blocks.
    # Let's use %r10 as the pointer to C[0][l_current].
    
    # How to initialize %r10?
    # It depends on how many times we've iterated.
    # Let's use a separate pointer that we update outside the j-loop.
    
    # Let's use %r10 for C_row_ptr_l.
    # At the beginning of the i-loop, %r10 should be C + 0.
    # After each l-vector iteration, %r10 += 32.
    
    # But we modified %r10 in Phase 1?
    # In Phase 1, %r10 was used as tmp base. It is still tmp base.
    # We need a new register.
    # Free: %rax (i), %rbx, %r12, %r13, %r14.
    # %rcx, %rdx, %rdi, %rsi, %r8, %r9, %r10, %r11, %r15.
    # %r8, %r9, %r11, %r15 are bases (B, C, A, D).
    # %rdx is tmp[i], %rsi is D[i].
    # We can use %r8 for the C pointer? No, B base is in %r8.
    # Wait, in Phase 2 we don't need B.
    # So we can repurpose %r8.
    # %r9 is C base.
    # Let's use %r8 to point to C[0][l_current].
    
    # But we need to initialize %r8 for each i-loop?
    # Yes, set %r8 = %r9 (C base) at start of i-loop?
    # No, %r8 is currently B base. We can overwrite it.
    
    # Let's move C base to a local?
    # %r9 is C base.
    # Let's use %r8 as the pointer to C[0][l_current].
    
    # However, we are inside the l-loop. We need to set %r8 before the l-loop starts.
    
    # Let's add:
    # movq %r9, %r8  # r8 = C
    
    # But we are already inside the .Lp2_l_vec_loop in the code structure above?
    # No, I can insert the initialization before the loop.
    
    # Let's refactor Phase 2 start:
    
    # Actually, let's just calculate the offset.
    # It's safer to use an index.
    
    # Let's use %r10 for the current l index (in bytes/8).
    
    # Let's try this:
    # %r10 = 0 (offset in bytes for l)
    # At start of i-loop: movq $0, %r10
    
    # Inside l-vector loop:
    # C_ptr = %r9 + (j * nl * 8) + %r10
    # D_ptr = %rsi + %r10 (if we maintain D ptr too? No, we can just use %r10 for both)
    # Wait, D[i] is in %rsi.
    # D[i][l] is at %rsi + l*8.
    # So if %r10 = l*8, then D is at (%rsi, %r10) and C is at (%r9, j*nl*8 + %r10).
    
    # This works!
    # Let's initialize %r10 = 0 before the l-loop.
    
    # We need to go back and insert `xorl %r10d, %r10d` before .Lp2_l_vec_loop.
    
    # Since I'm writing the code linearly, let's assume I add it there.
    
    # Back to .Lp2_l_vec_loop:
    
    # %r10 holds l * 8.
    
    # Inner loop j
    xorl    %ecx, %cx       # j = 0
    # %rdx is tmp[i]
    
.Lp2_j_loop:
    testq   %r12, %rcx
    # Check if j < nj
    # cmpq %r12, %rcx
    # jge .Lp2_j_done
    
    # Load t = tmp[i][j]
    movsd   (%rdx), %xmm2   # xmm2 = t
    addq    $8, %rdx        # next tmp element
    
    # Calculate C pointer: C + j * nl * 8 + l * 8
    # j is %rcx
    # nl is %r14
    movq    %r14, %rdi
    imulq   %rcx, %rdi      # rdi = j * nl
    salq    $3, %rdi        # rdi = j * nl * 8
    leaq    (%r9, %rdi, 1, %r10), %rdi  # rdi = C[j] + l_offset
    # Note: %r9 is C base.
    # leaq (%r9, %rdi, %r10) syntax?
    # leaq (%r9, %rdi, 1), %tmp; addq %r10, %tmp?
    # leaq (%r9, %rdi, 1, %r10) is valid if %r10 is a register.
    # Yes.
    
    # Load vC
    vmovupd (%rdi), %ymm1   # ymm1 = C[j][l..l+3]
    
    # Broadcast t
    vbroadcastsd %xmm2, %ymm3  # ymm3 = t
    
    # Multiply
    vmulpd  %ymm1, %ymm3, %ymm4  # ymm4 = t * C
    
    # Add to vSum
    vaddpd  %ymm4, %ymm0, %ymm0  # ymm0 (vSum) += product
    # Wait, vSum was in %ymm0?
    # In my previous draft:
    #   vmovupd (%rsi), %ymm0 (D)
    #   vmulpd ... %ymm0 (D*beta)
    #   vpxor %ymm1, %ymm1 (0) -> vSum?
    #   No, I put D in %ymm0. vSum should be in a different reg.
    #   Let's use %ymm1 for vSum.
    #   But I loaded C into %ymm1.
    #   
    #   Let's re-assign:
    #   %ymm0: D * beta
    #   %ymm1: vSum (init 0)
    #   %ymm2: t (scalar)
    #   %ymm3: t (broadcast)
    #   %ymm4: t * C
    #   %ymm5: C load
    
    # Corrected Phase 2 Inner:
    # 1. Load D into %ymm0, mul by beta.
    # 2. Init %ymm1 = 0.
    # 3. Loop j:
    #    Load t into %xmm2.
    #    Load C into %ymm5.
    #    Broadcast t to %ymm3.
    #    %ymm4 = %ymm3 * %ymm5.
    #    %ymm1 += %ymm4.
    # 4. %ymm1 *= alpha.
    # 5. %ymm0 += %ymm1.
    # 6. Store %ymm0.
    
    # So in .Lp2_j_loop:
    # %xmm2 = t
    # %ymm5 = C
    # %ymm3 = broadcast t
    # %ymm4 = t * C
    # %ymm1 += %ymm4
    
    # Let's rewrite the loop body with these assignments.
    
    # (Re-doing the code snippet below with correct regs)
    
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lp2_j_loop

.Lp2_j_done:
    # End of j loop.
    
    # %ymm1 is vSum.
    # Multiply by alpha
    vmulpd  %xmm0, %ymm1, %ymm1  # NO. %xmm0 is alpha. But %xmm0 is also D*beta?
    # Wait, I stored D*beta in %ymm0.
    # %xmm0 (lower 64 bits of %ymm0) holds alpha.
    # If I do vmulpd %xmm0, %ymm1, %ymm1, it will use the full 256-bit %xmm0?
    # No, %xmm0 is the 128-bit reg. AVX instructions can take %xmm.
    # But %ymm0 contains D*beta in all 256 bits?
    # No, I loaded D (4 doubles) into %ymm0.
    # So %xmm0 (lower 2 doubles) contains the first 2 of D*beta.
    # Alpha is a single double in %xmm0.
    # CONFLICT: I cannot use %ymm0 for both D*beta and Alpha.
    
    # I must keep Alpha in a separate register or memory.
    # There are no callee-saved XMMs.
    # I must store Alpha in a callee-saved GPR? No, it's a double.
    # I can store it on the stack or in a high XMM.
    # Let's use %xmm6 for Alpha?
    # At entry: movapd %xmm0, %xmm6.
    # Then use %xmm6 for alpha.
    # Use %xmm7 for beta?
    # At entry: movapd %xmm1, %xmm7.
    
    # Let's update the prologue to save alpha/beta to %xmm6/%xmm7.
    
    # Re-evaluating Phase 2 registers:
    # %xmm6 = alpha
    # %xmm7 = beta
    # %ymm0 = D * beta
    # %ymm1 = vSum
    # %ymm5 = C
    # %ymm3 = t broadcast
    # %ymm4 = t * C
    
    # Continue Phase 2:
    vmulpd  %xmm6, %ymm1, %ymm1  # vSum * alpha
    vaddpd  %ymm1, %ymm0, %ymm0  # D*beta + vSum*alpha
    
    # Store D
    # D pointer: %rsi + %r10
    vmovupd %ymm0, (%rsi, %r10)
    
    # Update pointers for next l vector
    addq    $32, %r10       # l_offset += 32
    addq    $32, %rsi       # D ptr += 32
    
    decq    %rdi            # l_vec_count--
    jmp     .Lp2_l_vec_loop

.Lp2_l_vec_done:
    # Handle remainder l (nl % 4)
    movq    %r14, %rdi
    andq    $3, %rdi        # rdi = nl % 4
    
    # %r10 is current l_offset (which is (nl/4 * 4) * 8 = (nl - rem) * 8)
    # %rsi is current D ptr (start of remainder)
    
.Lp2_l_rem_loop:
    testq   %rdi, %rdi
    je      .Lp2_l_rem_done
    
    # Load D[i][l]
    movsd   (%rsi), %xmm0
    vmulpd  %xmm7, %xmm0, %xmm0  # D * beta
    
    # vSum = 0
    xorps   %xmm1, %xmm1
    
    # j loop
    movq    %r12, %rcx      # j = 0
    # Need ptr to tmp[i] again.
    # We lost %rdx (it advanced in j loop).
    # Recalculate tmp[i].
    movq    %r12, %r11
    imulq   %rbx, %r11
    salq    $3, %r11
    leaq    (%r10, %r11), %r11  # %r11 = tmp[i]
    # Wait, %r10 is tmp base.
    
.Lp2_j_rem_loop:
    testq   %rcx, %rcx
    cmpq    %r12, %rcx
    jge     .Lp2_j_rem_done
    
    # Load t
    movsd   (%r11), %xmm2
    addq    $8, %r11
    
    # Load C[j][l]
    # C ptr: C + j*nl*8 + l_offset
    movq    %r14, %rdx
    imulq   %rcx, %rdx
    salq    $3, %rdx
    leaq    (%r9, %rdx, 1, %r10), %rdx
    
    movsd   (%rdx), %xmm1   # NO, xmm1 is vSum.
    # Use %xmm3 for C.
    movsd   (%rdx), %xmm3
    
    # vSum += t * C
    # xmm1 += xmm2 * xmm3
    vmulpd  %xmm2, %xmm3, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    
    incq    %rcx
    jmp     .Lp2_j_rem_loop

.Lp2_j_rem_done:
    # vSum * alpha
    vmulpd  %xmm6, %xmm1, %xmm1
    # D += vSum
    vaddpd  %xmm1, %xmm0, %xmm0
    
    # Store
    movsd   %xmm0, (%rsi)
    
    addq    $8, %rsi
    addq    $8, %r10
    
    decq    %rdi
    jmp     .Lp2_l_rem_loop

.Lp2_l_rem_done:
    # End of l loop for this i.
    
    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lp2_i_loop

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# Corrections needed:
# 1. Save alpha/beta to %xmm6/%xmm7 in prologue.
# 2. In Phase 1, do not clobber %xmm6/%xmm7. (I used %xmm0-5, so ok).
# 3. In Phase 2, use %xmm6/%xmm7 for constants.
# 4. In Phase 2, re-initialize %r10 (l_offset) to 0 at start of each i-loop.
# 5. In Phase 2, correct register usage in j-loop.

# I will rewrite the full file incorporating these fixes.
