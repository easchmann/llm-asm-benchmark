    .text
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    # void spark_flattening(long n, const double *q, double *flat)
    # rdi = n, rsi = q, rdx = flat

    # Save registers we will clobber
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r8
    pushq %r9
    subq $16, %rsp

    movq %rdi, %r13    # r13 = n
    movq %rsi, %r14    # r14 = q
    movq %rdx, %r15    # r15 = flat

    # Load fabs mask into xmm0 (0x7FFFFFFFFFFFFFFF for both halves)
    # We'll use a trick: load the bits of fabs mask
    # Actually, let's just use the approach of checking sign and negating
    # Or we can use a constant. Let me load it properly.
    
    # For fabs, I'll use:
    #   cmpltsd with 0.0 to get mask, then and/andnp
    # But that's more complex. Let me just use the sign-check approach.
    
    # Actually, the simplest is to use:
    #   fabs via: x ^= (x < 0 ? 0x8000000000000000 : 0)
    # In SSE:
    #   cmpltsd x, x  -> gives -x if x >= 0 (i.e., sign bit cleared) if x < 0
    #   Actually cmpltsd %xmm0, %xmm0 gives 0x7FFFFFFFFFFFFFFF if xmm0 < 0
    #   Wait, cmpltsd compares for less than. If a < b, set to -1.0 (all bits 1)
    #   So: movapd %xmm_val, %xmm_mask
    #        cmpltsd %xmm_zero, %xmm_mask  -> if val < 0, mask = 0x7FFFFFFF...
    #        Hmm, this is getting complex.
    #
    # Let me just use a different approach: compute abs by checking sign bit
    # using a comparison and conditional move.
    #
    # For now, let me define a helper macro-like approach.
    # Since we can't easily do fabs in one instruction without a mask constant,
    # let me load the fabs mask from memory.
    #
    # I'll put the constants in .rodata and load them.

    # Let me restructure: load all needed constants at the start
    # Actually, let me just inline everything and use comparisons for fabs.

    # Define: fabs(x) where x is in a xmm register
    # Approach: 
    #   cmpltsd with zero -> if x < 0, result is 0xFFFFFFFFFFFFFFFF
    #   We can use: 
    #     movapd %xmm_val, %xmm_mask
    #     cmpltsd %xmm_zero, %xmm_mask   # if val < 0, mask = -1 (all bits)
    #     andpd %xmm_mask, %xmm_val      # This gives -val's sign? No...
    #
    # Actually, the standard way:
    #   fabs: 
    #     xorpd with sign bit mask: 0x8000000000000000
    #     But only if negative. 
    #
    # Simplest SSE fabs without a preloaded mask:
    #   Use the fact that we can just use cmpltsd to get a mask
    #   Then: result = (x < 0) ? -x : x
    #   In SSE: 
    #     movapd %xmm_x, %xmm_temp
    #     cmpltsd %xmm_zero, %xmm_temp   # temp = (x < 0) ? all_ones : zero
    #     andnpd %xmm_temp, %xmm_x       # x = ~(temp) & x = if x<0: ~(0xFFFFFFFF)&x = 0... no
    #
    # OK let me just use a memory constant for fabs mask. I'll define it.
    
    # Let me just use the approach: if the value is negative, negate it.
    # cmpltsd %xmm_x, %xmm_x gives all_ones if xmm_x < 0, else zero.
    # Wait, cmpltsd src1, src2: if src1 < src2, result is all_ones.
    # So: cmpltsd %xmm_zero, %xmm_x -> if zero < x, i.e., x > 0, all_ones.
    #     cmpltsd %xmm_x, %xmm_zero -> if x < zero, i.e., x < 0, all_ones.
    
    # So for fabs(x):
    #   movapd %xmm_x, %xmm_sign_mask
    #   cmpltsd %xmm_zero, %xmm_sign_mask  # if x < 0, sign_mask = all_ones
    #   andpd %xmm_sign_mask, %xmm_x       # This ANDs, not what we want
    #
    # Actually, I realize I should just use the sign bit directly.
    # The double format has sign bit at position 63.
    # fabs = x & 0x7FFFFFFFFFFFFFFF
    #
    # Let me load this mask from memory. I'll define it in .rodata.
    
    # For now, let me just use a simpler approach in the loop:
    # Use two's complement negation based on sign.
    # 
    # Actually, you know what, let me just define the constants properly 
    # in .rodata and load them.

    # Let me restart with a clean approach. I'll define all constants 
    # in .rodata and use them.

    # For fabs, I'll use: load the mask 0x7FFFFFFFFFFFFFFF and andpd with it.
    # This works for both elements of a 128-bit register.

    # Let me restructure the whole thing more carefully.

    # Constants needed:
    # L_fabs_mask: 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
    # L_eta: 1e-99
    # L_085: 0.85
    # L_075: 0.75
    # L_010: 0.10
    # L_050: 0.50
    # L_100: 1.0
    # L_000: 0.0
    # L_zero_128: 0.0, 0.0 (for comparisons)

    # Let me use this approach for fabs:
    #   movapd %xmm_val, %xmm_temp
    #   andpd L_fabs_mask(%rip), %xmm_val  # xmm_val = |xmm_val| (for lower double)
    #
    # This should work since we're only using the lower double.

    # OK let me just write the full clean version now.

    # I'll use a loop over i = 0 to n-1
    # For each i, compute f_{i-1}, f_i, f_{i+1} and take min.

    xorq %rbx, %rbx    # rbx = i

    # Check if n > 0
    cmpq $0, %r13
    jle .done

    # Preload some constants into memory-accessible form
    # I'll load them as needed to avoid clobbering too many xmm regs

.loop_start:
    # i = rbx
    # Compute base addresses for q access

    # === Compute f_{i-1} ===
    movq %rbx, %r12
    leaq -1(%r12), %r12   # r12 = i - 1
    leaq 3(%r12), %r8     # r8 = (i-1) + 3 = i + 2
    imulq $56, %r8        # r8 = 56 * (i+2)
    addq %r14, %r8        # r8 = q + 56*(i+2) = base for cell i-1

    # Load values for cell j = i-1
    # Offsets from base:
    # u_{j+1}: +64, u_{j-1}: -48
    # p_{j+1}: +88, p_{j-1}: -24
    # p_{j+2}: +144, p_{j-2}: -80
    # p_j: +32, gamma_j: +40

    movsd 64(%r8), %xmm5     # u_{j+1}
    movsd -48(%r8), %xmm6    # u_{j-1}
    movsd 88(%r8), %xmm7     # p_{j+1}
    movsd -24(%r8), %xmm8    # p_{j-1}
    movsd 144(%r8), %xmm9    # p_{j+2}
    movsd -80(%r8), %xmm10   # p_{j-2}
    movsd 32(%r8), %xmm11    # p_j
    movsd 40(%r8), %xmm12    # gamma_j

    # Delta p_j = |p_{j+1} - p_{j-1}|
    subsd %xmm8, %xmm7
    andpd L_fabs_mask(%rip), %xmm7   # xmm7 = Delta p_j

    # Delta2 p_j = |p_{j+2} - p_{j-2}|
    subsd %xmm10, %xmm9
    andpd L_fabs_mask(%rip), %xmm9   # xmm9 = Delta2 p_j

    # Save Delta p_j
    movapd %xmm7, %xmm13

    # max(eta, Delta2 p_j)
    movsd L_eta(%rip), %xmm0
    maxsd %xmm9, %xmm0    # xmm0 = max(eta, Delta2 p_j)

    # b_j = Delta p_j / max_val
    movapd %xmm13, %xmm14
    divsd %xmm0, %xmm14   # xmm14 = b_j

    # Z_j = Delta p_j / (gamma_j * p_j)
    mulpd %xmm12, %xmm11  # xmm11 = gamma_j * p_j
    movapd %xmm13, %xmm15
    divsd %xmm11, %xmm15  # xmm15 = Z_j

    # a_j = max(0, min(1, (0.85 - b_j) / 0.10))
    movsd L_085(%rip), %xmm0
    subsd %xmm14, %xmm0    # xmm0 = 0.85 - b_j
    movsd L_010(%rip), %xmm1
    divsd %xmm1, %xmm0    # xmm0 = (0.85 - b_j) / 0.10
    movsd L_100(%rip), %xmm1
    minsd %xmm0, %xmm1    # xmm1 = min(1, (0.85-b_j)/0.10)
    movsd L_000(%rip), %xmm2
    maxsd %xmm1, %xmm2    # xmm2 = a_j

    # f_j: check u_{j+1} < u_{j-1}
    cmpltsd %xmm6, %xmm5   # if u_{j+1} < u_{j-1}, all bits 1
    movmskpd %xmm5, %eax
    andl $1, %eax
    jz .f_j_is_one_1

    # f_j = max(a_j, min(1, (0.75 - Z_j) / 0.50))
    movsd L_075(%rip), %xmm3
    subsd %xmm15, %xmm3    # xmm3 = 0.75 - Z_j
    movsd L_050(%rip), %xmm4
    divsd %xmm4, %xmm3    # xmm3 = (0.75 - Z_j) / 0.50
    movsd L_100(%rip), %xmm4
    minsd %xmm3, %xmm4    # xmm4 = min(1, (0.75-Z_j)/0.50)
    maxsd %xmm4, %xmm2    # xmm2 = max(a_j, min(1, ...)) = f_j
    jmp .f_j_done_1

.f_j_is_one_1:
    movsd L_100(%rip), %xmm2   # f_j = 1

.f_j_done_1:
    movsd %xmm2, -8(%rbp)    # store f_{i-1}

    # === Compute f_i ===
    movq %rbx, %r12
    leaq 3(%r12), %r8     # r8 = i + 3
    imulq $56, %r8        # r8 = 56 * (i+3)
    addq %r14, %r8        # r8 = q + 56*(i+3) = base for cell i

    movsd 64(%r8), %xmm5     # u_{j+1}
    movsd -48(%r8), %xmm6    # u_{j-1}
    movsd 88(%r8), %xmm7     # p_{j+1}
    movsd -24(%r8), %xmm8    # p_{j-1}
    movsd 144(%r8), %xmm9    # p_{j+2}
    movsd -80(%r8), %xmm10   # p_{j-2}
    movsd 32(%r8), %xmm11    # p_j
    movsd 40(%r8), %xmm12    # gamma_j

    subsd %xmm8, %xmm7
    andpd L_fabs_mask(%rip), %xmm7   # xmm7 = Delta p_j
    movapd %xmm7, %xmm13

    subsd %xmm10, %xmm9
    andpd L_fabs_mask(%rip), %xmm9   # xmm9 = Delta2 p_j

    movsd L_eta(%rip), %xmm0
    maxsd %xmm9, %xmm0

    movapd %xmm13, %xmm14
    divsd %xmm0, %xmm14   # b_j

    mulpd %xmm12, %xmm11  # gamma_j * p_j
    movapd %xmm13, %xmm15
    divsd %xmm11, %xmm15  # Z_j

    movsd L_085(%rip), %xmm0
    subsd %xmm14, %xmm0
    movsd L_010(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd L_100(%rip), %xmm1
    minsd %xmm0, %xmm1
    movsd L_000(%rip), %xmm2
    maxsd %xmm1, %xmm2    # a_j

    cmpltsd %xmm6, %xmm5
    movmskpd %xmm5, %eax
    andl $1, %eax
    jz .f_j_is_one_2

    movsd L_075(%rip), %xmm3
    subsd %xmm15, %xmm3
    movsd L_050(%rip), %xmm4
    divsd %xmm4, %xmm3
    movsd L_100(%rip), %xmm4
    minsd %xmm3, %xmm4
    maxsd %xmm4, %xmm2    # f_j
    jmp .f_j_done_2

.f_j_is_one_2:
    movsd L_100(%rip), %xmm2

.f_j_done_2:
    movsd %xmm2, -16(%rbp)   # store f_i

    # === Compute f_{i+1} ===
    movq %rbx, %r12
    leaq 1(%r12), %r12   # r12 = i + 1
    leaq 3(%r12), %r8     # r8 = (i+1) + 3 = i + 4
    imulq $56, %r8        # r8 = 56 * (i+4)
    addq %r14, %r8        # r8 = q + 56*(i+4) = base for cell i+1

    movsd 64(%r8), %xmm5     # u_{j+1}
    movsd -48(%r8), %xmm6    # u_{j-1}
    movsd 88(%r8), %xmm7     # p_{j+1}
    movsd -24(%r8), %xmm8    # p_{j-1}
    movsd 144(%r8), %xmm9    # p_{j+2}
    movsd -80(%r8), %xmm10   # p_{j-2}
    movsd 32(%r8), %xmm11    # p_j
    movsd 40(%r8), %xmm12    # gamma_j

    subsd %xmm8, %xmm7
    andpd L_fabs_mask(%rip), %xmm7   # Delta p_j
    movapd %xmm7, %xmm13

    subsd %xmm10, %xmm9
    andpd L_fabs_mask(%rip), %xmm9   # Delta2 p_j

    movsd L_eta(%rip), %xmm0
    maxsd %xmm9, %xmm0

    movapd %xmm13, %xmm14
    divsd %xmm0, %xmm14   # b_j

    mulpd %xmm12, %xmm11  # gamma_j * p_j
    movapd %xmm13, %xmm15
    divsd %xmm11, %xmm15  # Z_j

    movsd L_085(%rip), %xmm0
    subsd %xmm14, %xmm0
    movsd L_010(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd L_100(%rip), %xmm1
    minsd %xmm0, %xmm1
    movsd L_000(%rip), %xmm2
    maxsd %xmm1, %xmm2    # a_j

    cmpltsd %xmm6, %xmm5
    movmskpd %xmm5, %eax
    andl $1, %eax
    jz .f_j_is_one_3

    movsd L_075(%rip), %xmm3
    subsd %xmm15, %xmm3
    movsd L_050(%rip), %xmm4
    divsd %xmm4, %xmm3
    movsd L_100(%rip), %xmm4
    minsd %xmm3, %xmm4
    maxsd %xmm4, %xmm2    # f_j
    jmp .f_j_done_3

.f_j_is_one_3:
    movsd L_100(%rip), %xmm2

.f_j_done_3:
    movsd %xmm2, -24(%rbp)   # store f_{i+1}

    # flat[i] = min(f_{i-1}, f_i, f_{i+1})
    movsd -8(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    minsd %xmm1, %xmm0    # min(f_{i-1}, f_i)
    movsd -24(%rbp), %xmm1
    minsd %xmm1, %xmm0    # min(min(f_{i-1}, f_i), f_{i+1})

    # Store to flat[i]
    movq %rbx, %rax
    leaq 8(%rax), %rax
    movsd %xmm0, 0(%r15, %rax)

    # Next iteration
    addq $1, %rbx
    cmpq %r13, %rbx
    jl .loop_start

.done:
    addq $16, %rsp
    popq %r9
    popq %r8
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
    .align 8
L_fabs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
L_eta:
    .double 1e-99
L_085:
    .double 0.85
L_075:
    .double 0.75
L_010:
    .double 0.10
L_050:
    .double 0.50
L_100:
    .double 1.0
L_000:
    .double 0.0

    .section .text
    .size spark_flattening, .-spark_flattening
