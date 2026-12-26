    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Shadow space for arguments (64 bytes) + some alignment
    subq    $64, %rsp

    # Load arguments
    movq    %rdi, %r12          # r12 = n
    # alpha is in %rsi, beta in %rdx
    movsd   %rsi, %xmm13        # xmm13 = alpha
    movsd   %rdx, %xmm14        # xmm14 = beta
    movq    %rcx, %r13          # r13 = A pointer
    movq    %r8,  %r14          # r14 = B pointer
    movq    %r9,  %r15          # r15 = tmp pointer
    # x and y are on stack
    # At entry, %rsp points to shadow space start after push/sub
    # Original stack layout:
    # rbp (saved)
    # rbx (saved)
    # r12 (saved)
    # r13 (saved)
    # r14 (saved)
    # r15 (saved)
    # shadow space (64 bytes)
    # Original stack pointer (from caller)
    # args: n(rdi), alpha(rsi), beta(rdx), A(rcx), B(r8), tmp(r9), x(rsp+0), y(rsp+8)
    # Wait, System V:
    # rdi, rsi, rdx, rcx, r8, r9 are registers.
    # 7th arg (x) is at original %rsp
    # 8th arg (y) is at original %rsp + 8
    # We did: push rbp, push rbx, push r12, push r13, push r14, push r15, sub 64
    # So current %rsp = original %rsp - 6*8 - 64 = original %rsp - 112
    # original %rsp = current %rsp + 112
    # x is at original %rsp -> current %rsp + 112
    # y is at original %rsp + 8 -> current %rsp + 120
    
    # Let's re-verify stack layout.
    # Entry: %rsp points to 7th arg.
    # push rbp: %rsp -= 8. [rbp]
    # mov rbp, rsp
    # push rbx: %rsp -= 8. [rbx, rbp]
    # push r12: %rsp -= 8. [r12, rbx, rbp]
    # push r13: %rsp -= 8. [r13, r12, rbx, rbp]
    # push r14: %rsp -= 8. [r14, r13, r12, rbx, rbp]
    # push r15: %rsp -= 8. [r15, r14, r13, r12, rbx, rbp]
    # sub 64:   %rsp -= 64. [shadow, ..., shadow, r15, ...]
    
    # Original %rsp is at: current %rsp + 64 + 48 (6 pushes) = current %rsp + 112.
    # 7th arg (x) was at original %rsp. So x is at (%rsp + 112).
    # 8th arg (y) was at original %rsp + 8. So y is at (%rsp + 120).
    
    movq    112(%rsp), %r10     # r10 = x pointer
    movq    120(%rsp), %r11     # r11 = y pointer

    # Outer loop: i from 0 to n-1
    # We will use %rax as outer loop counter (i)
    # A_row = A + i*n*8
    # B_row = B + i*n*8
    # tmp_i = tmp + i*8
    # y_i = y + i*8
    
    # We can precompute row pointers.
    # i starts at 0.
    # A_row = A + 0 = A
    # B_row = B + 0 = B
    
    # For each i:
    #   init acc_tmp = 0, acc_y = 0
    #   j from 0 to n-1:
    #     acc_tmp += A_row[j] * x[j]
    #     acc_y += B_row[j] * x[j]
    #   y[i] = alpha * acc_tmp + beta * acc_y
    #   y[i] stored.
    
    # We will iterate i from 0 to n-1.
    # Pointers to rows:
    #   A_row_ptr = r13 + i*n*8
    #   B_row_ptr = r14 + i*n*8
    # We can maintain pointers to A_row and B_row and increment by n*8 each outer iteration.
    
    # Let %r8 = A_row_ptr (initially r13)
    # Let %r9 = B_row_ptr (initially r14)
    # But we used r8 and r9 for args. We can reuse them now.
    # r13 = A base, r14 = B base.
    
    movq    $0, %rax            # rax = i
    # Check if n == 0? Problem says n >= 1.
    # But just in case, if n==0 return.
    cmpq    $0, %r12
    jle     .L_done

    # r8 = A + i*n*8
    # r9 = B + i*n*8
    # Initially i=0, so r8 = r13, r9 = r14
    
    # We need to compute n*8 for increment.
    # Let %r12 = n.
    # We can compute n_bytes = n*8.
    # But n is long. n*8 might overflow 32-bit.
    # We will use: imulq $8, %r12, %r11? No, r11 is y ptr.
    # Let's use %rcx for n_bytes.
    
.L_outer_loop:
    # Setup for this i
    # A_row_ptr = r13 + i*n*8
    # We can just compute it each time or maintain.
    # Since n*8 is constant, let's compute it once.
    
    # Actually, let's just compute row pointers from scratch or maintain.
    # Maintaining is faster.
    # Initially:
    #   r8 = r13
    #   r9 = r14
    # After processing row i:
    #   r8 += n*8
    #   r9 += n*8
    
    # But we need n*8.
    # Let's compute n_bytes = n * 8 in %rcx once.
    
    # Wait, I already used r13, r14, r15, r10, r11.
    # Let's use %rcx for A_row_ptr and %r8 for B_row_ptr?
    # r8 was B base.
    # Let's use:
    # %r8 = A_row_ptr
    # %rcx = B_row_ptr
    
    # Initialize r8 and rcx for i=0
    # But we are in a loop.
    # Let's restructure.
    
    # Move to top of function to compute n_bytes.
    
    # I will rewrite the start.

    # This is getting messy. Let me restart the register allocation in my head.
    
    # Args:
    # rdi = n
    # rsi = alpha
    # rdx = beta
    # rcx = A
    # r8  = B
    # r9  = tmp
    # stack = x, y
    
    # Save: rbp, rbx, r12, r13, r14, r15
    # Load x, y from stack.
    # r12 = n
    # xmm13 = alpha
    # xmm14 = beta
    # r13 = A
    # r14 = B
    # r15 = tmp
    # r10 = x
    # r11 = y
    
    # Compute n_bytes = n * 8
    # Use %rax for n_bytes? No, %rax is often clobbered.
    # Let's use %rbx for n_bytes. But %rbx is saved.
    # We can use %rbx for n_bytes.
    
    # Outer loop counter: %r15? No, r15 is tmp.
    # Let's use %r12 for i? No, r12 is n.
    # Let's use %rax for i.
    
    # Row pointers:
    # %r13 initially holds A. We will use %r13 as A_row_ptr and update it.
    # But we also need the base A? No, we only go forward.
    # Similarly for B.
    
    # So:
    # r13 = A_row_ptr
    # r14 = B_row_ptr
    # r15 = tmp (base, we index into it)
    # r10 = x (base, we index into it)
    # r11 = y (base, we index into it)
    
    # Inner loop pointers:
    # We need pointers to current A_row[j], B_row[j], x[j].
    # Let %r8 = A_cur, %rcx = B_cur, %r9 = x_cur.
    # But r8, rcx, r9 are volatile.
    
    # Let's use:
    # %r8 = A_cur
    # %rcx = B_cur
    # %r9 = x_cur
    
    # Accumulators:
    # %xmm0 = acc_tmp
    # %xmm1 = acc_y
    
    # Count:
    # %r12 = n (fixed)
    # %rax = j (inner loop counter)
    
    # Outer loop:
    # %rbx = i (outer loop counter)
    # But we need n_bytes for updating r13, r14.
    # Let's store n_bytes in %r15? No, r15 is tmp.
    # Let's store n_bytes in %rcx? No, rcx is B_cur.
    # Let's store n_bytes in %r8? No, r8 is A_cur.
    
    # Okay, we need one more register for n_bytes or compute on the fly.
    # imulq $8, %r12, %rax? Clobbers rax (i/j counter).
    # We can compute n_bytes once and store in a callee-saved register.
    # We have rbx, r12, r13, r14, r15 saved.
    # r12 = n.
    # Let's use %rbx for n_bytes.
    
    # Revised register plan:
    # %rbx: n_bytes = n * 8
    # %r12: n
    # %r13: A_row_ptr (starts at A, increments by n_bytes)
    # %r14: B_row_ptr (starts at B, increments by n_bytes)
    # %r15: tmp (base)
    # %r10: x (base)
    # %r11: y (base)
    # %rax: i (outer loop)
    # %r8: A_cur
    # %rcx: B_cur
    # %r9: x_cur
    # %xmm0: acc_tmp
    # %xmm1: acc_y
    # %xmm13: alpha
    # %xmm14: beta
    
    # This looks workable.

    # Let's fix the code start.
    
    # I already wrote some code. Let me discard and write clean.
    
    # Since I cannot easily edit the previous block, I will write the complete correct file now.

    # --- Correct Implementation ---
    
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp            # Shadow space + alignment
    
    # Load args
    movq    %rdi, %r12           # r12 = n
    movsd   %rsi, %xmm13         # xmm13 = alpha
    movsd   %rdx, %xmm14         # xmm14 = beta
    movq    %rcx, %r13           # r13 = A
    movq    %r8,  %r14           # r14 = B
    movq    %r9,  %r15           # r15 = tmp
    
    # Load x, y from stack
    # Original rsp = current rsp + 64 + 48 = current rsp + 112
    movq    112(%rsp), %r10      # r10 = x
    movq    120(%rsp), %r11      # r11 = y
    
    # Compute n_bytes = n * 8
    imulq   $8, %r12, %rbx       # rbx = n_bytes
    
    # Outer loop
    # i from 0 to n-1
    # r13 = A + i*n*8
    # r14 = B + i*n*8
    
    # Initialize i = 0
    movq    $0, %rax             # rax = i
    
    # r13 = A
    # r14 = B
    # (They are already A and B for i=0)
    
.L_outer:
    # Setup inner loop pointers
    movq    %r13, %r8            # r8 = A_cur
    movq    %r14, %rcx           # rcx = B_cur
    movq    %r10, %r9            # r9 = x_cur
    
    # Initialize accumulators
    xorpd   %xmm0, %xmm0         # acc_tmp = 0
    xorpd   %xmm1, %xmm1         # acc_y = 0
    
    # Inner loop count
    movq    %r12, %rax           # rax = j (count)
    # Wait, I used rax for i.
    # Let's use %r15 for i? No, r15 is tmp.
    # Let's use %r12 for i? No, r12 is n.
    # Let's use %rbp for i? rbp is frame pointer.
    # Let's just use %rax for i and %r15 for j?
    # No, r15 is tmp base.
    
    # I need to be careful with register reuse.
    # Let's use:
    # %rax = i (outer)
    # %r15 = tmp base
    # For inner loop, I can use %r15 as j? No.
    # Let's use %rax for outer i, and reload n for inner count.
    # Or use a separate register for j.
    # I have %r8, %rcx, %r9 for pointers.
    # I have %rax for i.
    # I can use %r15 for j? No.
    # Let's use %r11? No, r11 is y.
    # Let's use %r14? No, r14 is B_row.
    
    # Okay, let's use %rax for outer loop, and inside, use %r12 for inner count?
    # r12 is n. I can copy n to %rax for inner loop?
    # If I use %rax for inner loop, I lose i.
    # I need to save i or compute it differently.
    
    # Let's use:
    # %rbx = n_bytes
    # %r12 = n
    # %r13 = A_row_ptr
    # %r14 = B_row_ptr
    # %r15 = tmp
    # %r10 = x
    # %r11 = y
    # %rax = outer i
    # %r8 = A_cur
    # %rcx = B_cur
    # %r9 = x_cur
    # %xmm0 = acc_tmp
    # %xmm1 = acc_y
    # %xmm13 = alpha
    # %xmm14 = beta
    
    # For inner loop count, I can use %r15? No.
    # I can use %rax for inner loop if I save i in a stack slot or another register.
    # Let's save i in %rbx? No, rbx is n_bytes.
    # Let's use %r15 as inner loop counter? No, r15 is tmp.
    
    # How about this:
    # Don't use a counter for outer loop. Use a pointer to tmp and y.
    # tmp_ptr = tmp + i*8
    # y_ptr = y + i*8
    # Initialize tmp_ptr = tmp, y_ptr = y.
    # Increment by 8 each outer iteration.
    # Loop until tmp_ptr == tmp + n*8.
    
    # Let %r15 = tmp_ptr
    # Let %r11 = y_ptr
    # Let %rax = outer_limit = tmp + n*8
    
    # Inner loop:
    # Use %r12 as count (n).
    # But I need n for vectorization decision?
    # I can just use a loop with count = n.
    
    # Let's refine:
    # %r15 = tmp_ptr
    # %r11 = y_ptr
    # %rax = tmp_end = tmp + n*8
    # %r13 = A_row_ptr
    # %r14 = B_row_ptr
    # %rbx = n_bytes
    
    # Inner loop:
    # count = n (r12)
    # But I want to vectorize.
    # Let's do:
    #   vec_count = n & ~3
    #   rem = n & 3
    #   Vector loop vec_count / 4 times
    #   Scalar loop rem times
    
    # This requires computing vec_count.
    
    # Let's implement this way.
    
    # Recalculate stack offsets? No, they are fixed.
    
    # Start:
    # r15 = tmp (base)
    # r11 = y (base)
    # rax = tmp + n*8
    # imulq $8, %r12, %rax
    # addq %r15, %rax  # rax = tmp_end
    
    # r13 = A
    # r14 = B
    # rbx = n*8
    
    # Outer loop:
    # while (r15 < rax)
    
    # Inner loop setup:
    # r8 = r13 (A_row)
    # rcx = r14 (B_row)
    # r9 = r10 (x)
    # xmm0 = 0
    # xmm1 = 0
    
    # count = n
    # vec_count = count & ~3
    # rem = count & 3
    
    # Vector loop
    # Scalar loop
    
    # Finish i:
    # y_ptr[i] = alpha * xmm0 + beta * xmm1
    # Store to (%r11)
    
    # Next i:
    # r13 += rbx
    # r14 += rbx
    # r15 += 8
    # r11 += 8
    
    # This avoids needing an explicit i counter.
    
    # Let's code this.

    # --- Final Code Structure ---
    
    # (Prologue and arg loading as above)
    
    # Calculate tmp_end
    imulq   $8, %r12, %rax
    addq    %r15, %rax           # rax = tmp_end

    # Outer loop
.L_outer_loop:
    # Inner loop setup
    movq    %r13, %r8            # A_cur
    movq    %r14, %rcx           # B_cur
    movq    %r10, %r9            # x_cur
    
    xorpd   %xmm0, %xmm0         # acc_tmp
    xorpd   %xmm1, %xmm1         # acc_y
    
    # Compute vector count
    andq    $-4, %r12, %rax      # rax = n & ~3 (vec_count)
    # Wait, andq $-4 is andq $0xFFFFFFFFFFFFFFFC
    # This gives largest multiple of 4 <= n.
    
    # Vector loop
    # count = rax / 4
    # Or just loop while rax > 0, subtract 4 each time?
    # No, rax is byte count? No, rax is element count.
    # n is element count.
    # rax = n & ~3.
    # Loop count = rax >> 2.
    
    # Let's use a counter %rbx? No, rbx is n_bytes.
    # Let's use %r15? No.
    # Let's use %rax as the loop counter directly.
    # Loop:
    #   process 4
    #   rax -= 4
    #   if rax > 0, repeat
    
    # But I need rax for tmp_end?
    # I used rax for tmp_end.
    # I need to save tmp_end.
    
    # Let's use %r15 for tmp_end? No, r15 is tmp_ptr.
    # Let's use %r11 for tmp_end? No, r11 is y_ptr.
    
    # I will save tmp_end on stack or use a different register.
    # Let's use %r15 for tmp_ptr, and compute tmp_end in %rax, then save it?
    # Or just compare r15 against (tmp + n*8) computed each time?
    # That's slow.
    
    # Let's use %rbx for tmp_end?
    # rbx = n_bytes.
    # I need n_bytes for outer loop increment.
    
    # Okay, I will use %r12 for n, %rbx for n_bytes.
    # I will save tmp_end in %r15? No.
    
    # Let's just use a simple i counter.
    # %rax = i
    # Loop while i < n.
    # Save i in %rax.
    # For inner loop, use %r15 as counter? No.
    
    # I will use:
    # %rax = i
    # %r15 = tmp (base)
    # %r11 = y (base)
    # %r13 = A_row
    # %r14 = B_row
    # %rbx = n_bytes
    
    # Inner loop:
    # %r8, %rcx, %r9 pointers.
    # %xmm0, %xmm1 accums.
    # Count in %r12 (n).
    # I will copy n to a local variable on stack?
    # Or just use %r12 directly as the count and decrement it?
    # If I decrement r12, I lose n for next outer iteration?
    # No, I can reload n from a saved location.
    # But r12 is callee-saved, so I must restore it.
    # If I modify it, I must restore.
    
    # Let's use %r12 as the count for inner loop, and save original n in %rbx?
    # No, rbx is n_bytes.
    
    # Let's store original n in %r15? No.
    
    # Okay, simplest:
    # Use %rax for outer i.
    # Use %r12 for inner count.
    # Save original n in %rbx? No.
    # Let's just reload n from memory? No.
    
    # I will use %rax for outer i.
    # I will use %r15 for inner count.
    # But r15 is tmp base.
    
    # I will store tmp base in %r15, and y base in %r11.
    # For outer loop, I will use:
    #   i = 0
    #   while i < n:
    #     ...
    #     i++
    
    # For inner loop, I will use:
    #   j = 0
    #   while j < n:
    #     ...
    #     j++
    
    # But I want to vectorize.
    
    # Let's just do the scalar loop for simplicity first, then optimize.
    # The plan says to use AVX.
    
    # I will implement the vectorized version with careful register management.
    
    # Registers:
    # %rax: outer i
    # %r12: n
    # %rbx: n_bytes
    # %r13: A_row
    # %r14: B_row
    # %r15: tmp
    # %r10: x
    # %r11: y
    # %xmm13: alpha
    # %xmm14: beta
    
    # Inner loop registers:
    # %r8: A_cur
    # %rcx: B_cur
    # %r9: x_cur
    # %xmm0: acc_tmp
    # %xmm1: acc_y
    # %rax: j (inner count) -- BUT rax is outer i!
    
    # Conflict.
    
    # Solution: Save outer i on stack or use a different register.
    # Let's use %rbp for outer i?
    # rbp is frame pointer.
    
    # Let's use %r15 for outer i?
    # r15 is tmp.
    
    # I will store tmp in %r15, and use %rax for outer i.
    # For inner loop, I will save %rax, use it for j, and restore.
    
    # pushq %rax
    # ... inner loop ...
    # popq %rax
    
    # This is efficient enough.
    
    # Let's code this.

    # (Continuing from previous code)
    
    # I will restart the code block completely to ensure correctness.

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    movq    %rdi, %r12           # r12 = n
    movsd   %rsi, %xmm13         # alpha
    movsd   %rdx, %xmm14         # beta
    movq    %rcx, %r13           # A
    movq    %r8,  %r14           # B
    movq    %r9,  %r15           # tmp

    movq    112(%rsp), %r10      # x
    movq    120(%rsp), %r11      # y

    imulq   $8, %r12, %rbx       # rbx = n_bytes

    # Outer loop
    movq    $0, %rax             # i = 0

.L_outer:
    # Setup inner
    movq    %r13, %r8            # A_cur
    movq    %r14, %rcx           # B_cur
    movq    %r10, %r9            # x_cur
    xorpd   %xmm0, %xmm0         # acc_tmp
    xorpd   %xmm1, %xmm1         # acc_y

    # Save rax (i)
    pushq   %rax

    # Inner loop
    # count = n (r12)
    # vec_count = n & ~3
    andq    $-4, %r12, %rax      # rax = vec_count
    # rax is now vec_count.
    # Loop while rax > 0
    # Process 4 elements per iter.

.L_vec_loop:
    # Load
    vmovupd (%r8), %ymm2
    vmovupd (%rcx), %ymm3
    vmovupd (%r9), %ymm4
    # Multiply
    vmulpd  %ymm2, %ymm4, %ymm5
    vmulpd  %ymm3, %ymm4, %ymm6
    # Reduce ymm5 to scalar
    vextractf128 $1, %ymm5, %xmm7
    vextractf128 $0, %ymm5, %xmm8
    vaddpd  %xmm7, %xmm8, %xmm9
    vshufpd $0x01, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm0, %xmm0
    # Reduce ymm6 to scalar
    vextractf128 $1, %ymm6, %xmm7
    vextractf128 $0, %ymm6, %xmm8
    vaddpd  %xmm7, %xmm8, %xmm9
    vshufpd $0x01, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm1, %xmm1
    # Advance
    addq    $32, %r8
    addq    $32, %rcx
    addq    $32, %r9
    subq    $4, %rax
    jg      .L_vec_loop

    # Tail loop
    # rem = n - vec_count
    # vec_count was in rax (but we decremented it to 0 or negative)
    # rem = n & 3
    andq    $3, %r12, %rax       # rax = rem
    # Loop while rax > 0
.L_tail_loop:
    movsd   (%r8), %xmm2
    movsd   (%rcx), %xmm3
    movsd   (%r9), %xmm4
    mulsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm0
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm1
    addq    $8, %r8
    addq    $8, %rcx
    addq    $8, %r9
    decq    %rax
    jg      .L_tail_loop

    # Finish inner
    vzeroupper

    # Restore rax (i)
    popq    %rax

    # y[i] = alpha * acc_tmp + beta * acc_y
    # i is in rax
    # y[i] is at y + i*8
    # r11 = y
    # Compute offset: rax*8
    imulq   $8, %rax, %rcx       # rcx = offset
    leaq    (%r11, %rcx), %rcx   # rcx = &y[i]
    
    movsd   %xmm0, %xmm2
    mulsd   %xmm13, %xmm2        # alpha * tmp
    movsd   %xmm1, %xmm3
    mulsd   %xmm14, %xmm3        # beta * y
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rcx)        # store

    # Next outer iteration
    # r13 += n_bytes
    # r14 += n_bytes
    addq    %rbx, %r13
    addq    %rbx, %r14
    
    # i++
    incq    %rax
    cmpq    %r12, %rax
    jl      .L_outer

.L_done:
    # Epilogue
    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
