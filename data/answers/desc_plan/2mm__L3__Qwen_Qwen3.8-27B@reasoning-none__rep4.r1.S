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

    # Save alpha and beta to higher xmm registers to avoid clobbering
    movapd  %xmm0, %xmm6    # alpha -> xmm6
    movapd  %xmm1, %xmm7    # beta -> xmm7

    # ---------------------------------------------------------
    # Phase 1: tmp = A * B
    # tmp[i][j] = sum_k A[i][k] * B[k][j]
    # ---------------------------------------------------------

    # Outer loop i
    xorl    %eax, %eax      # i = 0

.Lp1_i_loop:
    # ptr_A_row = A + i * nk * 8
    movq    %r13, %rcx
    imulq   %rax, %rcx      # rcx = i * nk
    salq    $3, %rcx        # rcx = i * nk * 8
    leaq    (%r11, %rcx), %rdi  # %rdi = A[i]

    # ptr_tmp_row = tmp + i * nj * 8
    movq    %r12, %rcx
    imulq   %rax, %rcx      # rcx = i * nj
    salq    $3, %rcx        # rcx = i * nj * 8
    leaq    (%r10, %rcx), %rdx  # %rdx = tmp[i]

    # Zero out tmp[i][0..nj-1]
    # We use AVX to store zeros.
    vpxor   %ymm2, %ymm2, %ymm2    # ymm2 = 0
    
    # Count of 4-double vectors
    movq    %r12, %rcx
    shrq    $2, %rcx        # rcx = nj / 4
    
    # We need a temporary pointer to advance for zeroing.
    # %rdx is the base of tmp[i]. We will advance a copy or just use %rdx and reset later.
    # Let's use %rdi? No, %rdi is A[i].
    # Let's use %r11? No, A base.
    # Let's use %r14? No, nl.
    # Let's use %rcx as counter and advance %rdx, then restore %rdx.
    # Actually, we can just calculate the start of the remainder later.
    
    # Let's use a separate pointer register for zeroing to not mess up %rdx which we need for the k-loop start?
    # Actually, we can just zero using %rdx, and then reset %rdx to the start of the row for the k-loop.
    # But we need the start of the row. It's in %rdx.
    # So:
    # 1. Save start of tmp[i] in a register? We have %r10 (base), %rax (i).
    # 2. Zero loop.
    # 3. Reset %rdx to tmp[i].
    
    # Let's use %r11 as a temp pointer for zeroing? No, %r11 is A base.
    # Let's use %r15? No, D base.
    # Let's use %rcx for count, and advance %rdx.
    # We will recalculate %rdx after zeroing.
    
    movq    %rdx, %r11      # Temporarily use %r11? No, %r11 is A base. 
    # We have %r10 (tmp base), %r11 (A base), %r8 (B base), %r9 (C base), %r15 (D base).
    # We have %rax (i), %rbx (ni), %r12 (nj), %r13 (nk), %r14 (nl).
    # We have %rcx (count), %rdx (ptr), %rdi (A row ptr).
    # We can use %rsi? It's caller saved and free.
    
    movq    %rdx, %rsi      # %rsi = current zero ptr
    .Lzero_vec_loop:
    testq   %rcx, %rcx
    je      .Lzero_vec_done
    vmovups %ymm2, (%rsi)
    addq    $32, %rsi
    decq    %rcx
    jmp     .Lzero_vec_loop

.Lzero_vec_done:
    # Handle remainder of zeroing (nj % 4)
    movq    %r12, %rcx
    andq    $3, %rcx        # rcx = nj % 4
    .Lzero_rem_loop:
    testq   %rcx, %rcx
    je      .Lzero_rem_done
    movq    $0, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jmp     .Lzero_rem_loop

.Lzero_rem_done:
    # Reset %rdx to start of tmp[i]
    # %rdx was not modified, we used %rsi. So %rdx is still start of tmp[i].
    # Wait, I said "We will reset %rdx". But I used %rsi. So %rdx is safe.
    # Good.

    # Inner loop k: 0..nk-1
    xorl    %ecx, %ecx      # k = 0
    # %rdi points to A[i][0]
    
.Lp1_k_loop:
    # Load A[i][k]
    movsd   0(%rdi), %xmm3  # xmm3 = a_ik
    
    # Calculate B row pointer: B + k * nj * 8
    movq    %r12, %rdi      # reuse %rdi for offset calc? No, %rdi is A ptr.
    # We need to be careful.
    # Let's use %r11 for B row pointer calculation? No, %r11 is A base.
    # Let's use %r15? No, D base.
    # Let's use %rcx? No, k is in %rcx.
    # Let's use %rsi for B row pointer.
    
    movq    %r12, %rsi      # sdi = nj
    imulq   %rcx, %rsi      # sdi = k * nj
    salq    $3, %rsi        # sdi = k * nj * 8
    leaq    (%r8, %rsi), %rsi  # %rsi = B[k] row pointer
    
    # Loop j vectorized
    # We need to iterate j from 0 to nj-1.
    # We will use %rdi as the pointer to current tmp[i][j]? 
    # No, %rdx is start of tmp[i]. Let's use %rdx as the moving pointer for tmp.
    # And %rsi as the moving pointer for B[k].
    # We need a counter for j. Let's use %r11? No, A base.
    # Let's use %r14? No, nl.
    # Let's use %rax? No, i.
    # Let's use %r13? No, nk.
    # We have %rcx (k). We can't clobber it.
    # We can calculate the number of vector steps.
    
    # We need a scratch register for the j-loop counter.
    # Let's use %r11. We can save/restore A base? No, %r11 is A base.
    # Wait, I can just calculate the offsets from base pointers.
    # But it's easier to have moving pointers.
    
    # Let's swap:
    # %rdx: start of tmp[i]. We will use a copy? 
    # Actually, we can just use %rdx and %rsi as moving pointers and reset them for next k.
    # But we need to know how many steps.
    
    # Let's use %r11 as the j-loop counter (number of 4-vectors).
    # But %r11 is A base. 
    # We can save A base to stack? Or use another reg.
    # We have %r15 (D base). We don't need D base in Phase 1 inner loops.
    # So we can use %r15 as scratch.
    
    movq    %r12, %r15      # r15 = nj
    shrq    $2, %r15        # r15 = nj / 4 (count of 4-vectors)
    
    # Reset pointers to start of row for this k
    # %rdx is already start of tmp[i].
    # %rsi is start of B[k].
    
    # We need a pointer for A to advance? 
    # A[i][k] is loaded. We need A[i][k+1] next.
    # We can just calculate A[i][k] offset each time or advance %rdi.
    # Let's advance %rdi.
    # But %rdi is currently A[i][k].
    # So after processing k, we do addq $8, %rdi.
    
    .Lp1_j_vec_loop:
    testq   %r15, %r15
    je      .Lp1_j_vec_done
    
    # Load 4 doubles from B[k][j..j+3]
    vmovupd (%rsi), %ymm1   # ymm1 = B values
    
    # Broadcast a_ik
    vbroadcastsd %xmm3, %ymm4  # ymm4 = a_ik
    
    # Multiply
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
    
    decq    %r15
    jmp     .Lp1_j_vec_loop

.Lp1_j_vec_done:
    # Remainder
    # Calculate remainder count
    # nj % 4
    movq    %r12, %r15
    andq    $3, %r15        # r15 = nj % 4
    
    .Lp1_j_rem_loop:
    testq   %r15, %r15
    je      .Lp1_j_rem_done
    
    # Scalar multiply-add
    # Load B[k][j]
    movsd   (%rsi), %xmm1
    # Load tmp[i][j]
    movsd   (%rdx), %xmm2
    # tmp += a * b
    # xmm2 += xmm3 * xmm1
    vmulpd  %xmm3, %xmm1, %xmm1  # xmm1 = a * b
    vaddpd  %xmm1, %xmm2, %xmm2  # xmm2 = tmp + a*b
    movsd   %xmm2, (%rdx)
    
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %r15
    jmp     .Lp1_j_rem_loop

.Lp1_j_rem_done:
    # End of j loop for this k.
    
    # Update A pointer (next k)
    addq    $8, %rdi        # %rdi = A[i] pointer
    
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
    # ---------------------------------------------------------

    xorl    %eax, %eax      # i = 0

.Lp2_i_loop:
    # ptr_tmp_row = tmp + i * nj * 8
    movq    %r12, %rcx
    imulq   %rax, %rcx
    salq    $3, %rcx
    leaq    (%r10, %rcx), %rdx  # %rdx = tmp[i]

    # ptr_D_row = D + i * nl * 8
    movq    %r14, %rcx
    imulq   %rax, %rcx
    salq    $3, %rcx
    leaq    (%r15, %rcx), %rsi  # %rsi = D[i]

    # Loop l vectorized
    movq    %r14, %rdi      # l count
    shrq    $2, %rdi        # rdi = nl / 4
    
    # We need to track the offset in l for C and D.
    # Let's use %r10 as the byte offset for l? 
    # Or just use %rsi (D ptr) and calculate C ptr from index.
    # Let's use %r11 as the byte offset for l.
    xorl    %r11d, %r11d    # r11 = 0 (l offset in bytes)

.Lp2_l_vec_loop:
    testq   %rdi, %rdi
    je      .Lp2_l_vec_done

    # Load D[i][l..l+3]
    vmovupd (%rsi), %ymm0   # ymm0 = D
    # Multiply by beta
    vmulpd  %xmm7, %ymm0, %ymm0  # ymm0 = D * beta
    
    # Initialize vSum = 0
    vpxor   %ymm1, %ymm1, %ymm1    # ymm1 = 0
    
    # Inner loop j
    xorl    %ecx, %ecx      # j = 0
    # %rdx is tmp[i]
    
.Lp2_j_loop:
    # Load t = tmp[i][j]
    movsd   (%rdx), %xmm2   # xmm2 = t
    addq    $8, %rdx        # next tmp element
    
    # Calculate C pointer: C + j * nl * 8 + l_offset
    # j is %rcx
    # nl is %r14
    movq    %r14, %rdi
    imulq   %rcx, %rdi      # rdi = j * nl
    salq    $3, %rdi        # rdi = j * nl * 8
    # Add l_offset (%r11)
    addq    %r11, %rdi
    # C base is %r9
    leaq    (%r9, %rdi), %rdi  # rdi = C[j] + l_offset
    
    # Load vC
    vmovupd (%rdi), %ymm5   # ymm5 = C[j][l..l+3]
    
    # Broadcast t
    vbroadcastsd %xmm2, %ymm3  # ymm3 = t
    
    # Multiply
    vmulpd  %ymm5, %ymm3, %ymm4  # ymm4 = t * C
    
    # Add to vSum
    vaddpd  %ymm4, %ymm1, %ymm1  # ymm1 (vSum) += product
    
    incq    %rcx
    cmpq    %r12, %rcx      # j < nj?
    jl      .Lp2_j_loop

.Lp2_j_done:
    # End of j loop.
    
    # %ymm1 is vSum.
    # Multiply by alpha
    vmulpd  %xmm6, %ymm1, %ymm1  # vSum * alpha
    vaddpd  %ymm1, %ymm0, %ymm0  # D*beta + vSum*alpha
    
    # Store D
    # D pointer: %rsi (which is D[i] + l_offset? No, %rsi was start of D[i]. We advanced it? No.)
    # Wait, I didn't advance %rsi in the vector loop setup.
    # I used %rsi as start of D[i].
    # But I need to store at D[i] + l_offset.
    # %rsi is D[i].
    # So store at (%rsi, %r11)
    vmovupd %ymm0, (%rsi, %r11)
    
    # Update pointers for next l vector
    addq    $32, %r11       # l_offset += 32
    # %rsi stays as D[i] base? Yes.
    
    decq    %rdi            # l_vec_count--
    jmp     .Lp2_l_vec_loop

.Lp2_l_vec_done:
    # Handle remainder l (nl % 4)
    movq    %r14, %rdi
    andq    $3, %rdi        # rdi = nl % 4
    
    # %r11 is current l_offset (which is (nl/4 * 4) * 8 = (nl - rem) * 8)
    # We need to process remaining rdi elements.
    
.Lp2_l_rem_loop:
    testq   %rdi, %rdi
    je      .Lp2_l_rem_done
    
    # Load D[i][l]
    # D ptr: %rsi + %r11
    movsd   (%rsi, %r11), %xmm0
    vmulpd  %xmm7, %xmm0, %xmm0  # D * beta
    
    # vSum = 0
    vpxor   %xmm1, %xmm1, %xmm1
    
    # j loop
    xorl    %ecx, %cx       # j = 0
    # Need ptr to tmp[i] again.
    # Recalculate tmp[i].
    movq    %r12, %rdx
    imulq   %rax, %rdx
    salq    $3, %rdx
    leaq    (%r10, %rdx), %rdx  # %rdx = tmp[i]
    
.Lp2_j_rem_loop:
    cmpq    %r12, %rcx
    jge     .Lp2_j_rem_done
    
    # Load t
    movsd   (%rdx), %xmm2
    addq    $8, %rdx
    
    # Load C[j][l]
    # C ptr: C + j*nl*8 + l_offset
    movq    %r14, %r15
    imulq   %rcx, %r15
    salq    $3, %r15
    addq    %r11, %r15
    leaq    (%r9, %r15), %r15
    
    movsd   (%r15), %xmm3
    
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
    movsd   %xmm0, (%rsi, %r11)
    
    addq    $8, %r11
    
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
