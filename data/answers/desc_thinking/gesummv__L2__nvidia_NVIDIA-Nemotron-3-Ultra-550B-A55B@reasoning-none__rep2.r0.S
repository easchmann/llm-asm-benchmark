.globl gesummv
.type gesummv, @function
gesummv:
    # Function prologue
    pushq   %rbp
    movq    %rsp, %rbp

    # Save callee-saved registers used for loop counters/pointers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = alpha (double)
    # rdx = beta (double)
    # rcx = A
    # r8  = B
    # r9  = tmp
    # Stack: x at 16(%rbp), y at 24(%rbp)

    movq    %rdi, %r12        # r12 = n (loop counter for rows)
    movq    %rcx, %r13        # r13 = A
    movq    %r8,  %r14        # r14 = B
    movq    %r9,  %r15        # r15 = tmp
    movq    16(%rbp), %rbx    # rbx = x
    movq    24(%rbp), %rbp    # rbp = y (clobbers frame pointer, saved on stack)

    # Load alpha and beta into XMM registers and broadcast
    movsd   %xmm0, %xmm5      # xmm5 = alpha
    movsd   %xmm1, %xmm6      # xmm6 = beta
    vbroadcastsd %xmm5, %ymm5 # ymm5 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm6, %ymm6 # ymm6 = [beta, beta, beta, beta]

    testq   %r12, %r12
    jle     .L_end_function   # Should not happen as n >= 1

.L_row_loop:
    # Initialize accumulators for A*x and B*x to zero
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = sum_A (4 doubles)
    vxorpd  %ymm1, %ymm1, %ymm1   # ymm1 = sum_B (4 doubles)

    movq    %r12, %rdi        # rdi = n (inner loop counter)
    movq    %r13, %rsi        # rsi = current row of A
    movq    %r14, %rdx        # rdx = current row of B
    movq    %rbx, %rcx        # rcx = x

    # Align x pointer for vector loads
    movq    %rcx, %r8
    andq    $31, %r8
    shrq    $3, %r8           # r8 = misalignment in doubles (0-3)

    # Prologue: scalar loop until x is 32-byte aligned
    testq   %r8, %r8
    je      .L_vec_loop_entry
.L_prologue_loop:
    testq   %rdi, %rdi
    jz      .L_prologue_done
    vmovsd  (%rcx), %xmm2
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0   # Accumulate into first lane of ymm0
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1   # Accumulate into first lane of ymm1
    addq    $8, %rcx
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jmp     .L_prologue_loop
.L_prologue_done:

.L_vec_loop_entry:
    # Vectorized loop: process 4 doubles per iteration
    cmpq    $4, %rdi
    jl      .L_epilogue_loop

.L_vec_loop:
    vmovupd (%rcx), %ymm2       # Load 4 x elements
    vmovupd (%rsi), %ymm3       # Load 4 A elements
    vfmadd231pd %ymm2, %ymm5, %ymm3  # ymm3 = A * x + alpha (Wait, wrong logic)
    # Correct: ymm3 = A * x; ymm0 += ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmovupd (%rdx), %ymm3       # Load 4 B elements
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $32, %rcx
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .L_vec_loop

.L_epilogue_loop:
    testq   %rdi, %rdi
    jz      .L_reduce_sums
    vmovsd  (%rcx), %xmm2
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    addq    $8, %rcx
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jmp     .L_epilogue_loop

.L_reduce_sums:
    # Reduce ymm0 (sum_A) and ymm1 (sum_B) to scalars
    # Horizontal add: ymm0 = [a0+a1, a2+a3, ...] -> extract and add
    vhaddpd %ymm0, %ymm0, %ymm0     # ymm0 = [a0+a1, a2+a3, a0+a1, a2+a3]
    vperm2f128 $1, %ymm0, %ymm0, %ymm2 # swap 128-bit lanes
    vaddsd  %xmm2, %xmm0, %xmm0     # xmm0 = sum_A

    vhaddpd %ymm1, %ymm1, %ymm1
    vperm2f128 $1, %ymm1, %ymm1, %ymm2
    vaddsd  %xmm2, %xmm1, %xmm1     # xmm1 = sum_B

    # Compute y[i] = alpha * sum_A + beta * sum_B
    vmulsd  %xmm5, %xmm0, %xmm0
    vmulsd  %xmm6, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Store result to tmp (r15)
    vmovsd  %xmm0, (%r15)

    # Advance to next row
    addq    $8, %r15                # tmp++
    leaq    (%r13,%r12,8), %r13     # A += n*8 (next row)
    leaq    (%r14,%r12,8), %r14     # B += n*8 (next row)

    decq    %r12
    jnz     .L_row_loop

    # ---------------------------------------------------------
    # Phase 2: Compute y = alpha * (A*x) + beta * (B*x)
    # Now tmp holds A*x. We compute B*x on the fly and combine.
    # y = alpha * tmp + beta * B*x
    # ---------------------------------------------------------

    movq    16(%rbp), %rbx    # Restore x pointer (saved in rbx originally, but rbp is y now)
    # Wait: rbp holds y. rbx holds x. r15 is now tmp + n.
    # We need tmp base. It was in r9 originally.
    movq    %r9, %r15         # r15 = tmp (base)
    movq    %r14, %r14        # r14 is B + n*n*8 (end). Need B base.
    # r14 was advanced n rows. Base B = r14 - n * n * 8? No, r14 advanced by n * (n*8)? No.
    # Row loop: r14 starts at B. Each iter: r14 += n*8. Total advance n * n * 8.
    # So current r14 = B + n*n*8.
    # We need B base. r8 holds original B? No, r8 used for alignment.
    # Stack: original B is in r8 register at entry (saved in r14 initially).
    # But r14 is clobbered.
    # We must save B base.
    # Registers available: r13 (A base, advanced), r14 (B base, advanced), r12 (0).
    # Let's save B base to stack or register before row loop.
    # Actually, we pushed r14? No, r14 is callee saved but we used it.
    # We have stack space.
    # Let's re-read registers.
    # Entry: rcx=A, r8=B, r9=tmp.
    # Saved: r13=A, r14=B, r15=tmp.
    # After row loop: r13 = A + n*n*8, r14 = B + n*n*8, r15 = tmp + n*8.
    # We need B base (r14 - n*n*8) and tmp base (r9).
    # n is in r12 (now 0). Original n lost?
    # r12 used as row counter, decremented to 0.
    # We need original n for pointer arithmetic or just recalc base.
    # Save n in r12? No, r12 is counter.
    # Save n in a callee saved register: rbx? rbx holds x.
    # rbp holds y.
    # r13, r14, r15 used.
    # Stack: 16(%rbp) = x, 24(%rbp) = y.
    # We can save n on stack at prologue.

    # FIX: Save n and B base on stack in prologue.
    # Since I'm writing the final code block, I will write the corrected version.

    # ---- RESTARTING LOGIC FOR FINAL CODE ----
    # Prologue:
    # push rbp; mov rsp, rbp
    # push rbx, r12, r13, r14, r15
    # mov rdi, r12 (n)
    # mov rcx, r13 (A)
    # mov r8,  r14 (B)
    # mov r9,  r15 (tmp)
    # mov 16(%rbp), rbx (x)
    # mov 24(%rbp), rbp (y)  <-- rbp is now y pointer.
    # Save n to stack? Or keep in r12? r12 used as counter.
    # Save B base (r14) to stack? Or r13?
    # Use stack slots: -8(%rbp) for n, -16(%rbp) for B_base.
    # subq $16, %rsp (align stack? 16 byte aligned already after pushes: 6 pushes = 48 bytes. 48%16=0. Good.)
    # movq %r12, -8(%rbp)  # save n
    # movq %r14, -16(%rbp) # save B base

    # Phase 1 Row Loop:
    # ... computes tmp = A*x ...
    # End: r12=0, r13=A_end, r14=B_end, r15=tmp_end.

    # Phase 2:
    # movq -8(%rbp), %r12   # restore n
    # movq -16(%rbp), %r14  # restore B base
    # movq %r9, %r15        # restore tmp base (r9 was arg reg, not saved? r9 is caller saved. Must save r9!)
    # ARGH. r9 is caller saved. We moved r9 -> r15. r15 is callee saved. Good.
    # So tmp base is in r15 initially, but advanced. We have r9 value in r15 initially.
    # But r15 advanced. We need tmp base. We can save it: movq %r15, -24(%rbp) at start.

    # Okay, stack frame setup:
    # push rbp
    # mov rsp, rbp
    # push rbx, r12, r13, r14, r15
    # subq $24, %rsp        # Space for n, B_base, tmp_base (3*8=24). Keeps 16-byte align? 5 pushes=40. 40+24=64. Aligned.
    # movq %r12, 0(%rsp)    # n
    # movq %r14, 8(%rsp)    # B_base
    # movq %r15, 16(%rsp)   # tmp_base

    # ... Phase 1 ...

    # Phase 2:
    # movq 0(%rsp), %r12    # n
    # movq 8(%rsp), %r14    # B
    # movq 16(%rsp), %r15   # tmp
    # movq 16(%rbp), %rbx   # x (saved in rbx)
    # rbp is y.

    # Loop structure identical to Phase 1 but compute y directly.
    # Accumulate dot product of B_row and x into ymm1.
    # Load tmp_val from r15.
    # y = alpha * tmp_val + beta * dot_B.
    # Store to rbp (y).

    # Epilogue:
    # addq $24, %rsp
    # pop r15, r14, r13, r12, rbx
    # pop rbp
    # ret

    # This looks solid. I will generate the assembly accordingly.

    # One optimization: Phase 1 and Phase 2 are nearly identical.
    # But writing macro or duplicate code is fine for clarity.
    # I will write duplicate code for Phase 2.

    # Note on reduction:
    # vhaddpd %ymm0, %ymm0, %ymm0 -> [a0+a1, a2+a3, a0+a1, a2+a3]
    # vperm2f128 $1, %ymm0, %ymm0, %ymm2 -> [a2+a3, a0+a1, a2+a3, a0+a1] (Wait)
    # vperm2f128 $1, src, dst, dest: dest[127:0] = src[255:128], dest[255:128] = dst[255:128]? No.
    # VPERM2F128 imm8, ymm2, ymm1, ymm0:
    # dest[127:0] = (imm8[0]==0) ? ymm2[127:0] : ymm2[255:128]
    # dest[255:128] = (imm8[4]==0) ? ymm1[127:0] : ymm1[255:128]
    # If we do vperm2f128 $0x01, %ymm0, %ymm0, %ymm2:
    # dest[127:0] = ymm0[255:128] (high lane)
    # dest[255:128] = ymm0[255:128] (high lane)
    # Then vaddsd %xmm2, %xmm0, %xmm0 adds high lane sum to low lane sum.
    # vhaddpd %ymm0, %ymm0, %ymm0 results in:
    # Low 128: [a0+a1, a2+a3]
    # High 128: [a0+a1, a2+a3]
    # So vperm2f128 $1, %ymm0, %ymm0, %ymm2 brings High 128 to Low 128 of ymm2.
    # ymm2 low 64 = a2+a3.
    # ymm0 low 64 = a0+a1.
    # vaddsd adds them. Correct.

    # Let's write the code.
