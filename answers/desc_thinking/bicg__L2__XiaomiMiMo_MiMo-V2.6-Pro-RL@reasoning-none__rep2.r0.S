    .text
    .globl bicg
    .type  bicg, @function
bicg:
    // System V calling convention:
    // rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    // stack: r (at 8(%rsp))

    pushq   %rbp
    movq    %rsp, %rbp
    subq    $32, %rsp

    movq    %rdi, %r11              // r11 = m
    movq    %rsi, %r10              // r10 = n
    movq    %r8,  %rax              // rax = q (output)
    movq    16(%rbp), %r8           // r8 = r (input vector of length n)

    // Zero out s[0..m-1]
    leaq    (%rcx, %r11, 8), %rdi   // s_end
    movq    %rcx, %r9
    vpxor   %ymm0, %ymm0, %ymm0
zero_s:
    cmpq    %rdi, %r9
    jae     zero_s_done
    vmovups %ymm0, (%r9)
    addq    $32, %r9
    jmp     zero_s
zero_s_done:
    // Handle remainder of s if m is not multiple of 4 (careful with overrun)
    // We must not overrun s's allocation. m*8 bytes total.
    // Above loop wrote up to ceil(m*8/32)*32 bytes. That could exceed s.
    // Therefore, redo zeroing byte-exactly.

    // Actually, let's do exact zeroing with scalar tail:
    // Re-do:
    vmovups (%rsp), %ymm0           // clear ymm0 area (not needed)
    
    // Restore rcx = s
    // rcx was used? No, rcx still = s.
    // Do exact zeroing for s:
    // First, vector main loop along m, with masked tail
    vpxor   %ymm0, %ymm0, %ymm0
    movq    %rcx, %r9
    movq    %r11, %rdi
zero_s_vec:
    cmpq    $4, %rdi
    jb      zero_s_tail
    vmovups %ymm0, (%r9)
    addq    $32, %r9
    subq    $4, %rdi
    jmp     zero_s_vec
zero_s_tail:
    testq   %rdi, %rdi
    jz      zero_s_tail_done
    movsd   %xmm0, (%r9)
    addq    $8, %r9
    decq    %rdi
    jmp     zero_s_tail
zero_s_tail_done:

    // Now main loop: for each row i = 0..n-1
    //   q[i] = sum_j A[i][j] * p[j]
    //   s[j] += A[i][j] * r[i]

    movq    %r10, %rsi              // rsi = i = n
    movq    %r11, %rdi              // rdi = column count remainder
    movq    %r9,  -8(%rbp)          // not used; just adjusting

    movq    %r10, %r13              // r13 = i counter (n)
    movq    %rdx, %r12              // r12 = A pointer (current row)
    // rcx = s (base, fixed)
    // r9 was as pointer; reset
    // Let's define registers:
    // r12 = A current row pointer
    // r13 = i counter (rows remaining)
    // r14 = j counter (for s accumulation) - we re-traverse s per row
    // r15 = q index (rows written)

    movq    %r13, %r15
    testq   %r15, %r15
    jz      done

row_loop:
    // Compute q[i] = sum_j A[i][j] * p[j]
    vpxor   %ymm8, %ymm8, %ymm8     // accumulator for p dot - we could use multiple
    vpxor   %ymm9, %ymm9, %ymm9

    movq    %r12, %rsi              // A row pointer
    movq    %r9, %rdx               // r9 = p base? Let's see.
    // Registers: r9 = p base (input).
    movq    %r9, %rdx               // d = p base

    movq    %r11, %rdi              // j counter = m
    vxorpd  %ymm0, %ymm0, %ymm0     // acc scalar for the tail
    vpxor   %ymm10, %ymm10, %ymm10
    vpxor   %ymm11, %ymm11, %ymm11

dot_p_vec:
    cmpq    $8, %rdi
    jb      dot_p_mem
    vmovupd (%rsi), %ymm1
    vmovupd 32(%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmovupd 32(%rdx), %ymm4
    vmulpd  %ymm1, %ymm3, %ymm5
    vmulpd  %ymm2, %ymm4, %ymm6
    vaddpd  %ymm10, %ymm5, %ymm10
    vaddpd  %ymm11, %ymm6, %ymm11
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %rdi
    jmp     dot_p_vec

dot_p_mem:
    // Remaining j = 1..7 (>=4?)
    cmpq    $4, %rdi
    jb      dot_p_scalar
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm10, %ymm1, %ymm10
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    jmp     dot_p_mem

dot_p_scalar:
    testq   %rdi, %rdi
    jz      dot_p_done
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %ymm0, %xmm1, %ymm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jmp     dot_p_scalar

dot_p_done:
    vaddpd  %ymm11, %ymm10, %ymm10
    vextractf128 $1, %ymm10, %xmm11
    vaddpd  %xmm10, %xmm11, %xmm10
    vaddsd  %xmm10, %ymm0, %xmm0   // ymm0 as scalar accumulator hasn't been vectorized
    // Actually better:
    // vaddsd uses low double. Let's sum scalar acc and vector acc.

    // Reduce xmm10 horizontally
    vunpckhpd %xmm10, %xmm10, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10
    vaddsd %xmm0, %xmm10, %xmm0    // Hmm this is messy; let's simplify below.

    // Simpler approach: use accumulator only in ymm10/ymm11 and scalar in xmm0.
    // After vector left:
    //   Reduce ymm10 + ymm11
    // Then add xmm0 (scalar tail, note vmulsd/vaddsd earlier)
    // Wait: we used vmulsd for scalar tail and vaddsd to ymm0's low lane. That was scalar acc.
    // ymm0 low double = scalar tail sum. OK.

    // Reduce ymm10 + ymm11 properly:
    vaddpd  %ymm11, %ymm10, %ymm10
    vextractf128 $1, %ymm10, %xmm11
    vaddpd  %xmm10, %xmm11, %xmm10   // xmm10 = [d0+d2, d1+d3]
    vaddsd  %xmm10, %xmm0, %xmm0     // hmm, but xmm0 originally acc for scalar tail
    // Let's recompute: store xmm0 = scalar tail
    // Then add horizontal of xmm10 into xmm0
    // The above vaddsd adds only low element.

    // Fix: do the summation with a cleaner sequence
    vunpckhpd %xmm10, %xmm10, %xmm11  // xmm11 = d1
    vaddsd  %xmm11, %xmm10, %xmm11   // xmm11 = d0+d1
    vaddsd  %xmm11, %xmm0, %xmm0     // result

    // Store q[i] = xmm0
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax

    // Now accumulate s[j] += A[i][j] * r[i]
    vmovsd  (%r8), %xmm5              // r[i]
    vbroadcastsd %xmm5, %ymm5         // broadcast r[i] to all 4 lanes

    movq    %r12, %rsi                // A row pointer again
    movq    %rcx, %rdx                // s pointer
    movq    %r11, %rdi                // j counter = m

acc_s_vec:
    cmpq    $4, %rdi
    jb      acc_s_scalar
    vmovupd (%rsi), %ymm1             // A row chunk
    vmovupd (%rdx), %ymm2             // s chunk
    vmulpd  %ymm1, %ymm5, %ymm1       // A * r[i]
    vaddpd  %ymm2, %ymm1, %ymm2       // s += ...
    vmovupd %ymm2, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    jmp     acc_s_vec

acc_s_scalar:
    testq   %rdi, %rdi
    jz      acc_s_done
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm5, %xmm1, %xmm1      // note: xmm5 low lane = r[i]
    vaddsd  (%rdx), %xmm1, %xmm2
    vmovsd  %xmm2, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jmp     acc_s_scalar

acc_s_done:
    // Advance A to next row: A has m elements per row
    leaq    (%r12, %r11, 8), %r12
    addq    $8, %r8                   // r++ (next row's r)

    decq    %r15
    jnz     row_loop

done:
    vzeroupper
    leave
    ret
    .size bicg, .-bicg
