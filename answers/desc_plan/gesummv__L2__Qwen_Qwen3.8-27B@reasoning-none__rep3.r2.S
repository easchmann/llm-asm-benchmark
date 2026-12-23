/* gesummv - x86-64 AVX2 implementation
 * y = alpha * A * x + beta * B * x
 *
 * System V calling convention:
 *   %rdi = n
 *   %xmm0 = alpha
 *   %xmm1 = beta
 *   %rsi = A
 *   %rdx = B
 *   %rcx = tmp
 *   %r8  = x
 *   %r9  = y
 */

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %rbp
    pushq   %rbx

    # Save callee-saved XMM registers (xmm6, xmm7)
    movsd   %xmm6, 8(%rsp)
    movsd   %xmm7, 16(%rsp)

    # Move arguments to callee-saved registers
    movq    %rdi, %r12                # n
    movsd   %xmm0, %xmm6              # alpha
    movsd   %xmm1, %xmm7              # beta
    movq    %rsi, %r11                # A_base
    movq    %rdx, %r10                # B_base
    movq    %rcx, %rbp                # tmp_base
    movq    %r8,  %r15                # x_base
    movq    %r9,  %rbx                # y_base

    # Check if n < 1 (should not happen per spec, but safe)
    cmpq    $1, %r12
    jb      .Lexit

    # Precompute step = n * 8
    movq    %r12, %rax
    leaq    (%rax,%rax*2), %rax       # rax = n * 3
    imulq   $4, %rax                  # rax = n * 12 ... wait, let's just do shift or mul
    # Simpler:
    movq    %r12, %rax
    shlq    $3, %rax                  # rax = n * 8

    movq    $0, %r13                  # i = 0
    # We will maintain pointers to current row start
    # Actually, since we need to reset A_curr and B_curr for each row,
    # and x_curr resets to x_base, we can just use the base pointers
    # and calculate offsets or maintain row pointers.
    # Let's maintain:
    # %r10 = B_curr (pointer to start of current row in B)
    # %r11 = A_curr (pointer to start of current row in A)
    # But we also need the base for next row.
    # Let's use:
    # %r10 = B_base
    # %r11 = A_base
    # and calculate A_curr = A_base + i * step?
    # Multiplication in loop is okay if not too tight, but we can increment.
    # Let's use separate registers for current row pointers.
    # We have: r10 (B_base), r11 (A_base).
    # Let's use r14 for A_curr? No, r14 is used in inner loop for counter.
    # Let's use:
    # %r14 = A_curr
    # %r15 = x_base (constant during inner loop, so we can use r15 directly if we don't clobber it, but we need x_curr)
    # Let's re-map inner loop registers:
    # We need pointers for A_row, B_row, x.
    # We have r10, r11 available if we move bases to other regs?
    # Let's move bases to r10, r11.
    # Use r14 for A_row_ptr?
    # Use r13 for x_row_ptr? (x is same for all rows, so just r15? No, we need to iterate j)
    #
    # Revised Plan for Outer Loop Iteration:
    # 1. Set A_row_ptr = A_base + i*step. Or just increment A_row_ptr by step at end.
    # 2. Set B_row_ptr = B_base + i*step.
    # 3. Set x_ptr = x_base.
    # 4. Inner loop over j.
    #
    # Registers:
    # r12 = n
    # r13 = i (outer counter)
    # r11 = A_base
    # r10 = B_base
    # rbp = tmp_ptr (increments)
    # rbx = y_ptr (increments)
    # r15 = x_base
    #
    # For inner loop, we need:
    # - pointer to current A element
    # - pointer to current B element
    # - pointer to current x element
    # - counter j
    #
    # Let's use:
    # r14 = A_row_ptr
    # rax = B_row_ptr (rax is scratch, ok if we save/restore? No, rax is caller saved, we can use it)
    # Wait, if we use rax for B_row_ptr, we need to be careful not to clobber it before saving?
    # We can use:
    # r14 = A_row_ptr
    # rcx = B_row_ptr (rcx was an argument reg, but we moved B to r10. So rcx is free scratch?
    #          Yes, after moving args, rcx, rsi, rdi, rdx are free scratch for us?
    #          No, rsi, rdi, rdx, rcx are caller-saved but we don't need to preserve them for the caller
    #          because we are in the callee. We can clobber them.
    #          So we can use rcx for B_row_ptr.
    # r8 = x_row_ptr (r8 was x_base, moved to r15. So r8 is free scratch).
    #
    # So:
    # r14 = A_row_ptr
    # rcx = B_row_ptr
    # r8  = x_row_ptr
    # r13 = i (outer)
    # We need a counter for j. Can we use another reg?
    # We have r12 = n.
    # We can use rax for j counter?
    #
    # Let's refine register usage for the whole function:
    # r12 = n
    # r13 = i
    # r11 = A_base
    # r10 = B_base
    # rbp = tmp_ptr
    # rbx = y_ptr
    # r15 = x_base
    #
    # Inner Loop:
    # r14 = A_row_ptr
    # rcx = B_row_ptr
    # r8  = x_row_ptr
    # rax = j_counter
    #
    # XMM:
    # xmm6 = alpha
    # xmm7 = beta
    # ymm0, ymm1 = temp
    # ymm2 = acc_a
    # ymm3 = acc_b
    # xmm4 = scalar_acc_a
    # xmm5 = scalar_acc_b

.Louter:
    cmpq    %r13, %r12
    jae     .Lexit

    # Calculate row pointers
    # A_row_ptr = A_base + i * step
    # B_row_ptr = B_base + i * step
    # Since step is in rax (calculated above as n*8), but we might have clobbered rax?
    # Let's recalculate step or store it.
    # We stored step in rax before, but we are about to use rax for j_counter.
    # Let's calculate offsets using imul.
    # offset = i * n * 8
    movq    %r13, %rax
    imulq   %r12, %rax
    shlq    $3, %rax                  # rax = i * n * 8

    leaq    (%r11,%rax), %r14         # A_row_ptr
    leaq    (%r10,%rax), %rcx         # B_row_ptr
    movq    %r15, %r8                 # x_row_ptr = x_base

    # Initialize accumulators
    vxorpd  %ymm2, %ymm2, %ymm2       # acc_a
    vxorpd  %ymm3, %ymm3, %ymm3       # acc_b
    vxorpd  %xmm4, %xmm4, %xmm4       # scalar_acc_a
    vxorpd  %xmm5, %xmm5, %xmm5       # scalar_acc_b

    movq    %r12, %rax                # j = n

.Linner_vec:
    cmpq    $4, %rax
    jb      .Linner_scalar

    subq    $4, %rax

    # Load x[0..3]
    vmovupd (%r8), %ymm1
    addq    $32, %r8

    # Load A[0..3]
    vmovupd (%r14), %ymm0
    addq    $32, %r14
    vmulpd  %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2

    # Load B[0..3]
    vmovupd (%rcx), %ymm0
    addq    $32, %rcx
    vmulpd  %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3

    jmp     .Linner_vec

.Linner_scalar:
    test    %rax, %rax
    je      .Lfinalize

.Linner_scalar_loop:
    decq    %rax

    # Load x[j]
    movsd   (%r8), %xmm1
    addq    $8, %r8

    # Load A[j]
    movsd   (%r14), %xmm0
    addq    $8, %r14
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4

    # Load B[j]
    movsd   (%rcx), %xmm0
    addq    $8, %rcx
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5

    test    %rax, %rax
    jnz     .Linner_scalar_loop

.Lfinalize:
    # Reduce acc_a (ymm2) to scalar
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vextractf128 $0, %ymm2, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0       # total_a

    # Reduce acc_b (ymm3) to scalar
    vhaddpd %ymm3, %ymm3, %ymm3
    vhaddpd %ymm3, %ymm3, %ymm3
    vextractf128 $0, %ymm3, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1       # total_b

    # tmp[i] = total_a
    movsd   %xmm0, (%rbp)
    addq    $8, %rbp

    # y[i] = alpha * total_a + beta * total_b
    vmulsd  %xmm6, %xmm0, %xmm0       # alpha * total_a
    vmulsd  %xmm7, %xmm1, %xmm1       # beta * total_b
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, (%rbx)
    addq    $8, %rbx

    # Increment outer counter
    addq    $1, %r13
    jmp     .Louter

.Lexit:
    # Restore callee-saved XMM
    movsd   8(%rsp), %xmm6
    movsd   16(%rsp), %xmm7

    # Restore callee-saved GP registers
    popq    %rbx
    popq    %rbp
    popq    %r11
    popq    %r10
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

    .size gesummv, .-gesummv
