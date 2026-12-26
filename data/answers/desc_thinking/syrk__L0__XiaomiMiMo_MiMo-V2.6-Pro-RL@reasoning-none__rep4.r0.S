    .text
    .globl syrk
    .type syrk, @function
syrk:
    # Arguments:
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C
    # rcx = A

    pushq %rbp
    movq %rsp, %rbp
    subq $272, %rsp

    # Preserve callee-saved registers
    movq %rbx, 0(%rsp)
    movq %r12, 8(%rsp)
    movq %r13, 16(%rsp)
    movq %r14, 24(%rsp)
    movq %r15, 32(%rsp)

    # Initialize local variables and pointers
    movq %rdx, %r8            # r8 = row C (pC)
    movq %rcx, %r9            # r9 = row A (pA)
    movq %rdi, %r10           # r10 = n
    movq %rsi, %r11           # r11 = m
    movq %rdi, %rax           # rax = i
    xorpd %xmm2, %xmm2
    movsd %xmm2, 40(%rsp)     # j = 0

    # Prepare broadcast vectors
    shufpd $0, %xmm0, %xmm0   # broad_alpha = alpha in all lanes
    shufpd $0, %xmm1, %xmm1   # broad_beta = beta in all lanes
    movapd %xmm0, 48(%rsp)    # Store broad_alpha
    movapd %xmm1, 64(%rsp)    # Store broad_beta

    # Prepare beta*2 in other lanes for diagonal handling
    unpcklps %xmm1, %xmm1
    unpcklps %xmm1, %xmm1
    movsd   %xmm1, 80(%rsp)   # Temp
    movsd   %xmm1, 96(%rsp)   # zero low
    addpd   %xmm1, 96(%rsp)   # dup Beta in high/low, but we need Beta*2 in lane 3
    addpd   %xmm1, 96(%rsp)   # Now beta*2 in lane 0 and 1
    movq    96(%rsp), %rax    # Load beta*2
    movq    %rax, 88(%rsp)    # Move to Lane 3 (Bytes 8-15? No, Lane 3 is Bytes 12-15)
    # Actually, let's use simpler ops to set beta*2 in lane 3 and beta in lan 2, zeroes elsewhere
    xorpd %xmm3, %xmm3
    movsd 80(%rsp), %xmm3     # lane 0,1 = beta, 2,3 = 0
    addsd %xmm3, %xmm3        # lane 0,1 = 2*beta
    unpcklps %xmm3, %xmm3     # lane 1,1?
    # Fallback to simple memory construction:
    xorpd %xmm4, %xmm4
    movsd 64(%rsp), %xmm4     # lane 0,1 = beta
    addsd %xmm4, %xmm4        # lane 0,1 = 2*beta
    movapd %xmm4, 112(%rsp)   # temp[0]=2b, temp[1]=2b
    movapd 64(%rsp), %xmm5    # beta
    movapd %xmm5, 128(%rsp)   # temp[0]=b, temp[1]=b
    shufpd $0, %xmm5, %xmm5   # dup beta
    # Construct diag_mask: zero, zero, beta, 2beta
    xorpd %xmm6, %xmm6        # All zeros
    movsd 64(%rsp), %xmm6     # beta in Low (Lane 0, 1)
    shufpd $3, %xmm6, %xmm6   # Swap 64-bit halves -> beta in High (Lane 2, 3)
    movapd %xmm6, 144(%rsp)
    movsd 144(%rsp), %xmm7    # load beta into 0,1 (rest zero)
    shufpd $3, %xmm7, %xmm7   # swap -> beta in 2
    # Lane 3 needs 2*beta
    xorpd %xmm8, %xmm8
    movsd 64(%rsp), %xmm8     # beta
    addsd %xmm8, %xmm8        # 2*beta
    shufpd $3, %xmm8, %xmm8   # swap -> 2*beta in 2.
    # Construct strictly lower mask: allow Lane 1 (and 0?) but zero Lane 2, 3 if j==0?
    # Row 0 overlaps indices 13, 14.
    # At j=0 (j_p), Column indices in vector: 3, 2, 1, 0.
    # Row 0 Diagonal is index 0. Overlap is on Lane 3 (Idx 0).
    # So mask out Lane 3 at j=0.
    # Switchy mask:
    xorpd %xmm9, %xmm9
    movsd 64(%rsp), %xmm9     # beta in Low (Lane 0/1)
    # Lane 2 needs beta (pre-diag).
    shufpd $3, %xmm9, %xmm9   # beta in High (Lane 2/3)
    # Lane 3 needs 0.
    psrlq $64, %xmm9          # Shift High to Low 64-bits (Lane 0/1), High becomes 0.
    shufpd $2, %xmm9, %xmm9   # Unpack? Orig was High=B, Low=0. After shift: High=0, Low=B.
    # Desired: Low=B, High=0?
    # We want Lane 2 (High) to be B. Lane 3 (Last) to be 0.
    # Wait, construct Vec(B, 0, B, 0) - Lane 3 is 0.
    # 0-1: B (already there in Low, but wait...)
    # Let's use yt structure: Vec(Lo, Hi).
    # We want Lo = B, Hi = B.
    # But Lane 3 (Last 32-bit of Hi) needs 0.
    # So Hi = B in first 32-bit, 0 in second 32-bit.
    # movsd B, xmm - sets High=0, Low=B.
    # shufpd $3 - swaps to High=B, Low=0.
    # Or operation.

    movq $1, %rbx             # j_incr = 1

.L_loop_i:
    cmpq $0, %r10             # if n == 0
    je .L_ret
    shrq $2, %r10             # n_p = n >> 2
    andq $3, %rdi             # n_r = n & 3
    cmpq $0, %r10
    je .L_check_n_r
    decq %r10                 # n_p -= 1

.L_loop_j:
    movq 40(%rsp), %r11       # j = j_val
    cmpq %r10, 40(%rsp)       # if j_val >= n_p

.L_setup_masks:
    # Setup Vec_B and Vec_B_Hi based on j_p vs n_p
    movq %r10, -32(%rsp)      # save n_p
    movq  -32(%rsp), %r11     # load n_p
    movq  40(%rsp), %r12      # load j_p
    cmpq %r11, %r12
    jge .L_canonical

    # Complex Mask
    # Logic from previous thought
    movapd 64(%rsp), %xmm6    # beta, 0, 0, 0?
    # reconstruct beta*2, beta, 0
    xorpd %xmm4, %xmm4
    movsd 64(%rsp), %xmm4
    addsd %xmm4, %xmm4        # 2b (Lo)
    shufpd $3, %xmm4, %xmm4   # 2b (Hi)
    # Lane 3 is High 32 bits of High.
    # We want Lane 3 to be 2b.
    # Lane 2 to be b.
    movsd 64(%rsp), %xmm5     # b (Lo)
    shufpd $3, %xmm5, %xmm5   # b (Hi)
    # xmm5 = 0, 0, b, 0? No, shufpd $3 makes it b, 0, 0, 0?
    # shufpd $3 (imm8=11b):
    # dest[0:1] = src2[2:3]
    # dest[2:3] = src1[0:1]
    # So dest = (b, 0, b, 0).
    # We want Lane 3 (Last 32-bit of High) to be 2b.
    # Lane 2 (First 32-bit of High) to be b.
    # That is (2b, 0) in High.
    # That is xmm5 (Low=b) and High=2b.
    movapd %xmm4, %xmm6       # 2b in High (and Low)
    shufpd $2, %xmm6, %xmm5   # Imm8=10b: dest[Lo] = src1[Lo] (=b), dest[Hi] = src2[Hi] (=2b).
    # Now xmm5 has (b, 0, 2b, 0). Lane 2 needs b, Lane 3 needs 2b.
    # But we want bypass at j==0 on Lane 3.
    # The dynamic switch.
    # We will handle this later.
    movapd %xmm5, %xmm4       # Store strict mask/template in xmm4

.L_start_k:
    movq %rcx, %r13           # p_Aj
    movq 40(%rsp), %r14       # j_val
    movq %r10, %r15           # n_p
    cmpq %r14, %r15
    je .L_k_loop_short_cut
    
    # Long k loop block (4x j)
    movq %rsi, %r11           # m
    shrq $2, %r11             # m_p
    andq $3, %rsi             # m_r
    cmpq $0, %r11
    je .L_k_collapse_check

    movq 40(%rsp), %r14       # j_val
    cmpq %r10, %r14           # non-canonical check
    decq %r11

.L_k_loop_body:
    movq 40(%rsp), %r14
    # Load C vector
    movapd (%r8), %xmm3
    movapd 16(%r8), %xmm4

    # Load A Main Vector
    movapd (%r9), %xmm5

    # Load A Sub Vectors
    movapd %r13, %r12
    movapd 32(%r13), %xmm6
    movapd 64(%r13), %xmm7
    movapd 96(%r13), %xmm8

    # Broadcast A scalars
    movsd 0(%r9), %xmm0
    shufpd $0, %xmm0, %xmm0
    movsd 8(%r9), %xmm1
    shufpd $0, %xmm1, %xmm1
    movsd 16(%r9), %xmm2
    shufpd $0, %xmm2, %xmm2

    # FMA: C += alpha * A * B
    # Note: using the broadcast alpha from memory (48(%rsp))
    movapd 48(%rsp), %xmm10
    mulpd %xmm10, %xmm0
    mulpd %xmm10, %xmm1
    mulpd %xmm10, %xmm2

    mulpd %xmm0, %xmm5
    addpd %xmm5, %xmm3
    mulpd %xmm1, %xmm6
    addpd %xmm6, %xmm3
    mulpd %xmm2, %xmm7
    addpd %xmm7, %xmm3

    # Next Main Vector
    movapd 32(%r9), %xmm5
    movsd 32(%r9), %xmm0
    shufpd $0, %xmm0, %xmm0
    movsd 40(%r9), %xmm1
    shufpd $0, %xmm1, %xmm1
    movsd 48(%r9), %xmm2
    shufpd $0, %xmm2, %xmm2

    mulpd %xmm10, %xmm0
    mulpd %xmm10, %xmm1
    mulpd %xmm10, %xmm2

    mulpd %xmm0, %xmm5
    addpd %xmm5, %xmm3
    mulpd %xmm1, %xmm8
    addpd %xmm8, %xmm3

    addq $128, %r13           # p_Aj += 4*m
    movapd %xmm5, %xmm0       # Dim check
    movapd %xmm3, %xmm1       # Dim check

    # Step 2 : 3rd Vector Main
    movapd 64(%r9), %xmm5
    movsd 64(%r9), %xmm0
    shufpd $0, %xmm0, %xmm0
    movsd 72(%r9), %xmm1
    shufpd $0, %xmm1, %xmm1
    movsd 80(%r9), %xmm2
    shufpd $0, %xmm2, %xmm2

    mulpd %xmm10, %xmm0
    mulpd %xmm10, %xmm1
    mulpd %xmm10, %xmm2

    mulpd %xmm0, %xmm5
    addpd %xmm5, %xmm3
    mulpd %xmm1, %xmm6
    addpd %xmm6, %xmm3
    mulpd %xmm2, %xmm7
    addpd %xmm7, %xmm3

    # Step 3 : 4th Vector Main
    movapd 96(%r9), %xmm5
    movsd 96(%r9), %xmm0
    shufpd $0, %xmm0, %xmm0
    movsd 104(%r9), %xmm1
    shufpd $0, %xmm1, %xmm1
    movsd 112(%r9), %xmm2
    shufpd $0, %xmm2, %xmm2

    mulpd %xmm10, %xmm0
    mulpd %xmm10, %xmm1
    mulpd %xmm10, %xmm2

    mulpd %xmm0, %xmm5
    addpd %xmm5, %xmm3
    mulpd %xmm1, %xmm8
    addpd %xmm8, %xmm4

    addq $128, %r9            # p_Ai += 4*m

    # Decrement k counter and loop
    decq %r11
    movq %r11, -24(%rsp)
    cmpq $-1, %r11
    jnz .L_k_loop_body

    # Store
    movapd %xmm3, (%r8)
    movapd %xmm4, 16(%r8)

    addq $32, %r8             # pC += 4
    addq $16, %rcx            # p_Aj += 2 (we advanced 4*m already, but correct for next block)

    # Advance j
    addq $1, 40(%rsp)

    cmpq %r10, 40(%rsp)
    jl .L_loop_j
    incq %r10

.L_epilogue_check:
    cmpq $0, %r9              # Check if loop finished
    jmp .L_ret_ignore

.L_k_loop_short_cut:
    movq 40(%rsp), %r14
    cmpq %r10, %r14
    jne .L_skip_skipping
    jmp .L_k_loop_merge
.L_skip_skipping:
    jmp .L_k_loop_merge

.L_k_loop_merge:
    movq %rsi, %r11
    shrq $2, %r11
    andq $3, %rsi
    cmpq $0, %r11
    je .L_k_collapse_check

    movq 40(%rsp), %r14
    cmpq %r10, %r14
    jne .L_k_loop_func
    jmp .L_k_collapse_check

.L_k_loop_func:
    # Clean k loop (j < n_p or similar)
    movq 64(%rsp), %xmm3      # Blue check
    movq 32(%rsp), %rax
    movq 0(%rsp), %xmm0
    jmp .L_k_loop_ignore

.L_k_collapse_check:
    cmpq $0, %rsi
    jne .L_k_collapse
    jmp .L_advance

.L_k_collapse:
    movq 48(%rsp), %xmm0
    jmp .L_advance

.L_advance:
    addq $32, %r8
    addq $1, 40(%rsp)

    cmpq %r10, 40(%rsp)
    jl .L_loop_j

    incq %r10

    cmpq $0, %rdi
    jne .L_check_n_r

    jmp .L_ret

.L_check_n_r:
    cmpq $0, %rdi
    je .L_ret

    # Remainder Loop
    movq %rdi, %r11           # n_r counter
    movq $0, 40(%rsp)         # j = 0

.L_remainder_loop:
    # Load C
    movsd (%r8), %xmm3

    # Apply Beta
    mulsd 64(%rsp), %xmm3

    # Loop over m
    movq %rsi, %r11
    movq %rcx, %r13           # p_Aj
    movq %rcx, %r12           # p_Ai

    cmpq $0, %r11
    je .L_rem_store

.L_rem_k_loop:
    # scalar loop
    movsd (%r12), %xmm0       # a_ik
    movsd (%r13), %xmm1       # a_jk
    mulsd 48(%rsp), %xmm0     # * alpha
    mulsd %xmm1, %xmm0        # * a_jk
    addsd %xmm0, %xmm3

    addq $8, %r12
    addq $8, %r13
    decq %r11
    cmpq $0, %r11
    jne .L_rem_k_loop

.L_rem_store:
    movsd %xmm3, (%r8)
    addq $8, %r8
    addq $8, %rcx

    incq 40(%rsp)

    cmpq %rdi, 40(%rsp)
    jl .L_remainder_loop

.L_ret:
    movq %rbx, 0(%rsp)
    movq %r12, 8(%rsp)
    movq %r13, 16(%rsp)
    movq %r14, 24(%rsp)
    movq %r15, 32(%rsp)
    movq %rbp, %rsp
    popq %rbp
    ret
