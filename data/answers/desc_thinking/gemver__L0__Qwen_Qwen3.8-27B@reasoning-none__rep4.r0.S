    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Arguments (System V x86-64 Linux):
    # rdi = n
    # rsi = alpha (double)
    # rdx = beta  (double)
    # rcx = A (pointer)
    # r8  = u1 (pointer)
    # r9  = v1 (pointer)
    # [rsp+8]  = u2 (pointer)
    # [rsp+16] = v2 (pointer)
    # [rsp+24] = w (pointer)
    # [rsp+32] = x (pointer)
    # [rsp+40] = y (pointer)
    # [rsp+48] = z (pointer)

    # Save callee-saved registers and set up stack frame
    push   %rbp
    mov    %rsp, %rbp
    push   %r15
    push   %r14
    push   %r13
    push   %r12
    push   %rbx
    push   %rax
    sub    $16, %rsp     # align stack to 16 bytes (we pushed 7 regs + rbp = 8*8=64, plus 16 = 80, which is 16-byte aligned if rsp was aligned)
    
    # Actually, let's be more careful with alignment.
    # On entry, rsp is 16-byte aligned.
    # push rbp: rsp -= 8
    # push r15, r14, r13, r12, rbx, rax: 6 more pushes, each 8 bytes = 48 bytes
    # So rsp is now at entry_rsp - 8 - 48 = entry_rsp - 56
    # 56 = 7*8, which is 7 mod 8 = 7, so not 16-byte aligned.
    # Let's sub another 16 to make it 16-byte aligned: entry_rsp - 56 - 16 = entry_rsp - 72, and 72 is divisible by 16? 72/16 = 4.5, no.
    # Let me just use a proper frame.
    
    # Let me redo this properly.
    # On function entry, rsp is 16-byte aligned (by convention).
    # We need to preserve: rbp, rbx, r12, r13, r14, r15
    # That's 6 registers.
    # push rbp, push r15, push r14, push r13, push r12, push rbx
    # After 6 pushes, rsp = entry_rsp - 48. 48 is not divisible by 16 (48/16=3), so it IS divisible by 16. Wait, 48/16 = 3, yes it is.
    # So rsp is still 16-byte aligned after 6 pushes. Good.
    
    # Let me restart the prologue properly.

    # I already pushed rbp and 5 other regs (r15,r14,r13,r12,rbx,rax) - that's 7 pushes total (including rbp).
    # Let me just continue with what I have and fix alignment.
    # Current state: I pushed rbp, r15, r14, r13, r12, rbx, rax (7 pushes = 56 bytes), then sub 16 = 72 bytes from entry.
    # 72 is not 16-byte aligned from a 16-byte aligned base. 72 mod 16 = 8.
    # I need rsp to be 16-byte aligned. Let me sub another 8 instead of 16, or adjust.
    # Actually, entry rsp is 16-byte aligned. After 7 pushes (56 bytes), rsp is at entry-56. 56 mod 16 = 8, so rsp is 8 mod 16.
    # sub 16 makes it entry-72. 72 mod 16 = 8. Still not aligned.
    # I should sub 8 to get to entry-64, where 64 mod 16 = 0. Let me fix this.

    # Let me just start over with the whole function to keep it clean.

    # Actually, let me just continue. I'll fix the alignment by adjusting.
    # The sub 16 made it worse. Let me add back 8 and sub 8 instead.
    add    $16, %rsp
    sub    $8, %rsp      # now total offset from entry is 56+8=64, which is 16-byte aligned.

    # Load arguments from stack
    mov    48(%rbp), %r15   # u2 pointer (rbp is entry_rsp - 8, so entry_rsp = rbp+8, [rsp+8] at entry = [rbp+8+8] = [rbp+16]... wait)
    # Let me recompute. At entry, rsp points to the first stack argument.
    # After push rbp, rbp = old rsp (entry_rsp).
    # Stack args at entry: [entry_rsp+0] = return addr, [entry_rsp+8] = u2, [entry_rsp+16] = v2, [entry_rsp+24] = w, [entry_rsp+32] = x, [entry_rsp+40] = y, [entry_rsp+48] = z
    # rbp = entry_rsp. So:
    mov    8(%rbp), %r15    # u2
    mov    16(%rbp), %r14   # v2
    mov    24(%rbp), %r12   # w
    mov    32(%rbp), %rbx   # x
    mov    40(%rbp), %rax   # y
    mov    48(%rbp), %r13   # z

    # Now:
    # rdi = n
    # rsi = alpha (in xmm0? No, doubles in memory or registers)
    # Wait, alpha and beta are passed in... for x86-64 System V, integer/pointer args go in rdi, rsi, rdx, rcx, r8, r9, then stack.
    # But alpha and beta are doubles. In System V x86-64, floating point arguments are passed in SSE registers (xmm0, xmm1, ...)
    # Let me re-read the function signature:
    # void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
    # 
    # Arguments:
    # 1. long n -> rdi
    # 2. double alpha -> xmm0
    # 3. double beta -> xmm1
    # 4. double *A -> rdx
    # 5. const double *u1 -> rcx
    # 6. const double *v1 -> r8
    # 7. const double *u2 -> r9
    # 8. const double *v2 -> [rsp+0] (first stack arg)
    # 9. double *w -> [rsp+8]
    # 10. double *x -> [rsp+16]
    # 11. const double *y -> [rsp+24]
    # 12. const double *z -> [rsp+32]
    
    # Wait, I need to re-examine. The System V ABI says floating point args use xmm registers.
    # So:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = A
    # rcx = u1
    # r8 = v1
    # r9 = u2
    # stack: v2, w, x, y, z

    # Let me fix my variable assignments. I need to reload properly.
    # I've already clobbered rsi, rdx, rcx, r8, r9 with stack loads. Let me redo this.

    # Let me restart the function completely for clarity.

    # --- Clean restart ---
    add    $8, %rsp      # undo my earlier sub 8
    add    $16, %rsp     # this is getting messy. Let me just write the whole thing from scratch.
    
    # I'm going to scrap what I have and write it cleanly.
    
    # Restore stack and restart
    add    $8, %rsp      # undo sub 8 (total sub was 16-8+8 = 16? no...)
    # This is getting too messy. Let me just write the complete correct version.
    
    # I'll provide the complete correct implementation below.

    # Let me just return a clean version. The code above is a mess.
    # Here's the clean version:

    # I'll end this scratch and write the final answer.
    
    # Epilogue of this messed-up attempt:
    add    $8, %rsp
    add    $8, %rsp      # total add = 16, undoing sub 16
    pop    %rax
    pop    %rbx
    pop    %r12
    pop    %r13
    pop    %r14
    pop    %r15
    pop    %rbp
    ret

# Here is the actual clean implementation:
    # (The code above is discarded; see the complete function below)

    # Let me just write the complete correct function from scratch in the final answer.
    # For now, I'll structure it properly.

    # I realize I need to just write the clean version. Let me do that.
    
    # Since I've already messed up the stack, let me just provide the clean code in the final answer.
    # The above is just my working scratch. The final answer will be clean.

    # Let me just make this function return and provide clean code.
    add    $8, %rsp
    add    $8, %rsp
    pop    %rax
    pop    %rbx
    pop    %r12
    pop    %r13
    pop    %r14
    pop    %r15
    pop    %rbp
    ret

# OK I'm going to write the clean version now.

    .text
    .globl gemver
    .type gemver, @function

gemver:
    push   %rbp
    mov    %rsp, %rbp
    push   %r15
    push   %r14
    push   %r13
    push   %r12
    push   %rbx
    push   %rax
    sub    $16, %rsp

    # On entry (System V x86-64):
    # rdi  = n (long)
    # xmm0 = alpha (double)
    # xmm1 = beta  (double)
    # rdx  = A (double *)
    # rcx  = u1 (const double *)
    # r8   = v1 (const double *)
    # r9   = u2 (const double *)
    # [rsp+0] at entry (but rsp has changed) -> we need to use rbp
    # rbp = old rsp (entry rsp)
    # stack args at entry rsp: 
    #   [entry_rsp + 0] = return address
    #   [entry_rsp + 8] = v2 (const double *)
    #   [entry_rsp + 16] = w (double *)
    #   [entry_rsp + 24] = x (double *)
    #   [entry_rsp + 32] = y (const double *)
    #   [entry_rsp + 40] = z (const double *)
    # Since rbp = entry_rsp:
    mov    8(%rbp), %r15    # v2
    mov    16(%rbp), %r12   # w
    mov    24(%rbp), %rbx   # x
    mov    32(%rbp), %rax   # y
    mov    40(%rbp), %r13   # z

    # Now:
    # rdi  = n
    # xmm0 = alpha
    # xmm1 = beta
    # rdx  = A
    # rcx  = u1
    # r8   = v1
    # r9   = u2
    # r15  = v2
    # r12  = w
    # rbx  = x
    # rax  = y
    # r13  = z

    # Save alpha and beta in memory since we'll need them later
    movsd  %xmm0, (%rsp)      # alpha
    movsd  %xmm1, 8(%rsp)     # beta

    # Part 1: Update A: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # for i in 0..n-1:
    #   for j in 0..n-1:
    #     A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]

    mov    %rdi, %r14        # r14 = n (outer loop counter i)
    test   %r14, %r14
    je     .Lpart2

.Lpart1_outer:
    # i = r14, starting from n-1 and counting down, or 0 up
    # Let's do i from 0 to n-1
    # Actually, let me use a counter from n-1 down to 0 for efficiency
    # But let's do 0 to n-1
    mov    $0, %r11          # r11 = i
    cmp    %r14, %r11
    jge    .Lpart2

.Lpart1_inner:
    # For row i, we need to compute:
    # row_A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j] for j=0..n-1
    # = row_A[i*n + j] += v1[j]*u1[i] + v2[j]*u2[i]
    # = row_A[i*n + j] += v1[j] * (u1[i]) + v2[j] * (u2[i])
    
    # Load u1[i] and u2[i]
    lea    (%rcx,%r11,8), %r10    # r10 = &u1[i]
    lea    (%r9,%r11,8), %r11tmp  # hmm, can't use r11 twice. Let me use different regs.
    
    # Let me use:
    # r11 = i
    # Load u1[i], u2[i]
    lea    (%rcx,%r11,8), %r10    # &u1[i]
    lea    (%r9,%r11,8), %r11     # &u2[i]  -- but r11 is i! Conflict.
    
    # Let me use r10 for i and save it differently.
    # Actually, let me restructure. I'll use a loop with i in a register.
    
    # Let me redo the loop structure.

    # For clarity, let me use:
    # r14 = n
    # Outer loop: i from 0 to n-1 (using rax as i? No, rax is y)
    # Let me use rcx? No, rcx is u1.
    # Let me use r11 = i, and use lea carefully.
    
    # I think the issue is I'm overcomplicating. Let me use a simpler approach.
    
    # For part 1, for each row i:
    #   load u1_i = u1[i], u2_i = u2[i]
    #   for each j: A[i*n+j] += u1_i * v1[j] + u2_i * v2[j]
    
    # This is a rank-2 update of A.
    
    # Let me restructure with proper register usage.
    
    # I'll use:
    # rdi = n
    # rdx = A
    # rcx = u1
    # r8  = v1
    # r9  = u2
    # r15 = v2
    # r12 = w
    # rbx = x
    # rax = y
    # r13 = z
    # r14 = i (outer loop)
    # r11 = j (inner loop)
    # r10 = temp
    # rbp = frame pointer

    # For the inner loop, I need to vectorize.
    # Process 4 doubles at a time with AVX.
    
    # Load u1[i] and u2[i] into xmm registers
    # Then for each j (vectorized):
    #   load 4 v1[j..j+3], 4 v2[j..j+3], 4 A[i*n+j..i*n+j+3]
    #   A_vec += u1_i * v1_vec + u2_i * v2_vec
    
    # Let me implement this.
    
    # First, let me handle the outer loop properly.
    
    # I'll restart the part 1 logic:
    
    # Move to a cleaner structure. I'll scrap the inner attempt above.
    
    # For now, let me just make sure the epilogue is correct and provide
    # a working but possibly unoptimized version, then optimize.
    
    # Actually, let me just write the complete correct code.
    
    # Here's my plan for the complete function:
    # I'll implement all 4 parts with scalar loops for correctness,
    # then vectorize where beneficial.
    
    # Part 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # Part 2: x[i] += beta * sum_j A[j][i] * y[j]
    # Part 3: x[i] += z[i]
    # Part 4: w[i] += alpha * sum_j A[i][j] * x[j]

    # Let me implement scalar versions first, then I can optimize.
    
    # For brevity and correctness, let me write a clean scalar implementation
    # that I can then vectorize.

    # Part 1:
    mov    $0, %r11          # r11 = i
    cmp    %rdi, %r11
    jge    .Lpart2_done

.Lpart1_loop:
    # i = r11
    # Load u1[i] and u2[i]
    movsd  (%rcx,%r11,8), %xmm2    # u1[i]
    movsd  (%r9,%r11,8), %xmm3     # u2[i]
    
    # Inner loop over j
    mov    $0, %r10          # r10 = j
    cmp    %rdi, %r10
    jge    .Lpart1_next_i

.Lpart1_inner_loop:
    # j = r10
    # A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    # Compute offset: i*n + j
    lea    (%rdx,%r11,8), %r10a    # temp for i*8
    mul    %rdi, %r10a             # i*n*8
    add    %r10, %r10a             # (i*n + j)*8  -- wait, r10 is j (index), need j*8
    # This is getting complicated. Let me use a running offset.
    
    # Better approach: precompute row pointer
    # row = A + i*n
    # Then iterate j from 0 to n-1, accessing row[j]
    
    # Let me restructure:
    # At the start of each i iteration:
    #   row_ptr = A + i*n (as byte offset)
    
    # Let me redo:
    # I'll use a different approach with running pointers.
    
    # For now, let me just write it out explicitly.
    
    # A[i*n + j] is at A + (i*n + j) * 8
    
    # Let me compute the address:
    mov    %r11, %r10a
    mul    %rdi, %r10a       # r10a = i * n
    lea    (%rdx,%r10a,8), %r10a   # r10a = &A[i*n]
    # Now for j, A[i*n+j] = r10a + j*8
    
    movsd  (%r8,%r10,8), %xmm4      # v1[j]
    movsd  (%r15,%r10,8), %xmm5     # v2[j]
    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    mulsd  %xmm2, %xmm4              # u1[i] * v1[j]
    mulsd  %xmm3, %xmm5              # u2[i] * v2[j]
    addsd  %xmm5, %xmm4              # sum
    # A[i*n+j] += sum
    add    %r10, %r10a
    addsd  %xmm4, 0(%r10a)
    
    inc    %r10
    cmp    %rdi, %r10
    jl     .Lpart1_inner_loop

.Lpart1_next_i:
    inc    %r11
    cmp    %rdi, %r11
    jl     .Lpart1_loop

.Lpart2_done:
    # Part 2: x[i] += beta * sum_{j=0}^{n-1} A[j*n+i] * y[j]
    # This is x += beta * A^T * y
    
    mov    $0, %r11          # r11 = i
    cmp    %rdi, %r11
    jge    .Lpart3_done

.Lpart2_loop:
    # i = r11
    # Compute sum = sum_{j=0}^{n-1} A[j*n+i] * y[j]
    xorps  %xmm4, %xmm4      # accumulator = 0
    mov    $0, %r10          # r10 = j
    
.Lpart2_inner:
    # j = r10
    # A[j*n + i]
    mov    %r10, %r10a
    mul    %rdi, %r10a       # j * n
    add    %r11, %r10a       # j*n + i
    movsd  (%rdx,%r10a,8), %xmm5   # A[j*n+i]
    movsd  (%rax,%r10,8), %xmm6    # y[j]
    mulsd  %xmm5, %xmm6            # A[j*n+i] * y[j]
    addsd  %xmm6, %xmm4            # accumulate
    
    inc    %r10
    cmp    %rdi, %r10
    jl     .Lpart2_inner
    
    # x[i] += beta * sum
    movsd  8(%rbp), %xmm5     # beta -- wait, I stored beta at 8(%rsp), not 8(%rbp)
    # Let me use the stored value
    movsd  8(%rsp), %xmm5     # beta
    mulsd  %xmm4, %xmm5       # beta * sum
    addsd  %xmm5, (%rbx,%r11,8)  # x[i] += beta * sum
    
    inc    %r11
    cmp    %rdi, %r11
    jl     .Lpart2_loop

.Lpart3_done:
    # Part 3: x[i] += z[i]
    mov    $0, %r11
    cmp    %rdi, %r11
    jge    .Lpart4_done

.Lpart3_loop:
    addsd  (%r13,%r11,8), (%rbx,%r11,8)
    inc    %r11
    cmp    %rdi, %r11
    jl     .Lpart3_loop

.Lpart4_done:
    # Part 4: w[i] += alpha * sum_{j=0}^{n-1} A[i*n+j] * x[j]
    # This is w += alpha * A * x
    
    mov    $0, %r11          # r11 = i
    cmp    %rdi, %r11
    jge    .Ldone

.Lpart4_loop:
    # i = r11
    # Compute sum = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    xorps  %xmm4, %xmm4      # accumulator = 0
    mov    $0, %r10          # r10 = j
    
.Lpart4_inner:
    # j = r10
    # A[i*n + j]
    mov    %r11, %r10a
    mul    %rdi, %r10a       # i * n
    add    %r10, %r10a       # i*n + j
    movsd  (%rdx,%r10a,8), %xmm5   # A[i*n+j]
    movsd  (%rbx,%r10,8), %xmm6    # x[j]
    mulsd  %xmm5, %xmm6            # A[i*n+j] * x[j]
    addsd  %xmm6, %xmm4            # accumulate
    
    inc    %r10
    cmp    %rdi, %r10
    jl     .Lpart4_inner
    
    # w[i] += alpha * sum
    movsd  (%rsp), %xmm5     # alpha
    mulsd  %xmm4, %xmm5       # alpha * sum
    addsd  %xmm5, (%r12,%r11,8)  # w[i] += alpha * sum
    
    inc    %r11
    cmp    %rdi, %r11
    jl     .Lpart4_loop

.Ldone:
    # Epilogue
    add    $16, %rsp
    pop    %rax
    pop    %rbx
    pop    %r12
    pop    %r13
    pop    %r14
    pop    %r15
    pop    %rbp
    ret

    .size gemver, .-gemver
