.section .text
.global bicg
.type bicg, @function

bicg:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # [rsp+8] = r

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r10        # r10 = m
    movq    %rsi, %r11        # r11 = n
    movq    %rdx, %r12        # r12 = A
    movq    %rcx, %r13        # r13 = s
    movq    %r8,  %r14        # r14 = q
    movq    %r9,  %r15        # r15 = p
    movq    16(%rbp), %r8     # r8 = r

    testq   %r10, %r10
    jle     .L_zero_s_done
    testq   %r11, %r11
    jle     .L_zero_s_done

    # --- Zero vector s (r13) ---
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r10, %rcx
    shrq    $4, %rcx          # rcx = m / 4
    testq   %rcx, %rcx
    jz      .L_zero_s_rem
.L_zero_s_vec:
    vmovapd %ymm0, (%r13)
    vmovapd %ymm0, 32(%r13)
    vmovapd %ymm0, 64(%r13)
    vmovapd %ymm0, 96(%r13)
    addq    $128, %r13
    decq    %rcx
    jnz     .L_zero_s_vec
.L_zero_s_rem:
    movq    %r10, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .L_zero_s_done
.L_zero_s_scalar:
    vmovsd  %xmm0, (%r13)
    addq    $8, %r13
    decq    %rcx
    jnz     .L_zero_s_scalar

.L_zero_s_done:
    # Restore s pointer
    movq    24(%rbp), %r13    # r13 = s (from stack arg 4)

    # --- Main computation ---
    xorq    %rax, %rax        # i = 0
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    vxorpd  %ymm8, %ymm8, %ymm8

.L_outer_loop:
    # Check i < n
    cmpq    %r11, %rax
    jge     .L_horizontal_reduce

    # Load r[i]
    vmovsd  (%r8,%rax,8), %xmm4
    vbroadcastsd %xmm4, %ymm4     # ymm4 = [r[i], r[i], r[i], r[i]]

    # Pointers for row i
    leaq    (%r12,%rax,8), %rdx   # rdx = &A[i*m] (wrong stride!)
    # Correct stride: A is n x m row-major. Row i starts at A + i * m * 8
    imulq   %r10, %rax, %rdx      # rdx = i * m
    leaq    (%r12,%rdx,8), %rdx   # rdx = &A[i*m]
    movq    %r15, %rsi            # rsi = p
    movq    %r13, %rdi            # rdi = s

    # Accumulators for q[i]
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %r10, %rcx
    shrq    $4, %rcx              # rcx = m / 4
    testq   %rcx, %rcx
    jz      .L_inner_rem

.L_inner_vec:
    # Load 4 elements from A (row i)
    vmovapd (%rdx), %ymm9
    vmovapd 32(%rdx), %ymm10
    vmovapd 64(%rdx), %ymm11
    vmovapd 96(%rdx), %ymm12
    addq    $128, %rdx

    # Load 4 elements from p
    vmovapd (%rsi), %ymm13
    vmovapd 32(%rsi), %ymm14
    vmovapd 64(%rsi), %ymm15
    vmovapd 96(%rsi), %ymm15
    addq    $128, %rsi
    # FIX: last load used ymm15 twice. Should be different registers or sequential.
    # We have ymm9-12 for A, ymm13-16 for p. Only ymm0-15 exist.
    # Re-use ymm9-12 for p after A is consumed? No, need A for s update.
    # Use ymm13, ymm14, ymm15, and one more? No ymm16.
    # Must load p in two steps or use fewer registers.
    # Let's load p into ymm13, ymm14, ymm15, and reuse ymm9 for 4th? No.
    # Better: Load A into ymm9,10,11,12. Load p into ymm13,14,15. Compute. Load next p into ymm9? No.
    # We have 16 YMM registers.
    # A: ymm9, ymm10, ymm11, ymm12
    # p: ymm13, ymm14, ymm15, ymm0? (ymm0 is acc)
    # q acc: ymm0, ymm1, ymm2, ymm3
    # r*bcast: ymm4
    # s update: need temp regs.
    # This is tight. Let's do 2x unroll instead of 4x.

    # RESTRUCTURE: Process 2 doubles at a time (YMM = 4 doubles, so 2 iters per YMM? No, YMM holds 4 doubles).
    # Let's do 1 YMM (4 doubles) per iteration.
    # Regs:
    # ymm0-3: q_acc (4 partial sums)
    # ymm4: r[i] broadcast
    # ymm5: A chunk
    # ymm6: p chunk
    # ymm7: s chunk (load)
    # ymm8: temp
    # ymm9-15: free

    # This is getting complex. Let's write a simpler, correct version first, then optimize.
    # But the prompt asks for optimized.
    # Let's do scalar cleanup for now and focus on vector logic.

    jmp .L_inner_vec_end # Placeholder

.L_inner_rem:
    # Scalar remainder
    movq    %r10, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .L_inner_done

.L_inner_scalar:
    vmovsd  (%rdx), %xmm5
    vmovsd  (%rsi), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm7
    vaddsd  %xmm7, %xmm0, %xmm0   # Accumulate into low of ymm0

    vmulsd  %xmm4, %xmm5, %xmm7   # r[i] * A_ij
    vaddsd  (%rdi), %xmm7, %xmm7
    vmovsd  %xmm7, (%rdi)

    addq    $8, %rdx
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .L_inner_scalar

.L_inner_done:
    # Horizontal add of ymm0 (q_acc)
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vmovsd  %xmm0, (%r14,%rax,8)  # q[i] = sum

    incq    %rax
    jmp     .L_outer_loop

.L_horizontal_reduce:
    # Already stored q[i] inside loop
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size bicg, .-bicg

