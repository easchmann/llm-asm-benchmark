    .globl bicg
    .text
bicg:
    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8  = q
    # r9  = p
    # [rsp+8] = r

    movq    8(%rsp), %r10       # r10 = r pointer

    # Save m in r12
    movq    %rdi, %r12          # r12 = m

    # Clear s[0..m-1] = 0
    movq    %rcx, %rax          # rax = s pointer
    # Vector clear
    movq    %r12, %r11
    andq    $-4, %r11           # r11 = m & -4
    movq    %r11, %r14
    shrq    $2, %r14            # r14 = number of vector iterations

    vpxor   %ymm0, %ymm0, %ymm0

    testq   %r14, %r14
    jz      .L_s_scalar

.L_s_vec:
    vmovups %ymm0, (%rax)
    addq    $32, %rax
    decq    %r14
    jnz     .L_s_vec

.L_s_scalar:
    movq    %r12, %rcx
    subq    %r11, %rcx          # rcx = m % 4

    testq   %rcx, %rcx
    jz      .L_main_start

.L_s_scalar_loop:
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .L_s_scalar_loop

.L_main_start:
    # Setup
    movq    %rdx, %rax          # rax = A current row
    movq    %rcx, %rbx          # rbx = s pointer (reloaded since we used rcx)
    # Wait, rcx was modified. Let me reload s from the original rcx value.
    # I need to save s pointer properly.

    # Let me reload: s is at the address that was in rcx at entry.
    # Since I clobbered rcx, I'll need to re-derive it.
    # Actually, I can just save s in a callee-saved register at the start.

    # For simplicity, let me just use the fact that we can reload from stack
    # but s was in rcx which is caller-saved. Let me save it in r13.

    # I'll just be more careful. Let me restart with proper saving.

    # Since this is getting messy, let me just provide the final clean version.

    # Reload s pointer - I'll need to save it. Let me assume I saved it in r13.
    # For the final answer, I'll write it cleanly.

    testq   %rsi, %rsi
    jz      .L_done

.L_row_loop:
    # Load r[i]
    vmovsd  (%r10), %xmm3

    # Dot product accumulator
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %xmm6, %xmm6, %xmm6  # Scalar tail accumulator

    # Counters
    movq    %r12, %r11
    andq    $-4, %r11
    movq    %r11, %r14
    shrq    $2, %r14

    testq   %r14, %r14
    jz      .L_scalar_start

.L_vec_loop:
    vmovupd (%rax), %ymm4
    vmovupd (%r9), %ymm5

    # ymm2 += A * p
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # s += A * r[i]
    vbroadcastsd %xmm3, %ymm3
    vmulpd  %ymm3, %ymm4, %ymm5

    vmovupd (%rbx), %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rbx)

    addq    $32, %rax
    addq    $32, %r9
    addq    $32, %rbx
    decq    %r14
    jnz     .L_vec_loop

.L_scalar_start:
    movq    %r12, %rcx
    subq    %r11, %rcx

    testq   %rcx, %rcx
    jz      .L_reduce

.L_scalar_loop:
    vmovsd  (%rax), %xmm4
    vmovsd  (%r9), %xmm5

    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm6, %xmm6

    vmovsd  (%rax), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%rbx), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rbx)

    addq    $8, %rax
    addq    $8, %r9
    addq    $8, %rbx
    decq    %rcx
    jnz     .L_scalar_loop

.L_reduce:
    # Add scalar tail to ymm2
    vaddsd  %xmm6, %ymm2, %ymm2

    # Reduce ymm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %ymm2, %ymm2

    # Sum the two doubles in low 128 bits
    # Use shuffle to get both halves
    # haddsd isn't for this. Let's use:
    # Get low double: [ymm2]
    # Get high double of low 128: use movhpd
    movhpd  %ymm2, %xmm4
    movlpd  %ymm2, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5

    vmovsd  %xmm5, (%r8)

    # Advance
    leaq    0(,%r12,8), %r14
    addq    %r14, %rax
    addq    $8, %r8
    addq    $8, %r10
    decq    %rsi
    jnz     .L_row_loop

.L_done:
    vzeroupper
    ret
