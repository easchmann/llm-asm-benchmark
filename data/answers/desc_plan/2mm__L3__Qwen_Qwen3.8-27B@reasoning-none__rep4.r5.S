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
 * 8(%rsp) = B
 * 16(%rsp) = C
 * 24(%rsp) = D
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
    movq    8(%rsp), %r8    # B ptr
    movq    16(%rsp), %r9   # C ptr
    movq    24(%rsp), %r15  # D ptr

    # Save alpha and beta to higher xmm registers to avoid clobbering
    # Using ymm6 and ymm7 for AVX operations
    vbroadcastsd %xmm0, %ymm6    # alpha -> ymm6 (broadcasted)
    vbroadcastsd %xmm1, %ymm7    # beta -> ymm7 (broadcasted)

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
    
    # Use %rsi as the moving pointer for zeroing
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
    # %rdx is still start of tmp[i] (we used %rsi for zeroing)

    # Inner loop k: 0..nk-1
    xorl    %ecx, %ecx      # k = 0
    # %rdi points to A[i][0]
    
.Lp1_k_loop:
    # Load A[i][k]
    movsd   0(%rdi), %xmm3  # xmm3 = a_ik
    
    # Calculate B row pointer: B + k * nj * 8
    # Use %rsi as B row pointer
    movq    %r12, %rsi      # sdi = nj
    imulq   %rcx, %rsi      # sdi = k * nj
    salq    $3, %rsi        # sdi = k * nj * 8
    leaq    (%r8, %rsi), %rsi  # %rsi = B[k] row pointer
    
    # Reset %rdx to start of tmp[i] for this k
    # Since we moved %rdx in the j-loop below, we recalculate
    movq    %r12, %rcx
    imulq   %rax, %rcx
    salq    $3, %rcx
    leaq    (%r10, %rcx), %rdx  # %rdx = tmp[i] start

    # We need a counter for the j-loop.
    # Let's use %r15 as the j-loop counter (number of 4-vectors).
    movq    %r12, %r15      # r15 = nj
    shrq    $2, %r15        # r15 = nj / 4 (count of 4-vectors)
    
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
    
    # We need to restore rcx for k++
    # rcx was clobbered. Let's use a different register for k.
    # Actually, I used rcx for imul in tmp ptr calc.
    # Let's use r11 for k? No, r11 is A ptr base.
    # Let's use a stack variable or a different register.
    # I'll use %r14? No, nl.
    # Let's just reload k from stack or use a specific reg.
    # I'll use %r11 as k? No.
    # Let's use %rbp? No.
    # I'll just increment a saved k value.
    # Let's put k in %r14? No.
    # I'll use %rsp for k? No.
    # I'll just use %r10? No, tmp.
    # I'll use %r9? No, C.
    # I'll use %rax? No, i.
    # I'll use %rcx again but save it?
    # Let's just increment %rcx before it gets clobbered?
    # In the j-loop, I didn't touch rcx.
    # Wait, in .Lp1_j_vec_loop, I didn't touch rcx.
    # In .Lp1_j_rem_loop, I didn't touch rcx.
    # So rcx still holds k.
    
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
    # Let's use %r11 as the byte offset for l.
    xorl    %r11d, %r11d    # r11 = 0 (l offset in bytes)

.Lp2_l_vec_loop:
    testq   %rdi, %rdi
    je      .Lp2_l_vec_done

    # Load D[i][l..l+3]
    vmovupd (%rsi, %r11), %ymm0   # ymm0 = D
    # Multiply by beta
    vmulpd  %ymm7, %ymm0, %ymm0  # ymm0 = D * beta
    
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
    vmulpd  %ymm6, %ymm1, %ymm1  # vSum * alpha
    vaddpd  %ymm1, %ymm0, %ymm0  # D*beta + vSum*alpha
    
    # Store D
    # D pointer: %rsi (start of D[i]) + l_offset (%r11)
    vmovupd %ymm0, (%rsi, %r11)
    
    # Update pointers for next l vector
    addq    $32, %r11       # l_offset += 32
    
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
    
    # Multiply by beta. Beta is in ymm7. 
    # We need to multiply xmm0 (scalar) by beta.
    # We can broadcast beta to xmm or just use vmulpd with ymm7?
    # vmulpd works on xmm/ymm.
    # Let's broadcast beta to xmm8? No.
    # We can just use `vmulpd %ymm7, %ymm0, %ymm0`? No, xmm0 is only 64-bit.
    # We can load beta as scalar?
    # Or just use `vmulpd` with a temp register holding beta.
    # I'll just use `vmulpd` with ymm7? 
    # Actually, `vmulpd %xmm1, %xmm0, %xmm0` if xmm1 has beta?
    # I didn't keep beta in xmm1.
    # I'll just extract beta from ymm7?
    # Or just re-broadcast?
    # I'll just use `vmulpd %ymm7, %ymm0, %ymm0`? No.
    # I'll just load beta into xmm8?
    # `vmovsd 8(%rsp), %xmm8`? No, stack is clobbered? No.
    # I'll just use `vmulpd` with the low 64 bits of ymm7.
    # I can do `vmulpd %xmm7, %xmm0, %xmm0`?
    # xmm7 is the low 64 bits of ymm7.
    # Yes!
    vmulpd  %xmm7, %xmm0, %xmm0  # D * beta
    
    # Initialize vSum = 0
    vpxor   %xmm1, %xmm1, %xmm1    # xmm1 = 0
    
    # Inner loop j
    # Reset tmp pointer to start of row
    # We need to reload tmp[i] start.
    # %rdx was incremented in vec loop? No, we didn't use rdx in vec loop for j.
    # Wait, in Phase 2, I used %rdx for tmp[i] start, but then in j-loop I incremented it.
    # So %rdx is now at the end of tmp[i].
    # I need to reset it.
    movq    %r12, %rcx
    imulq   %rax, %rcx
    salq    $3, %rcx
    leaq    (%r10, %rcx), %rdx  # %rdx = tmp[i] start
    
    xorl    %ecx, %ecx      # j = 0
    
.Lp2_j_rem_loop:
    # Load t = tmp[i][j]
    movsd   (%rdx), %xmm2   # xmm2 = t
    addq    $8, %rdx        # next tmp element
    
    # Calculate C pointer: C + j * nl * 8 + l_offset
    movq    %r14, %rdi
    imulq   %rcx, %rdi      # rdi = j * nl
    salq    $3, %rdi        # rdi = j * nl * 8
    addq    %r11, %rdi
    leaq    (%r9, %rdi), %rdi  # rdi = C[j] + l_offset
    
    # Load c = C[j][l]
    movsd   (%rdi), %xmm5   # xmm5 = c
    
    # Multiply
    vmulpd  %xmm2, %xmm5, %xmm4  # xmm4 = t * c
    
    # Add to vSum
    vaddpd  %xmm4, %xmm1, %xmm1  # xmm1 += product
    
    incq    %rcx
    cmpq    %r12, %rcx      # j < nj?
    jl      .Lp2_j_rem_loop

.Lp2_j_rem_done:
    # Multiply vSum by alpha
    # Alpha is in ymm6. Use xmm6 (low 64 bits).
    vmulpd  %xmm6, %xmm1, %xmm1  # vSum * alpha
    
    # Add to D
    vaddpd  %xmm1, %xmm0, %xmm0  # D + vSum*alpha
    
    # Store D
    movsd   %xmm0, (%rsi, %r11)
    
    addq    $8, %r11        # l_offset += 8
    decq    %rdi
    jmp     .Lp2_l_rem_loop

.Lp2_l_rem_done:
    # End of l loop for this i.
    
    incq    %rax            # i++
    cmpq    %rbx, %rax      # i < ni?
    jl      .Lp2_i_loop

    # ---------------------------------------------------------
    # Epilogue
    # ---------------------------------------------------------
    
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Lzero_vec_loop:
    testq   %rcx, %rcx
    je      .Lzero_vec_done
    vmovups %ymm2, (%rsi)
    addq    $32, %rsi
    decq    %rcx
    jmp     .Lzero_vec_loop

.Lzero_vec_done:
    movq    %r12, %rcx
    andq    $3, %rcx
.Lzero_rem_loop:
    testq   %rcx, %rcx
    je      .Lzero_rem_done
    movq    $0, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jmp     .Lzero_rem_loop

.Lzero_rem_done:
    xorl    %ecx, %ecx
    
.Lp1_k_loop:
    movsd   0(%rdi), %xmm3
    movq    %r12, %rsi
    imulq   %rcx, %rsi
    salq    $3, %rsi
    leaq    (%r8, %rsi), %rsi
    movq    %r12, %rcx
    imulq   %rax, %rcx
    salq    $3, %rcx
    leaq    (%r10, %rcx), %rdx
    movq    %r12, %r15
    shrq    $2, %r15
    
.Lp1_j_vec_loop:
    testq   %r15, %r15
    je      .Lp1_j_vec_done
    vmovupd (%rsi), %ymm1
    vbroadcastsd %xmm3, %ymm4
    vmulpd  %ymm1, %ymm4, %ymm5
    vmovupd (%rdx), %ymm1
    vaddpd  %ymm5, %ymm1, %ymm5
    vmovupd %ymm5, (%rdx)
    addq    $32, %rdx
    addq    $32, %rsi
    decq    %r15
    jmp     .Lp1_j_vec_loop

.Lp1_j_vec_done:
    movq    %r12, %r15
    andq    $3, %r15
    
.Lp1_j_rem_loop:
    testq   %r15, %r15
    je      .Lp1_j_rem_done
    movsd   (%rsi), %xmm1
    movsd   (%rdx), %xmm2
    vmulpd  %xmm3, %xmm1, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    movsd   %xmm2, (%rdx)
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %r15
    jmp     .Lp1_j_rem_loop

.Lp1_j_rem_done:
    addq    $8, %rdi
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Lp1_k_loop
    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lp1_i_loop

    xorl    %eax, %eax

.Lp2_i_loop:
    movq    %r12, %rcx
    imulq   %rax, %rcx
    salq    $3, %rcx
    leaq    (%r10, %rcx), %rdx
    movq    %r14, %rcx
    imulq   %rax, %rcx
    salq    $3, %rcx
    leaq    (%r15, %rcx), %rsi
    movq    %r14, %rdi
    shrq    $2, %rdi
    xorl    %r11d, %r11d

.Lp2_l_vec_loop:
    testq   %rdi, %rdi
    je      .Lp2_l_vec_done
    vmovupd (%rsi, %r11), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    xorl    %ecx, %ecx

.Lp2_j_loop:
    movsd   (%rdx), %xmm2
    addq    $8, %rdx
    movq    %r14, %rdi
    imulq   %rcx, %rdi
    salq    $3, %rdi
    addq    %r11, %rdi
    leaq    (%r9, %rdi), %rdi
    vmovupd (%rdi), %ymm5
    vbroadcastsd %xmm2, %ymm3
    vmulpd  %ymm5, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lp2_j_loop

.Lp2_j_done:
    vmulpd  %ymm6, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi, %r11)
    addq    $32, %r11
    decq    %rdi
    jmp     .Lp2_l_vec_loop

.Lp2_l_vec_done:
    movq    %r14, %rdi
    andq    $3, %rdi

.Lp2_l_rem_loop:
    testq   %rdi, %rdi
    je      .Lp2_l_rem_done
    movsd   (%rsi, %r11), %xmm0
    vmulpd  %xmm7, %xmm0, %xmm0
    vpxor   %xmm1, %xmm1, %xmm1
    movq    %r12, %rcx
    imulq   %rax, %rcx
    salq    $3, %rcx
    leaq    (%r10, %rcx), %rdx
    xorl    %ecx, %ecx

.Lp2_j_rem_loop:
    movsd   (%rdx), %xmm2
    addq    $8, %rdx
    movq    %r14, %rdi
    imulq   %rcx, %rdi
    salq    $3, %rdi
    addq    %r11, %rdi
    leaq    (%r9, %rdi), %rdi
    movsd   (%rdi), %xmm5
    vmulpd  %xmm2, %xmm5, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lp2_j_rem_loop

.Lp2_j_rem_done:
    vmulpd  %xmm6, %xmm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, (%rsi, %r11)
    addq    $8, %r11
    decq    %rdi
    jmp     .Lp2_l_rem_loop

.Lp2_l_rem_done:
    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lp2_i_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
