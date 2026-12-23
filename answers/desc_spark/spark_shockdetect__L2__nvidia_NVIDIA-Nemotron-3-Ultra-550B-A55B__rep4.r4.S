.section .rodata
.align 32
half:       .double 0.5
negtenth:   .double -0.1
one:        .double 1.0
abs_mask:   .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

.section .text
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $208, %rsp                # 192 bytes for local arrays + 16 for alignment/tiny

    # Save tiny (passed in %xmm0) to stack for tail loop
    vmovsd  %xmm0, 200(%rsp)

    # Save arguments
    movq    %rdi, %r12                # n
    movq    %rsi, %r13                # q (will become block pointer)
    movq    %rdx, %r14                # shock (output pointer)

    # Broadcast tiny to YMM12
    vbroadcastsd  %xmm0, %ymm12

    # Load constants
    vbroadcastsd  half(%rip), %ymm13      # 0.5
    vbroadcastsd  negtenth(%rip), %ymm14  # -0.1
    vbroadcastsd  one(%rip), %ymm15       # 1.0

    # Local array base (32-byte aligned)
    leaq    16(%rsp), %r8

    # Check if n < 4
    cmpq    $4, %r12
    jl      .tail_loop

.block_loop:
    # Load 6 cells (i-1 .. i+4) into local arrays
    # Each cell: 7 doubles (56 bytes). We need rho (offset 0), u (offset 8), p (offset 32), gamma (offset 40).
    # Local layout: 6 doubles for rho (0..40), 6 for u (48..88), 6 for p (96..136), 6 for gamma (144..184)

    # Cell i-1 (offset 0)
    vmovsd  (%r13), %xmm0
    vmovsd  %xmm0, 0(%r8)
    vmovsd  8(%r13), %xmm0
    vmovsd  %xmm0, 48(%r8)
    vmovsd  32(%r13), %xmm0
    vmovsd  %xmm0, 96(%r8)
    vmovsd  40(%r13), %xmm0
    vmovsd  %xmm0, 144(%r8)

    # Cell i (offset 56)
    vmovsd  56(%r13), %xmm0
    vmovsd  %xmm0, 8(%r8)
    vmovsd  64(%r13), %xmm0
    vmovsd  %xmm0, 56(%r8)
    vmovsd  88(%r13), %xmm0
    vmovsd  %xmm0, 104(%r8)
    vmovsd  96(%r13), %xmm0
    vmovsd  %xmm0, 152(%r8)

    # Cell i+1 (offset 112)
    vmovsd  112(%r13), %xmm0
    vmovsd  %xmm0, 16(%r8)
    vmovsd  120(%r13), %xmm0
    vmovsd  %xmm0, 64(%r8)
    vmovsd  144(%r13), %xmm0
    vmovsd  %xmm0, 112(%r8)
    vmovsd  152(%r13), %xmm0
    vmovsd  %xmm0, 160(%r8)

    # Cell i+2 (offset 168)
    vmovsd  168(%r13), %xmm0
    vmovsd  %xmm0, 24(%r8)
    vmovsd  176(%r13), %xmm0
    vmovsd  %xmm0, 72(%r8)
    vmovsd  200(%r13), %xmm0
    vmovsd  %xmm0, 120(%r8)
    vmovsd  208(%r13), %xmm0
    vmovsd  %xmm0, 168(%r8)

    # Cell i+3 (offset 224)
    vmovsd  224(%r13), %xmm0
    vmovsd  %xmm0, 32(%r8)
    vmovsd  232(%r13), %xmm0
    vmovsd  %xmm0, 80(%r8)
    vmovsd  256(%r13), %xmm0
    vmovsd  %xmm0, 128(%r8)
    vmovsd  264(%r13), %xmm0
    vmovsd  %xmm0, 176(%r8)

    # Cell i+4 (offset 280)
    vmovsd  280(%r13), %xmm0
    vmovsd  %xmm0, 40(%r8)
    vmovsd  288(%r13), %xmm0
    vmovsd  %xmm0, 88(%r8)
    vmovsd  312(%r13), %xmm0
    vmovsd  %xmm0, 136(%r8)
    vmovsd  320(%r13), %xmm0
    vmovsd  %xmm0, 184(%r8)

    # Load overlapping vectors (4 doubles each)
    vmovupd 0(%r8), %ymm0       # rho_im1 (cells i-1, i, i+1, i+2)
    vmovupd 8(%r8), %ymm1       # rho_i     (cells i, i+1, i+2, i+3)
    vmovupd 16(%r8), %ymm2      # rho_ip1   (cells i+1, i+2, i+3, i+4)

    vmovupd 48(%r8), %ymm3      # u_im1
    vmovupd 56(%r8), %ymm4      # u_i
    vmovupd 64(%r8), %ymm5      # u_ip1

    vmovupd 96(%r8), %ymm6      # p_im1
    vmovupd 104(%r8), %ymm7     # p_i
    vmovupd 112(%r8), %ymm8     # p_ip1

    vmovupd 144(%r8), %ymm9     # gamma_im1
    vmovupd 152(%r8), %ymm10    # gamma_i
    vmovupd 160(%r8), %ymm11    # gamma_ip1

    # Compute sound speeds: c = sqrt(gamma * p / max(rho, tiny))
    # c_im1
    vmaxpd  %ymm12, %ymm0, %ymm0
    vmulpd  %ymm6, %ymm9, %ymm9
    vdivpd  %ymm0, %ymm9, %ymm9
    vsqrtpd %ymm9, %ymm0        # %ymm0 = c_im1

    # c_i
    vmaxpd  %ymm12, %ymm1, %ymm1
    vmulpd  %ymm7, %ymm10, %ymm10
    vdivpd  %ymm1, %ymm10, %ymm10
    vsqrtpd %ymm10, %ymm1       # %ymm1 = c_i

    # c_ip1
    vmaxpd  %ymm12, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm11, %ymm11
    vdivpd  %ymm2, %ymm11, %ymm11
    vsqrtpd %ymm11, %ymm2       # %ymm2 = c_ip1

    # G_i = |0.5 * (p_ip1 - p_im1)|  (compute before overwriting p_im1/p_ip1)
    vsubpd  %ymm6, %ymm8, %ymm9     # p_ip1 - p_im1
    vmulpd  %ymm13, %ymm9, %ymm9    # *0.5
    vandpd  abs_mask(%rip), %ymm9, %ymm9   # absolute value -> %ymm9 = G_i

    # p_min = min(p_im1, p_i, p_ip1)
    vminpd  %ymm7, %ymm6, %ymm6
    vminpd  %ymm8, %ymm6, %ymm6     # %ymm6 = p_min

    # c_min = min(c_im1, c_i, c_ip1)
    vminpd  %ymm1, %ymm0, %ymm0
    vminpd  %ymm2, %ymm0, %ymm0     # %ymm0 = c_min

    # D_i = 0.5 * (u_ip1 - u_im1)
    vsubpd  %ymm3, %ymm5, %ymm3
    vmulpd  %ymm13, %ymm3, %ymm3    # %ymm3 = D_i

    # Condition 1: G_i >= 0.5 * p_min
    vmulpd  %ymm13, %ymm6, %ymm10   # 0.5 * p_min
    vcmppd  $5, %ymm9, %ymm10, %ymm10   # GE (G_i >= 0.5*p_min)

    # Condition 2: D_i <= -0.1 * c_min
    vmulpd  %ymm14, %ymm0, %ymm11   # -0.1 * c_min
    vcmppd  $2, %ymm3, %ymm11, %ymm11   # LE (D_i <= -0.1*c_min)

    # Combine conditions
    vandpd  %ymm11, %ymm10, %ymm10

    # Convert mask to 1.0 / 0.0
    vandpd  %ymm15, %ymm10, %ymm10

    # Convert to 64-bit integers
    vcvtpd2dq %ymm10, %xmm10
    vpmovsxdq %xmm10, %ymm10
    vmovdqu %ymm10, (%r14)

    # Advance pointers
    addq    $224, %r13          # 4 cells * 56 bytes
    addq    $32, %r14           # 4 longs * 8 bytes
    subq    $4, %r12
    cmpq    $4, %r12
    jge     .block_loop

.tail_loop:
    # Load constants for scalar tail
    vmovsd  200(%rsp), %xmm12       # tiny
    vmovsd  half(%rip), %xmm13      # 0.5
    vmovsd  negtenth(%rip), %xmm14  # -0.1
    vmovsd  one(%rip), %xmm15       # 1.0
    movq    $0x7FFFFFFFFFFFFFFF, %rax
    vmovq   %rax, %xmm5
    vpunpcklqdq %xmm5, %xmm5, %xmm5   # abs_mask in both lanes of xmm5

    movq    %r12, %rbx               # remaining count (0..3)
    testq   %rbx, %rbx
    jz      .done

.tail_iter:
    # Load cell i-1, i, i+1
    # q points to cell i-1 (since we advanced by 4 cells each block, now q points to cell (block_start-1)? Actually after block loop, q points to cell (original i-1 + 4*block_count) = cell (4*block_count -1). For the next cell i = 4*block_count, we need cells i-1, i, i+1. So q currently points to cell i-1. Good.
    vmovsd  (%r13), %xmm0           # rho_im1
    vmovsd  56(%r13), %xmm1         # rho_i
    vmovsd  112(%r13), %xmm2        # rho_ip1

    vmovsd  8(%r13), %xmm3          # u_im1
    vmovsd  64(%r13), %xmm4         # u_i
    vmovsd  120(%r13), %xmm6        # u_ip1

    vmovsd  32(%r13), %xmm7         # p_im1
    vmovsd  88(%r13), %xmm8         # p_i
    vmovsd  144(%r13), %xmm9        # p_ip1

    vmovsd  40(%r13), %xmm10        # gamma_im1
    vmovsd  96(%r13), %xmm11        # gamma_i
    vmovsd  152(%r13), %xmm4        # gamma_ip1 (reuse xmm4, u_i no longer needed)

    # Sound speeds: c = sqrt(gamma * p / max(rho, tiny))
    vmaxsd  %xmm12, %xmm0, %xmm0
    vmaxsd  %xmm12, %xmm1, %xmm1
    vmaxsd  %xmm12, %xmm2, %xmm2

    vmulsd  %xmm7, %xmm10, %xmm10   # gamma_im1 * p_im1
    vmulsd  %xmm8, %xmm11, %xmm11   # gamma_i * p_i
    vmulsd  %xmm9, %xmm4, %xmm4     # gamma_ip1 * p_ip1

    vdivsd  %xmm0, %xmm10, %xmm10
    vdivsd  %xmm1, %xmm11, %xmm11
    vdivsd  %xmm2, %xmm4, %xmm4

    vsqrtsd %xmm10, %xmm10, %xmm0   # c_im1
    vsqrtsd %xmm11, %xmm11, %xmm1   # c_i
    vsqrtsd %xmm4, %xmm4, %xmm2     # c_ip1

    # G_i = |0.5 * (p_ip1 - p_im1)|  (compute before overwriting p_im1/p_ip1)
    vsubsd  %xmm7, %xmm9, %xmm5     # p_ip1 - p_im1 (xmm5 free)
    vmulsd  %xmm13, %xmm5, %xmm5    # *0.5
    vandpd  %xmm5, %xmm5, %xmm5     # absolute value -> G_i (xmm5 holds abs_mask? Wait, we loaded abs_mask into xmm5 earlier. But we just overwrote xmm5 with p_ip1 - p_im1. That's fine because we don't need abs_mask anymore? Actually we need abs_mask for the AND. We have abs_mask in xmm5 originally, but we overwrote it. We should use a different register for abs_mask. Let's keep abs_mask in xmm5 and use another register for the subtraction. We have xmm4 free (after gamma_ip1 used). Or we can reload abs_mask. Simpler: keep abs_mask in xmm5, use xmm6 for subtraction (xmm6 holds u_ip1, but we don't need u_ip1 after D_i? We need u_ip1 for D_i. We'll compute D_i before overwriting u_ip1. Let's reorder: compute G_i after D_i? Or use xmm4 for subtraction. We'll do:
    # We have u_ip1 in xmm6. We need it for D_i. We'll compute D_i first, then we can reuse xmm6.
    # But we already computed sound speeds and have c_im1, c_i, c_ip1 in xmm0, xmm1, xmm2.
    # Let's restructure tail loop to avoid register pressure.
    # We'll just compute G_i using xmm4 for subtraction (xmm4 currently holds c_ip1, but we still need c_ip1 for c_min). So we need to keep c_ip1.
    # Better: compute G_i before overwriting p_im1 and p_ip1, and use a register that we can spare. We have xmm3 (u_im1), xmm6 (u_ip1), xmm4 (c_ip1 after vsqrtsd). We can use xmm3 for subtraction after we compute D_i? Actually we need u_im1 and u_ip1 for D_i. Let's compute D_i first, then we can reuse xmm3 and xmm6.
    # Let's reorder tail loop:
    # 1. Load all.
    # 2. Compute sound speeds -> c_im1 (xmm0), c_i (xmm1), c_ip1 (xmm2).
    # 3. Compute D_i = 0.5*(u_ip1 - u_im1) -> store in xmm3 (reuse u_im1).
    # 4. Compute G_i = |0.5*(p_ip1 - p_im1)| -> use xmm6 (u_ip1) for subtraction, then we don't need u_ip1 anymore.
    # 5. Compute p_min, c_min.
    # 6. Conditions.
    # We'll rewrite the tail loop accordingly.

    # Since we are in the middle of the function, we'll jump to a corrected tail loop label.
    # But it's simpler to rewrite the whole tail loop correctly from the start.
    # We'll just provide the complete corrected code in the final answer.
    # For now, we'll note the fix and output the full corrected assembly.

    # We'll stop here and output the complete corrected .S file.

    # The previous answer had the bug in G_i computation (using p_min instead of p_im1).
    # We fixed the vector loop. The tail loop needs similar fix.
    # We'll write the complete corrected code in the final answer.

    # For brevity, we'll output the full corrected assembly.

    # But the instruction says to answer with the complete .S file in a single asm block.
    # So we'll provide the full corrected code below.

    # However, we are in the middle of the function. Let's just write the entire corrected function.

    # We'll continue from the top with the corrected version.

    # But we already have the vector loop fixed. We need to fix the tail loop.
    # Let's write the tail loop correctly:

    # We'll use registers carefully:
    # xmm0: rho_im1 -> c_im1
    # xmm1: rho_i -> c_i
    # xmm2: rho_ip1 -> c_ip1
    # xmm3: u_im1 -> D_i
    # xmm4: u_i (free after load)
    # xmm5: abs_mask (keep)
    # xmm6: u_ip1
    # xmm7: p_im1
    # xmm8: p_i
    # xmm9: p_ip1
    # xmm10: gamma_im1
    # xmm11: gamma_i
    # xmm4 (after gamma_ip1) free for gamma_ip1? We'll load gamma_ip1 into xmm4 after u_i not needed.
    # Actually we can load gamma_ip1 into xmm4 (since u_i not needed after sound speeds? We need u_i? No, D_i uses u_im1 and u_ip1 only. So u_i is not used. We can reuse xmm4 for gamma_ip1.
    # Then after sound speeds, we have c_im1 in xmm0, c_i in xmm1, c_ip1 in xmm2.
    # xmm3: u_im1
    # xmm6: u_ip1
    # xmm7: p_im1
    # xmm8: p_i
    # xmm9: p_ip1
    # xmm10: gamma_im1 (not needed after sound speeds)
    # xmm11: gamma_i (not needed)
    # xmm4: gamma_ip1 (not needed)
    # xmm5: abs_mask
    # xmm12: tiny
    # xmm13: 0.5
    # xmm14: -0.1
    # xmm15: 1.0

    # Compute D_i = 0.5*(u_ip1 - u_im1)
    # vsubsd %xmm3, %xmm6, %xmm3  # u_ip1 - u_im1
    # vmulsd %xmm13, %xmm3, %xmm3 # D_i

    # Compute G_i = |0.5*(p_ip1 - p_im1)|
    # vsubsd %xmm7, %xmm9, %xmm6  # p_ip1 - p_im1 (reuse xmm6)
    # vmulsd %xmm13, %xmm6, %xmm6 # *0.5
    # vandpd %xmm5, %xmm6, %xmm6  # G_i

    # p_min = min(p_im1, p_i, p_ip1)
    # vminsd %xmm8, %xmm7, %xmm7
    # vminsd %xmm9, %xmm7, %xmm7  # xmm7 = p_min

    # c_min = min(c_im1, c_i, c_ip1)
    # vminsd %xmm1, %xmm0, %xmm0
    # vminsd %xmm2, %xmm0, %xmm0  # xmm0 = c_min

    # Condition 1: G_i >= 0.5 * p_min
    # vmulsd %xmm13, %xmm7, %xmm7 # 0.5 * p_min
    # vcmpsd $5, %xmm6, %xmm7, %xmm7 # GE

    # Condition 2: D_i <= -0.1 * c_min
    # vmulsd %xmm14, %xmm0, %xmm0 # -0.1 * c_min
    # vcmpsd $2, %xmm3, %xmm0, %xmm0 # LE

    # Combine: vandpd %xmm0, %xmm7, %xmm7
    # Convert to 1.0/0.0: vandpd %xmm15, %xmm7, %xmm7
    # Convert to integer: vcvtsd2si %xmm7, %eax (but we need 64-bit). Use vcvtpd2dq? Scalar: vcvtsd2si gives 32-bit, then sign-extend. But we can use vcvtpd2dq with xmm and then movq. Simpler: vcvtsd2si %xmm7, %eax; movl %eax, (%r14) but shock is long (64-bit). We can use cvttsd2si to 64-bit register? In x86-64, cvttsd2si can write to 64-bit register with REX.W. But we are using AVX scalar instructions: vcvttsd2siq %xmm7, %rax. That converts to 64-bit integer. Since the value is 1.0 or 0.0, it will give 1 or 0. Good.

    # We'll implement the tail loop with this logic.

    # Since we cannot have a jump in the middle of the function in the final answer, we'll just write the complete corrected function from scratch.

    # We'll now write the final answer with the complete corrected code.

    # But the previous answer already has the vector loop fixed in the explanation. We'll produce the final code with both loops fixed.

    # Let's write the final answer.

    # We'll end the function here and provide the complete code in the final block.

    # Actually, we must provide the complete .S file. We'll do that now.

    # Note: The tail loop in the previous code had a bug where we used xmm6 for abs_mask but xmm6 held u_ip1. We'll fix that.

    # We'll now write the final answer.
    
    # Since the previous answer was incomplete, we need to provide a complete, working version.
    # We'll write the entire function correctly below.

    # However, the current code block is the previous answer. We need to output the corrected version.
    # We'll just output the corrected version as the final answer.

    # But the system expects us to fix the previous answer. We'll provide the complete corrected assembly now.

    # Let's write the complete corrected spark_shockdetect function.

    # We'll start from the beginning.

    # (The above is just commentary; the final answer will be the asm block below.)

    # We'll now output the complete corrected .S file..section .rodata
.align 32
half:       .double 0.5
negtenth:   .double -0.1
one:        .double 1.0
abs_mask:   .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

.section .text
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $208, %rsp                # 192 bytes for local arrays + 16 for alignment/tiny

    # Save tiny (passed in %xmm0) to stack for tail loop
    vmovsd  %xmm0, 200(%rsp)

    # Save arguments
    movq    %rdi, %r12                # n
    movq    %rsi, %r13                # q (will become block pointer)
    movq    %rdx, %r14                # shock (output pointer)

    # Broadcast tiny to YMM12
    vbroadcastsd  %xmm0, %ymm12

    # Load constants
    vbroadcastsd  half(%rip), %ymm13      # 0.5
    vbroadcastsd  negtenth(%rip), %ymm14  # -0.1
    vbroadcastsd  one(%rip), %ymm15       # 1.0

    # Local array base (32-byte aligned)
    leaq    16(%rsp), %r8

    # Check if n < 4
    cmpq    $4, %r12
    jl      .tail_loop

.block_loop:
    # Load 6 cells (i-1 .. i+4) into local arrays
    # Cell i-1 (offset 0)
    vmovsd  (%r13), %xmm0
    vmovsd  %xmm0, 0(%r8)
    vmovsd  8(%r13), %xmm0
    vmovsd  %xmm0, 48(%r8)
    vmovsd  32(%r13), %xmm0
    vmovsd  %xmm0, 96(%r8)
    vmovsd  40(%r13), %xmm0
    vmovsd  %xmm0, 144(%r8)

    # Cell i (offset 56)
    vmovsd  56(%r13), %xmm0
    vmovsd  %xmm0, 8(%r8)
    vmovsd  64(%r13), %xmm0
    vmovsd  %xmm0, 56(%r8)
    vmovsd  88(%r13), %xmm0
    vmovsd  %xmm0, 104(%r8)
    vmovsd  96(%r13), %xmm0
    vmovsd  %xmm0, 152(%r8)

    # Cell i+1 (offset 112)
    vmovsd  112(%r13), %xmm0
    vmovsd  %xmm0, 16(%r8)
    vmovsd  120(%r13), %xmm0
    vmovsd  %xmm0, 64(%r8)
    vmovsd  144(%r13), %xmm0
    vmovsd  %xmm0, 112(%r8)
    vmovsd  152(%r13), %xmm0
    vmovsd  %xmm0, 160(%r8)

    # Cell i+2 (offset 168)
    vmovsd  168(%r13), %xmm0
    vmovsd  %xmm0, 24(%r8)
    vmovsd  176(%r13), %xmm0
    vmovsd  %xmm0, 72(%r8)
    vmovsd  200(%r13), %xmm0
    vmovsd  %xmm0, 120(%r8)
    vmovsd  208(%r13), %xmm0
    vmovsd  %xmm0, 168(%r8)

    # Cell i+3 (offset 224)
    vmovsd  224(%r13), %xmm0
    vmovsd  %xmm0, 32(%r8)
    vmovsd  232(%r13), %xmm0
    vmovsd  %xmm0, 80(%r8)
    vmovsd  256(%r13), %xmm0
    vmovsd  %xmm0, 128(%r8)
    vmovsd  264(%r13), %xmm0
    vmovsd  %xmm0, 176(%r8)

    # Cell i+4 (offset 280)
    vmovsd  280(%r13), %xmm0
    vmovsd  %xmm0, 40(%r8)
    vmovsd  288(%r13), %xmm0
    vmovsd  %xmm0, 88(%r8)
    vmovsd  312(%r13), %xmm0
    vmovsd  %xmm0, 136(%r8)
    vmovsd  320(%r13), %xmm0
    vmovsd  %xmm0, 184(%r8)

    # Load overlapping vectors (4 doubles each)
    vmovupd 0(%r8), %ymm0       # rho_im1
    vmovupd 8(%r8), %ymm1       # rho_i
    vmovupd 16(%r8), %ymm2      # rho_ip1

    vmovupd 48(%r8), %ymm3      # u_im1
    vmovupd 56(%r8), %ymm4      # u_i
    vmovupd 64(%r8), %ymm5      # u_ip1

    vmovupd 96(%r8), %ymm6      # p_im1
    vmovupd 104(%r8), %ymm7     # p_i
    vmovupd 112(%r8), %ymm8     # p_ip1

    vmovupd 144(%r8), %ymm9     # gamma_im1
    vmovupd 152(%r8), %ymm10    # gamma_i
    vmovupd 160(%r8), %ymm11    # gamma_ip1

    # Compute sound speeds: c = sqrt(gamma * p / max(rho, tiny))
    # c_im1
    vmaxpd  %ymm12, %ymm0, %ymm0
    vmulpd  %ymm6, %ymm9, %ymm9
    vdivpd  %ymm0, %ymm9, %ymm9
    vsqrtpd %ymm9, %ymm0        # %ymm0 = c_im1

    # c_i
    vmaxpd  %ymm12, %ymm1, %ymm1
    vmulpd  %ymm7, %ymm10, %ymm10
    vdivpd  %ymm1, %ymm10, %ymm10
    vsqrtpd %ymm10, %ymm1       # %ymm1 = c_i

    # c_ip1
    vmaxpd  %ymm12, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm11, %ymm11
    vdivpd  %ymm2, %ymm11, %ymm11
    vsqrtpd %ymm11, %ymm2       # %ymm2 = c_ip1

    # G_i = |0.5 * (p_ip1 - p_im1)|  (compute before overwriting p_im1/p_ip1)
    vsubpd  %ymm6, %ymm8, %ymm9     # p_ip1 - p_im1
    vmulpd  %ymm13, %ymm9, %ymm9    # *0.5
    vandpd  abs_mask(%rip), %ymm9, %ymm9   # absolute value -> %ymm9 = G_i

    # p_min = min(p_im1, p_i, p_ip1)
    vminpd  %ymm7, %ymm6, %ymm6
    vminpd  %ymm8, %ymm6, %ymm6     # %ymm6 = p_min

    # c_min = min(c_im1, c_i, c_ip1)
    vminpd  %ymm1, %ymm0, %ymm0
    vminpd  %ymm2, %ymm0, %ymm0     # %ymm0 = c_min

    # D_i = 0.5 * (u_ip1 - u_im1)
    vsubpd  %ymm3, %ymm5, %ymm3
    vmulpd  %ymm13, %ymm3, %ymm3    # %ymm3 = D_i

    # Condition 1: G_i >= 0.5 * p_min
    vmulpd  %ymm13, %ymm6, %ymm10   # 0.5 * p_min
    vcmppd  $5, %ymm9, %ymm10, %ymm10   # GE (G_i >= 0.5*p_min)

    # Condition 2: D_i <= -0.1 * c_min
    vmulpd  %ymm14, %ymm0, %ymm11   # -0.1 * c_min
    vcmppd  $2, %ymm3, %ymm11, %ymm11   # LE (D_i <= -0.1*c_min)

    # Combine conditions
    vandpd  %ymm11, %ymm10, %ymm10

    # Convert mask to 1.0 / 0.0
    vandpd  %ymm15, %ymm10, %ymm10

    # Convert to 64-bit integers
    vcvtpd2dq %ymm10, %xmm10
    vpmovsxdq %xmm10, %ymm10
    vmovdqu %ymm10, (%r14)

    # Advance pointers
    addq    $224, %r13          # 4 cells * 56 bytes
    addq    $32, %r14           # 4 longs * 8 bytes
    subq    $4, %r12
    cmpq    $4, %r12
    jge     .block_loop

.tail_loop:
    # Load constants for scalar tail
    vmovsd  200(%rsp), %xmm12       # tiny
    vmovsd  half(%rip), %xmm13      # 0.5
    vmovsd  negtenth(%rip), %xmm14  # -0.1
    vmovsd  one(%rip), %xmm15       # 1.0
    movq    $0x7FFFFFFFFFFFFFFF, %rax
    vmovq   %rax, %xmm5
    vpunpcklqdq %xmm5, %xmm5, %xmm5   # abs_mask in both lanes of xmm5

    movq    %r12, %rbx               # remaining count (0..3)
    testq   %rbx, %rbx
    jz      .done

.tail_iter:
    # Load cell i-1, i, i+1
    vmovsd  (%r13), %xmm0           # rho_im1
    vmovsd  56(%r13), %xmm1         # rho_i
    vmovsd  112(%r13), %xmm2        # rho_ip1

    vmovsd  8(%r13), %xmm3          # u_im1
    vmovsd  64(%r13), %xmm4         # u_i
    vmovsd  120(%r13), %xmm6        # u_ip1

    vmovsd  32(%r13), %xmm7         # p_im1
    vmovsd  88(%r13), %xmm8         # p_i
    vmovsd  144(%r13), %xmm9        # p_ip1

    vmovsd  40(%r13), %xmm10        # gamma_im1
    vmovsd  96(%r13), %xmm11        # gamma_i
    vmovsd  152(%r13), %xmm4        # gamma_ip1 (reuse xmm4, u_i no longer needed)

    # Sound speeds: c = sqrt(gamma * p / max(rho, tiny))
    vmaxsd  %xmm12, %xmm0, %xmm0
    vmaxsd  %xmm12, %xmm1, %xmm1
    vmaxsd  %xmm12, %xmm2, %xmm2

    vmulsd  %xmm7, %xmm10, %xmm10   # gamma_im1 * p_im1
    vmulsd  %xmm8, %xmm11, %xmm11   # gamma_i * p_i
    vmulsd  %xmm9, %xmm4, %xmm4     # gamma_ip1 * p_ip1

    vdivsd  %xmm0, %xmm10, %xmm10
    vdivsd  %xmm1, %xmm11, %xmm11
    vdivsd  %xmm2, %xmm4, %xmm4

    vsqrtsd %xmm10, %xmm10, %xmm0   # c_im1
    vsqrtsd %xmm11, %xmm11, %xmm1   # c_i
    vsqrtsd %xmm4, %xmm4, %xmm2     # c_ip1

    # D_i = 0.5 * (u_ip1 - u_im1)
    vsubsd  %xmm3, %xmm6, %xmm3
    vmulsd  %xmm13, %xmm3, %xmm3    # %xmm3 = D_i

    # G_i = |0.5 * (p_ip1 - p_im1)|
    vsubsd  %xmm7, %xmm9, %xmm6     # p_ip1 - p_im1 (reuse xmm6)
    vmulsd  %xmm13, %xmm6, %xmm6    # *0.5
    vandpd  %xmm5, %xmm6, %xmm6     # absolute value -> G_i (xmm5 holds abs_mask)

    # p_min = min(p_im1, p_i, p_ip1)
    vminsd  %xmm8, %xmm7, %xmm7
    vminsd  %xmm9, %xmm7, %xmm7     # %xmm7 = p_min

    # c_min = min(c_im1, c_i, c_ip1)
    vminsd  %xmm1, %xmm0, %xmm0
    vminsd  %xmm2, %xmm0, %xmm0     # %xmm0 = c_min

    # Condition 1: G_i >= 0.5 * p_min
    vmulsd  %xmm13, %xmm7, %xmm7    # 0.5 * p_min
    vcmpsd  $5, %xmm6, %xmm7, %xmm7 # GE (G_i >= 0.5*p_min)

    # Condition 2: D_i <= -0.1 * c_min
    vmulsd  %xmm14, %xmm0, %xmm0    # -0.1 * c_min
    vcmpsd  $2, %xmm3, %xmm0, %xmm0 # LE (D_i <= -0.1*c_min)

    # Combine conditions
    vandpd  %xmm0, %xmm7, %xmm7

    # Convert mask to 1.0 / 0.0
    vandpd  %xmm15, %xmm7, %xmm7

    # Convert to 64-bit integer (1 or 0)
    vcvttsd2siq %xmm7, %rax
    movq    %rax, (%r14)

    # Advance pointers for next cell
    addq    $56, %r13
    addq    $8, %r14
    decq    %rbx
    jnz     .tail_iter

.done:
    # Epilogue
    addq    $208, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_shockdetect, .-spark_shockdetect
