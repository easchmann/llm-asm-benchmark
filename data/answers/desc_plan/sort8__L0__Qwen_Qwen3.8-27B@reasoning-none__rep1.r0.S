    .text
    .globl sort8
    .type sort8, @function

sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # %rdi = n, %rsi = a
    # We need to loop over n/8 blocks.
    movq    %rdi, %rcx
    movq    $0, %rdx
    # Calculate number of blocks: n / 8
    shrq    $3, %rcx

    # Base pointer
    movq    %rsi, %rax

1:
    testq   %rcx, %rcx
    jle     2f

    # Load 8 elements into registers
    # v[0] -> %rbx
    # v[1] -> %r12
    # v[2] -> %r13
    # v[3] -> %r14
    # v[4] -> %r15
    # v[5] -> %rdx
    # v[6] -> %rdi (clobbered, but we have rcx for loop count, so we can use rdi? No, rdi was n. We used rcx. rdi is free.)
    # v[7] -> %rcx ? No, rcx is loop count.
    # Let's use:
    # v[0]: %rbx
    # v[1]: %r12
    # v[2]: %r13
    # v[3]: %r14
    # v[4]: %r15
    # v[5]: %rdx
    # v[6]: %rdi
    # v[7]: %rsi ? No, rsi is base pointer. We advance rax?
    # Let's just use %rax as base, and load into:
    # %rbx, %r12, %r13, %r14, %r15, %rdx, %rdi, %rcx? No, need loop counter.
    
    # Let's re-evaluate register allocation to avoid clobbering loop counter.
    # Loop counter: %r8 (callee saved, push/pop)
    # Base pointer: %rax
    # Data registers:
    # v[0]: %rbx
    # v[1]: %r12
    # v[2]: %r13
    # v[3]: %r14
    # v[4]: %r15
    # v[5]: %rdx
    # v[6]: %rdi
    # v[7]: %rcx ? No.
    
    # Let's push %r8 as well for loop count.
    # Actually, I already pushed rbx, r12-r15.
    # Let's add push %r8.
    
    # Wait, the code above already started. Let me restart the function body properly in the final output.
    # For now, let's plan the final code structure.

    # Structure:
    # Prologue: push rbx, r12-r15, r8
    # %r8 = loop counter (n/8)
    # %rax = base pointer
    # Loop:
    #   Load v[0..7] from (%rax) + offsets into rbx, r12, r13, r14, r15, rdx, rdi, rcx (wait, rcx is free? No, rcx was used for loop count in my first draft. If I use r8 for loop count, rcx is free for data).
    
    # Revised Register Map:
    # %r8: Loop counter
    # %rax: Base pointer (points to current block)
    # v[0]: %rbx
    # v[1]: %r12
    # v[2]: %r13
    # v[3]: %r14
    # v[4]: %r15
    # v[5]: %rdx
    # v[6]: %rdi
    # v[7]: %rcx

    # All callee-saved registers used: rbx, r12, r13, r14, r15, r8.
    # Must push/pop all of them.

    # Let's trace the network steps with these registers:
    # v0=rbx, v1=r12, v2=r13, v3=r14, v4=r15, v5=rdx, v6=rdi, v7=rcx

    # Comparator function for registers reg_a, reg_b:
    # Ensure reg_a <= reg_b
    # cmp reg_a, reg_b
    # cmovg reg_b, reg_a  ; if reg_a > reg_b, reg_a = reg_b
    # cmovge reg_a, reg_b ; if reg_a >= reg_b (original), reg_b = reg_a (which is min) -> reg_b = max
    # Wait, if reg_a > reg_b:
    #   cmp reg_a, reg_b -> SF != OF (assuming positive) -> GT true
    #   cmovg reg_b, reg_a -> reg_a becomes reg_b (smaller)
    #   cmovge reg_a, reg_b -> condition GT implies GE is also true? 
    #   cmp reg_a, reg_b: if a > b, a is greater. GT is true. GE is true.
    #   So cmovge reg_a, reg_b executes. reg_b becomes new reg_a (which was old b).
    #   Result: reg_a = old_b, reg_b = old_b? No.
    #   Let's trace carefully.
    #   Start: A=5, B=3.
    #   cmp 5, 3. 5 > 3. GT=1, GE=1.
    #   cmovg 3, 5 (dst=5, src=3). dst becomes 3. A=3.
    #   cmovge 5, 3 (dst=3, src=5). Wait, operands for cmov are `cmovcc src, dst`.
    #   Syntax: `cmovg %rsi, %rdi` means if GT, %rdi = %rsi.
    #   So: `cmovg reg_b, reg_a` -> if A > B, A = B.
    #   Then: `cmovge reg_a, reg_b` -> if A >= B (original flags), B = A.
    #   If A=5, B=3:
    #   1. A > B is true. A becomes 3. (A=3, B=3)
    #   2. Original A >= B was true. B becomes A (which is now 3). B=3.
    #   Result: A=3, B=3. This is WRONG. We want A=3, B=5.
    
    # Correct branchless min/max swap:
    # We want to swap if A > B.
    # t = A ^ B
    # if (A > B) {
    #   A = A ^ (t & -(A>B)) 
    #   B = B ^ (t & -(A>B))
    # }
    # Or use cmov properly.
    
    # Let's use a temporary or just swap logic.
    # Actually, standard trick:
    #   cmp %reg_a, %reg_b
    #   cmovg %reg_b, %reg_a  # if A > B, A = B (Min)
    #   cmovge %reg_a, %reg_b # if A >= B (original), B = A (Max)
    #   Wait, the second cmovge uses the ORIGINAL flags.
    #   If A=5, B=3:
    #   Flags: A > B (GT, GE).
    #   cmovg B, A -> A becomes 3.
    #   cmovge A, B -> B becomes A (which is now 3).
    #   Result: A=3, B=3. Still wrong.
    
    # The issue is that `cmovge` reads `reg_a` which has already been modified by `cmovg`.
    # We need to preserve the original A or use a different sequence.
    
    # Alternative:
    #   min = min(A, B)
    #   max = max(A, B)
    #   There is no single instruction.
    
    # Let's use a temporary register if available, or just use conditional swap with a temp.
    # But we don't have an extra GPR.
    
    # However, we can do:
    #   mov %reg_a, %tmp
    #   cmp %reg_a, %reg_b
    #   cmovg %reg_b, %reg_a
    #   mov %reg_a, %tmp2 ? No.
    
    # Let's look at how compilers do it.
    # If (A > B) { T=A; A=B; B=T; }
    # This requires a swap.
    
    # Can we do it without a swap?
    # We want A=min, B=max.
    # A' = A < B ? A : B
    # B' = A > B ? A : B
    # Note: A' and B' are calculated based on original A, B.
    # If we calculate A' first:
    #   cmp A, B
    #   cmovg B, A  ; A = min(A,B). If A>B, A=B. Else A=A.
    #   Now A is min.
    #   We need B = max(A,B).
    #   If A > B originally, A became B (min). We need B to become original A.
    #   If A <= B originally, A stays A (min). We need B to stay B (max).
    #   How do we get original A into B if A > B?
    #   We lost original A!
    
    # So we MUST preserve original A or B, or use a temp.
    
    # Do we have a temp register?
    # We used: rbx, r12, r13, r14, r15, rdx, rdi, rcx for data.
    # rax is base ptr.
    # r8 is loop count.
    # No GPRs left.
    
    # Option 1: Spill one value to stack? Too slow.
    # Option 2: Use a different register for one of the data values?
    #   We have 8 data values.
    #   We need 2 registers for the comparator.
    #   If we spill one data value to stack, we can use it as temp.
    #   But which one? We'd have to reload/store.
    
    # Option 3: Can we use XMM registers as temps?
    #   `movq %reg, %xmm` is fast (1 cycle throughput usually).
    #   We can use any XMM register as a scratch space.
    
    # Let's use `%xmm0` as a temp for the swap logic.
    # Sequence for Comparator(i, j) where v[i] is in RegI, v[j] is in RegJ:
    #   movq %RegI, %xmm0      # Save original I
    #   cmpq %RegI, %RegJ
    #   cmovgq %RegJ, %RegI    # If I > J, I = J
    #   cmovgq %xmm0, %RegJ    # If I > J, J = original I
    #   (No need for cmovge or else, because if I <= J, we do nothing.
    #    If I > J, we swapped. If I <= J, we didn't.
    #    Wait, `cmovg` is Greater. If I > J, swap.
    #    If I <= J, no swap. This matches `if (lo > hi) swap`.
    #    So we only need `cmovg` for both if we saved the source.
    #    Let's verify:
    #    If I=5, J=3.
    #    xmm0 = 5.
    #    cmp 5, 3 -> GT true.
    #    cmovg 3, 5 (dst=5, src=3) -> I=3.
    #    cmovg 5, 3 (dst=3, src=xmm0) -> J=5.
    #    Result: I=3, J=5. Correct.
    #    
    #    If I=3, J=5.
    #    xmm0 = 3.
    #    cmp 3, 5 -> GT false.
    #    cmovg does not execute.
    #    I=3, J=5. Correct.
    #    
    #    So the sequence is:
    #    movq %RegI, %xmm0
    #    cmpq %RegI, %RegJ
    #    cmovgq %RegJ, %RegI
    #    cmovgq %xmm0, %RegJ
    
    # This works and uses %xmm0 as a scratch. We don't need to preserve XMM0 because we aren't using SIMD for data.

    # Let's implement the 19 comparators.
    # Net indices:
    # 0: 0, 1  -> rbx, r12
    # 1: 2, 3  -> r13, r14
    # 2: 4, 5  -> r15, rdx
    # 3: 6, 7  -> rdi, rcx
    # 4: 0, 2  -> rbx, r13
    # 5: 1, 3  -> r12, r14
    # 6: 4, 6  -> r15, rdi
    # 7: 5, 7  -> rdx, rcx
    # 8: 1, 2  -> r12, r13
    # 9: 5, 6  -> rdx, rdi
    # 10: 0, 4 -> rbx, r15
    # 11: 3, 7 -> r14, rcx
    # 12: 1, 5 -> r12, rdx
    # 13: 2, 6 -> r13, rdi
    # 14: 1, 4 -> r12, r15
    # 15: 3, 6 -> r14, rdi
    # 16: 2, 4 -> r13, r15
    # 17: 3, 5 -> r14, rdx
    # 18: 3, 4 -> r14, r15

    # Helper macro (mental) for CMP_REG(A, B):
    #   movq A, %xmm0
    #   cmpq A, B
    #   cmovgq B, A
    #   cmovgq %xmm0, B

    # Let's write the code.

    # Note: `cmpq %reg1, %reg2` compares reg1 with reg2, sets flags as if reg1 - reg2.
    # `cmovg` moves if Greater (SF != OF). This is signed comparison.
    # The problem says "long" (signed 64-bit). So signed comparison is correct.

    # Let's refine the loop and loads.
    
    # Final check on registers:
    # Push: rbx, r12, r13, r14, r15, r8
    # r8: loop count
    # rax: base ptr
    # rbx: v0
    # r12: v1
    # r13: v2
    # r14: v3
    # r15: v4
    # rdx: v5
    # rdi: v6
    # rcx: v7
    
    # All good.

    # Let's draft the assembly.

    .text
    .globl sort8
    .type sort8, @function

sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8

    # Setup
    movq    %rdi, %r8       # r8 = n
    movq    %rsi, %rax      # rax = a
    shrq    $3, %r8         # r8 = n / 8

    # Loop
.LoopStart:
    testq   %r8, %r8
    jle     .LoopEnd

    # Load
    movq    (%rax), %rbx    # v0
    movq    8(%rax), %r12   # v1
    movq    16(%rax), %r13  # v2
    movq    24(%rax), %r14  # v3
    movq    32(%rax), %r15  # v4
    movq    40(%rax), %rdx  # v5
    movq    48(%rax), %rdi  # v6
    movq    56(%rax), %rcx  # v7

    # Comparators
    
    # 0: 0, 1 (rbx, r12)
    movq    %rbx, %xmm0
    cmpq    %rbx, %r12
    cmovgq  %r12, %rbx
    cmovgq  %xmm0, %r12

    # 1: 2, 3 (r13, r14)
    movq    %r13, %xmm0
    cmpq    %r13, %r14
    cmovgq  %r14, %r13
    cmovgq  %xmm0, %r14

    # 2: 4, 5 (r15, rdx)
    movq    %r15, %xmm0
    cmpq    %r15, %rdx
    cmovgq  %rdx, %r15
    cmovgq  %xmm0, %rdx

    # 3: 6, 7 (rdi, rcx)
    movq    %rdi, %xmm0
    cmpq    %rdi, %rcx
    cmovgq  %rcx, %rdi
    cmovgq  %xmm0, %rcx

    # 4: 0, 2 (rbx, r13)
    movq    %rbx, %xmm0
    cmpq    %rbx, %r13
    cmovgq  %r13, %rbx
    cmovgq  %xmm0, %r13

    # 5: 1, 3 (r12, r14)
    movq    %r12, %xmm0
    cmpq    %r12, %r14
    cmovgq  %r14, %r12
    cmovgq  %xmm0, %r14

    # 6: 4, 6 (r15, rdi)
    movq    %r15, %xmm0
    cmpq    %r15, %rdi
    cmovgq  %rdi, %r15
    cmovgq  %xmm0, %rdi

    # 7: 5, 7 (rdx, rcx)
    movq    %rdx, %xmm0
    cmpq    %rdx, %rcx
    cmovgq  %rcx, %rdx
    cmovgq  %xmm0, %rcx

    # 8: 1, 2 (r12, r13)
    movq    %r12, %xmm0
    cmpq    %r12, %r13
    cmovgq  %r13, %r12
    cmovgq  %xmm0, %r13

    # 9: 5, 6 (rdx, rdi)
    movq    %rdx, %xmm0
    cmpq    %rdx, %rdi
    cmovgq  %rdi, %rdx
    cmovgq  %xmm0, %rdi

    # 10: 0, 4 (rbx, r15)
    movq    %rbx, %xmm0
    cmpq    %rbx, %r15
    cmovgq  %r15, %rbx
    cmovgq  %xmm0, %r15

    # 11: 3, 7 (r14, rcx)
    movq    %r14, %xmm0
    cmpq    %r14, %rcx
    cmovgq  %rcx, %r14
    cmovgq  %xmm0, %rcx

    # 12: 1, 5 (r12, rdx)
    movq    %r12, %xmm0
    cmpq    %r12, %rdx
    cmovgq  %rdx, %r12
    cmovgq  %xmm0, %rdx

    # 13: 2, 6 (r13, rdi)
    movq    %r13, %xmm0
    cmpq    %r13, %rdi
    cmovgq  %rdi, %r13
    cmovgq  %xmm0, %rdi

    # 14: 1, 4 (r12, r15)
    movq    %r12, %xmm0
    cmpq    %r12, %r15
    cmovgq  %r15, %r12
    cmovgq  %xmm0, %r15

    # 15: 3, 6 (r14, rdi)
    movq    %r14, %xmm0
    cmpq    %r14, %rdi
    cmovgq  %rdi, %r14
    cmovgq  %xmm0, %rdi

    # 16: 2, 4 (r13, r15)
    movq    %r13, %xmm0
    cmpq    %r13, %r15
    cmovgq  %r15, %r13
    cmovgq  %xmm0, %r15

    # 17: 3, 5 (r14, rdx)
    movq    %r14, %xmm0
    cmpq    %r14, %rdx
    cmovgq  %rdx, %r14
    cmovgq  %xmm0, %rdx

    # 18: 3, 4 (r14, r15)
    movq    %r14, %xmm0
    cmpq    %r14, %r15
    cmovgq  %r15, %r14
    cmovgq  %xmm0, %r15

    # Store
    movq    %rbx, (%rax)
    movq    %r12, 8(%rax)
    movq    %r13, 16(%rax)
    movq    %r14, 24(%rax)
    movq    %r15, 32(%rax)
    movq    %rdx, 40(%rax)
    movq    %rdi, 48(%rax)
    movq    %rcx, 56(%rax)

    # Next iteration
    addq    $64, %rax
    decq    %r8
    jmp     .LoopStart

.LoopEnd:
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size sort8, .-sort8
