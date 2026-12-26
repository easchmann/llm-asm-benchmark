	.section .text
	.globl sort8
	.type sort8, @function

# void sort8(long n, long *a)
# %rdi = n, %rsi = a

sort8:
    # Compute end pointer: a + n * 8
    # We will use %rdi as end pointer directly after shifting, but we need n*8.
    # Let's use a dedicated register for end pointer to preserve rsi (current)
    # Actually, we can just use rdi as the counter/pointer end.
    # rdi = n. rdi <<= 3 gives n*8.
    # Let's store n*8 in a callee-saved register or just use a local strategy.
    # Since we need to loop, let's set up:
    # %rsi = current pointer (starts at a)
    # %rax = end pointer (a + n*8)
    
    # We need to save registers we modify.
    # Caller-saved regs we can use freely: rax, rcx, rdx, r8, r9, r10, r11, rsi, rdi
    # Callee-saved regs we should save if used: rbx, r12-r15, rbp
    # We will use r13, r14, r15, rbp for the 8 elements.
    # We need to save rbp, r13, r14, r15.
    # We also use rax, rcx, rdx, r8, r9, r10, r11 as scratch.
    
    pushq   %rbp
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Calculate end pointer in rax
    # rdi holds n. 
    # lea rax, [rsi + rdi*8]
    # Note: n is in rdi.
    movq    %rdi, %rax
    shlq    $3, %rax        # rax = n * 8
    addq    %rsi, %rax      # rax = a + n*8 (end pointer)

    # Loop
.Lloop:
    cmpq    %rax, %rsi
    je      .Ldone

    # Load 8 long elements from current position in rsi
    movq    0(%rsi),  %r13   # a[0]
    movq    8(%rsi),  %r14   # a[1]
    movq    16(%rsi), %r15   # a[2]
    movq    24(%rsi), %rbp   # a[3]
    movq    32(%rsi), %r10   # a[4]
    movq    40(%rsi), %r11   # a[5]
    movq    48(%rsi), %r8    # a[6]
    movq    56(%rsi), %r9    # a[7]

    # We have 8 elements in:
    # e0 = r13
    # e1 = r14
    # e2 = r15
    # e3 = rbp
    # e4 = r10
    # e5 = r11
    # e6 = r8
    # e7 = r9

    # We need a temporary register for swaps.
    # We can use rcx or rdx. Let's use rdx as temp.
    
    # Define a macro-like sequence for compare-swap:
    # If reg_a > reg_b, swap them.
    # cmpq reg_b, reg_a
    # cmovg reg_a, rdx
    # movq reg_b, reg_a
    # movq rdx, reg_b
    # Wait, cmovg condition: move if greater.
    # cmp $src, $dst$ sets flags based on $dst$ - $src$.
    # We want to swap if $dst$ > $src$.
    # So if $dst$ > $src$, then $dst$ should become min (which is $src$) and $src$ should become max (which is $dst$).
    # So:
    # cmpq $src, $dst$  (Flags: OF/SF/OF -> CF? No, signed compare uses SF and OF).
    # cmovg moves if $dst$ > $src$.
    # So:
    # movq $dst, rdx
    # cmpq $src, $dst$
    # cmovg $src, $dst$   # If dst > src, dst = src
    # cmovg rdx, $src$    # If dst > src (original), src = rdx (original dst)
    
    # Let's verify:
    # Suppose dst=5, src=3.
    # movq 5, rdx
    # cmp 3, 5 (5-3=2, positive, SF=0, OF=0, SF!=OF so SF-OF=0, but cmovg checks IF (SF-OF=0). Yes, 5>3 is true).
    # cmovg 3, dst -> dst=3
    # cmovg rdx, src -> src=5
    # Result: dst=3, src=5. Correct.
    
    # Suppose dst=3, src=5.
    # movq 3, rdx
    # cmp 5, 3 (3-5=-2, negative, SF=1, OF=0, SF-OF=1, cmovg checks IF (SF-OF=0)? No.
    # cmovg: Move if Greater (signed). Condition is (SF == OF).
    # Here SF=1, OF=0. SF != OF. Condition false.
    # No swap. dst=3, src=5. Correct.

    # Stage 1: Sort pairs (0,1), (2,3), (4,5), (6,7)
    
    # (0,1) : r13, r14
    movq    %r13, %rdx
    cmpq    %r14, %r13
    cmovg   %r14, %r13
    cmovg   %rdx, %r14

    # (2,3) : r15, rbp
    movq    %r15, %rdx
    cmpq    %rbp, %r15
    cmovg   %rbp, %r15
    cmovg   %rdx, %rbp

    # (4,5) : r10, r11
    movq    %r10, %rdx
    cmpq    %r11, %r10
    cmovg   %r11, %r10
    cmovg   %rdx, %r11

    # (6,7) : r8, r9
    movq    %r8, %rdx
    cmpq    %r9, %r8
    cmovg   %r9, %r8
    cmovg   %rdx, %r9

    # Stage 2: Sort 4-element blocks
    # Compare (0,2) and (1,3) for first half
    # Compare (4,6) and (5,7) for second half
    
    # (0,2) : r13, r15
    movq    %r13, %rdx
    cmpq    %r15, %r13
    cmovg   %r15, %r13
    cmovg   %rdx, %r15

    # (1,3) : r14, rbp
    movq    %r14, %rdx
    cmpq    %rbp, %r14
    cmovg   %rbp, %r14
    cmovg   %rdx, %rbp

    # (4,6) : r10, r8
    movq    %r10, %rdx
    cmpq    %r8, %r10
    cmovg   %r8, %r10
    cmovg   %rdx, %r8

    # (5,7) : r11, r9
    movq    %r11, %rdx
    cmpq    %r9, %r11
    cmovg   %r9, %r11
    cmovg   %rdx, %r9

    # Stage 3: Sort the 4-element blocks completely
    # After stage 2, we have bitonic sequences of size 4?
    # Let's check the standard bitonic sort network for 8.
    # The network I'm using:
    # 1. (0,1), (2,3), (4,5), (6,7)
    # 2. (0,2), (1,3), (4,6), (5,7)
    # 3. (0,1), (2,3), (4,5), (6,7)
    # At this point, [0..3] is sorted, and [4..7] is sorted.
    # Why?
    # After step 1: (e0,e1) sorted, (e2,e3) sorted.
    # After step 2: e0,e1,e2,e3 form a bitonic sequence?
    # Actually, the standard 4-element sort is:
    # (0,1), (2,3)
    # (0,2), (1,3)
    # (0,1), (2,3)
    # This sorts 4 elements.
    # So after step 3, e0<=e1<=e2<=e3 and e4<=e5<=e6<=e7.
    
    # (0,1) : r13, r14
    movq    %r13, %rdx
    cmpq    %r14, %r13
    cmovg   %r14, %r13
    cmovg   %rdx, %r14

    # (2,3) : r15, rbp
    movq    %r15, %rdx
    cmpq    %rbp, %r15
    cmovg   %rbp, %r15
    cmovg   %rdx, %rbp

    # (4,5) : r10, r11
    movq    %r10, %rdx
    cmpq    %r11, %r10
    cmovg   %r11, %r10
    cmovg   %rdx, %r11

    # (6,7) : r8, r9
    movq    %r8, %rdx
    cmpq    %r9, %r8
    cmovg   %r9, %r8
    cmovg   %rdx, %r9

    # Now we have two sorted halves:
    # H1: r13, r14, r15, rbp (sorted ascending)
    # H2: r10, r11, r8, r9 (sorted ascending)
    
    # Merge them using bitonic merge.
    # Step 4: Compare (0,4), (1,5), (2,6), (3,7)
    
    # (0,4) : r13, r10
    movq    %r13, %rdx
    cmpq    %r10, %r13
    cmovg   %r10, %r13
    cmovg   %rdx, %r10

    # (1,5) : r14, r11
    movq    %r14, %rdx
    cmpq    %r11, %r14
    cmovg   %r11, %r14
    cmovg   %rdx, %r11

    # (2,6) : r15, r8
    movq    %r15, %rdx
    cmpq    %r8, %r15
    cmovg   %r8, %r15
    cmovg   %rdx, %r8

    # (3,7) : rbp, r9
    movq    %rbp, %rdx
    cmpq    %r9, %rbp
    cmovg   %r9, %rbp
    cmovg   %rdx, %r9

    # Step 5: Compare (1,3) and (5,7)
    
    # (1,3) : r14, rbp
    movq    %r14, %rdx
    cmpq    %rbp, %r14
    cmovg   %rbp, %r14
    cmovg   %rdx, %rbp

    # (5,7) : r11, r9
    movq    %r11, %rdx
    cmpq    %r9, %r11
    cmovg   %r9, %r11
    cmovg   %rdx, %r9

    # Step 6: Compare (0,1), (2,3), (4,5), (6,7)
    
    # (0,1) : r13, r14
    movq    %r13, %rdx
    cmpq    %r14, %r13
    cmovg   %r14, %r13
    cmovg   %rdx, %r14

    # (2,3) : r15, rbp
    movq    %r15, %rdx
    cmpq    %rbp, %r15
    cmovg   %rbp, %r15
    cmovg   %rdx, %rbp

    # (4,5) : r10, r11
    movq    %r10, %rdx
    cmpq    %r11, %r10
    cmovg   %r11, %r10
    cmovg   %rdx, %r11

    # (6,7) : r8, r9
    movq    %r8, %rdx
    cmpq    %r9, %r8
    cmovg   %r9, %r8
    cmovg   %rdx, %r9

    # Step 7: Compare (1,5)
    
    # (1,5) : r14, r11
    movq    %r14, %rdx
    cmpq    %r11, %r14
    cmovg   %r11, %r14
    cmovg   %rdx, %r11

    # Step 8: Compare (1,3)
    
    # (1,3) : r14, rbp
    movq    %r14, %rdx
    cmpq    %rbp, %r14
    cmovg   %rbp, %r14
    cmovg   %rdx, %rbp

    # Step 9: Compare (0,1)
    
    # (0,1) : r13, r14
    movq    %r13, %rdx
    cmpq    %r14, %r13
    cmovg   %r14, %r13
    cmovg   %rdx, %r14

    # Store results back
    movq    %r13, 0(%rsi)
    movq    %r14, 8(%rsi)
    movq    %r15, 16(%rsi)
    movq    %rbp, 24(%rsi)
    movq    %r10, 32(%rsi)
    movq    %r11, 40(%rsi)
    movq    %r8,  48(%rsi)
    movq    %r9,  56(%rsi)

    # Advance pointer by 64 bytes (8 * 8)
    addq    $64, %rsi
    jmp     .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %rbp
    ret

    .size sort8, .-sort8
