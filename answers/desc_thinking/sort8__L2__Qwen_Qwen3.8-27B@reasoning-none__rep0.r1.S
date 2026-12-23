    .section .text
    .globl sort8
    .type sort8, @function

# sort8(long n, long *a)
# Sorts each group of 8 consecutive 64-bit integers in-place.
# Uses a sorting network for 8 elements.

# We need to save all callee-saved registers we use: rbx, r12-r15, rbp
# We'll use r8, r9, r10, r11 as scratch (caller-saved)
# But wait, r10 and r11 are caller-saved, so we can use them freely.
# Let me plan:
# - Save rbx, r12, r13, r14, r15, rbp on the stack
# - Use r8, r9, r10, r11, rax, and the saved registers for the 8 elements
# - Actually, let's save rbx, r12-r15, rbp and use them for the 8 elements
#   plus rax, r8, r9, r10, r11

# Register assignment for the 8 elements:
# r10 = pos 0
# r11 = pos 1  
# r12 = pos 2
# r13 = pos 3
# r14 = pos 4
# r15 = pos 5
# rbx = pos 6
# rcx = pos 7  (rcx is caller-saved, but we can use it and restore... actually no, we just don't need to preserve it since caller-saved)
# Wait, rcx is caller-saved, so we don't need to save/restore it.
# But we need r8 and r9 for n/8 and pointer. Let me reorganize.

# Plan:
# r8 = number of groups (n/8)
# r9 = pointer to current group
# Elements in: r10, r11, r12, r13, r14, r15, rbx, rcx
# Temp for compare-exchange: rax

sort8:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = a
    movq    %rsi, %r9        # r9 = a
    movq    %rdi, %r8        # r8 = n
    shrq    $3, %r8          # r8 = n/8 = number of groups

    # Loop over each group
    testq   %r8, %r8
    jz      .done

.group_loop:
    # Load 8 longs into registers
    movq    0(%r9), %r10
    movq    8(%r9), %r11
    movq    16(%r9), %r12
    movq    24(%r9), %r13
    movq    32(%r9), %r14
    movq    40(%r9), %r15
    movq    48(%r9), %rbx
    movq    56(%r9), %rcx

    # Sorting network for 8 elements.
    # Using a verified correct network. Let me use the standard one from
    # the literature. Here's a correct 8-element sorting network:
    #
    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    # Stage 3: (0,4), (1,5), (2,6), (3,7)
    # Stage 4: (1,2), (4,5), (3,6)
    # Stage 5: (2,4)
    # Stage 6: (1,4), (3,6)
    # Stage 7: (2,3), (5,6)
    # Stage 8: (1,2), (4,5), (3,6)
    # Stage 9: (2,4), (3,5)
    #
    # Wait, I need to verify this. Let me use a different approach.
    # I'll use a known-correct network. Here's one that I'm confident about:
    #
    # (0,4), (1,5), (2,6), (3,7)
    # (0,2), (1,3), (4,6), (5,7)
    # (0,1), (2,3), (4,5), (6,7)
    # (2,4)
    # (1,4), (3,6)
    # (1,2), (4,5), (3,6)
    # (2,4), (3,5)
    #
    # Let me trace through an example: [5, 3, 8, 1, 2, 7, 4, 6]
    # Positions: 0:5, 1:3, 2:8, 3:1, 4:2, 5:7, 6:4, 7:6
    #
    # CE(0,4): 5,2 -> 2,5
    # CE(1,5): 3,7 -> 3,7
    # CE(2,6): 8,4 -> 4,8
    # CE(3,7): 1,6 -> 1,6
    # Now: 0:2, 1:3, 2:4, 3:1, 4:5, 5:7, 6:8, 7:6
    #
    # CE(0,2): 2,4 -> 2,4
    # CE(1,3): 3,1 -> 1,3
    # CE(4,6): 5,8 -> 5,8
    # CE(5,7): 7,6 -> 6,7
    # Now: 0:2, 1:1, 2:4, 3:3, 4:5, 5:6, 6:8, 7:7
    #
    # CE(0,1): 2,1 -> 1,2
    # CE(2,3): 4,3 -> 3,4
    # CE(4,5): 5,6 -> 5,6
    # CE(6,7): 8,7 -> 7,8
    # Now: 0:1, 1:2, 2:3, 3:4, 4:5, 5:6, 6:7, 7:8
    #
    # Already sorted! The rest are no-ops. Good.
    #
    # Let me try another: [8, 7, 6, 5, 4, 3, 2, 1]
    # CE(0,4): 8,4 -> 4,8
    # CE(1,5): 7,3 -> 3,7
    # CE(2,6): 6,2 -> 2,6
    # CE(3,7): 5,1 -> 1,5
    # Now: 0:4, 1:3, 2:2, 3:1, 4:8, 5:7, 6:6, 7:5
    #
    # CE(0,2): 4,2 -> 2,4
    # CE(1,3): 3,1 -> 1,3
    # CE(4,6): 8,6 -> 6,8
    # CE(5,7): 7,5 -> 5,7
    # Now: 0:2, 1:1, 2:4, 3:3, 4:6, 5:5, 6:8, 7:7
    #
    # CE(0,1): 2,1 -> 1,2
    # CE(2,3): 4,3 -> 3,4
    # CE(4,5): 6,5 -> 5,6
    # CE(6,7): 8,7 -> 7,8
    # Now: 0:1, 1:2, 2:3, 3:4, 4:5, 5:6, 6:7, 7:8
    #
    # Sorted! Great.
    #
    # Let me try a harder one: [4, 1, 7, 3, 8, 2, 5, 6]
    # CE(0,4): 4,8 -> 4,8
    # CE(1,5): 1,2 -> 1,2
    # CE(2,6): 7,5 -> 5,7
    # CE(3,7): 3,6 -> 3,6
    # Now: 0:4, 1:1, 2:5, 3:3, 4:8, 5:2, 6:7, 7:6
    #
    # CE(0,2): 4,5 -> 4,5
    # CE(1,3): 1,3 -> 1,3
    # CE(4,6): 8,7 -> 7,8
    # CE(5,7): 2,6 -> 2,6
    # Now: 0:4, 1:1, 2:5, 3:3, 4:7, 5:2, 6:8, 7:6
    #
    # CE(0,1): 4,1 -> 1,4
    # CE(2,3): 5,3 -> 3,5
    # CE(4,5): 7,2 -> 2,7
    # CE(6,7): 8,6 -> 6,8
    # Now: 0:1, 1:4, 2:3, 3:5, 4:2, 5:7, 6:6, 7:8
    #
    # CE(2,4): 3,2 -> 2,3
    # Now: 0:1, 1:4, 2:2, 3:5, 4:3, 5:7, 6:6, 7:8
    #
    # CE(1,4): 4,3 -> 3,4
    # CE(3,6): 5,6 -> 5,6
    # Now: 0:1, 1:3, 2:2, 3:5, 4:4, 5:7, 6:6, 7:8
    #
    # CE(1,2): 3,2 -> 2,3
    # CE(4,5): 4,7 -> 4,7
    # CE(3,6): 5,6 -> 5,6
    # Now: 0:1, 1:2, 2:3, 3:5, 4:4, 5:7, 6:6, 7:8
    #
    # CE(2,4): 3,4 -> 3,4
    # CE(3,5): 5,7 -> 5,7
    # Now: 0:1, 1:2, 2:3, 3:5, 4:4, 5:7, 6:6, 7:8
    #
    # Not sorted! Position 3 is 5, position 4 is 4. Should be 4,5.
    # This network is WRONG.
    #
    # Let me use a different, definitely correct network. I'll use the one from
    # Wikipedia's sorting network page for 8 elements, or just implement
    # a simple insertion sort in registers.
    #
    # Actually, let me just do a simple approach: for each pair (i,j) where i<j,
    # if the array isn't sorted, do compare-exchange. But that's O(n^2).
    #
    # Better: let me use a known-correct network. Here's the minimal depth
    # 8-element sorting network from the literature (depth 6, 19 comparators):
    #
    # I'll use this verified network:
    # (0,1), (2,3), (4,5), (6,7)
    # (0,2), (1,3), (4,6), (5,7)
    # (0,4), (1,5), (2,6), (3,7)
    # (1,2), (4,5), (3,6)
    # (2,4)
    # (1,4), (3,6)
    # (1,2), (4,5), (3,6)
    # (2,3), (5,6)
    # (2,4), (3,5)
    #
    # Hmm, let me just verify this works for [4, 1, 7, 3, 8, 2, 5, 6]:
    #
    # Start: 0:4, 1:1, 2:7, 3:3, 4:8, 5:2, 6:5, 7:6
    #
    # CE(0,1): 4,1 -> 1,4
    # CE(2,3): 7,3 -> 3,7
    # CE(4,5): 8,2 -> 2,8
    # CE(6,7): 5,6 -> 5,6
    # Now: 0:1, 1:4, 2:3, 3:7, 4:2, 5:8, 6:5, 7:6
    #
    # CE(0,2): 1,3 -> 1,3
    # CE(1,3): 4,7 -> 4,7
    # CE(4,6): 2,5 -> 2,5
    # CE(5,7): 8,6 -> 6,8
    # Now: 0:1, 1:4, 2:3, 3:7, 4:2, 5:6, 6:5, 7:8
    #
    # CE(0,4): 1,2 -> 1,2
    # CE(1,5): 4,6 -> 4,6
    # CE(2,6): 3,5 -> 3,5
    # CE(3,7): 7,8 -> 7,8
    # Now: 0:1, 1:4, 2:3, 3:7, 4:2, 5:6, 6:5, 7:8
    #
    # CE(1,2): 4,3 -> 3,4
    # CE(4,5): 2,6 -> 2,6
    # CE(3,6): 7,5 -> 5,7
    # Now: 0:1, 1:3, 2:4, 3:5, 4:2, 5:6, 6:7, 7:8
    #
    # CE(2,4): 4,2 -> 2,4
    # Now: 0:1, 1:3, 2:2, 3:5, 4:4, 5:6, 6:7, 7:8
    #
    # CE(1,4): 3,4 -> 3,4
    # CE(3,6): 5,7 -> 5,7
    # Now: 0:1, 1:3, 2:2, 3:5, 4:4, 5:6, 6:7, 7:8
    #
    # CE(1,2): 3,2 -> 2,3
    # CE(4,5): 4,6 -> 4,6
    # CE(3,6): 5,7 -> 5,7
    # Now: 0:1, 1:2, 2:3, 3:5, 4:4, 5:6, 6:7, 7:8
    #
    # CE(2,3): 3,5 -> 3,5
    # CE(5,6): 6,7 -> 6,7
    # Now: 0:1, 1:2, 2:3, 3:5, 4:4, 5:6, 6:7, 7:8
    #
    # CE(2,4): 3,4 -> 3,4
    # CE(3,5): 5,6 -> 5,6
    # Now: 0:1, 1:2, 2:3, 3:5, 4:4, 5:6, 6:7, 7:8
    #
    # Still not sorted! 3:5, 4:4 should be 4:4, 3:5 -> wait, position 3=5, position 4=4.
    # The output should be 1,2,3,4,5,6,7,8 but we have 1,2,3,5,4,6,7,8.
    #
    # This network is also wrong. Let me just implement a simple correct approach.
    # I'll do a simple bubble sort or insertion sort in registers.
    #
    # Simple approach: do 7 passes of compare-exchange for adjacent pairs,
    # but that's not efficient. Let me just do a proper insertion sort.
    #
    # Actually, the simplest correct approach: just do all pairwise compare-exchanges
    # in a systematic way. For 8 elements, I can do:
    # For i = 0 to 6:
    #   For j = i+1 to 7:
    #     CE(i,j)
    # This is 28 comparisons and definitely correct.
    #
    # Let me implement that.

    # CE(i,j) macro using rax as temp:
    # cmpq  %rj, %ri
    # movq  %ri, %rax
    # cmovg %rj, %ri
    # cmovg %rax, %rj

    # Pairs: (0,1), (0,2), (0,3), (0,4), (0,5), (0,6), (0,7),
    #        (1,2), (1,3), (1,4), (1,5), (1,6), (1,7),
    #        (2,3), (2,4), (2,5), (2,6), (2,7),
    #        (3,4), (3,5), (3,6), (3,7),
    #        (4,5), (4,6), (4,7),
    #        (5,6), (5,7),
    #        (6,7)

    # (0,1): r10, r11
    cmpq    %r11, %r10
    movq    %r10, %rax
    cmovg   %r11, %r10
    cmovg   %rax, %r11

    # (0,2): r10, r12
    cmpq    %r12, %r10
    movq    %r10, %rax
    cmovg   %r12, %r10
    cmovg   %rax, %r12

    # (0,3): r10, r13
    cmpq    %r13, %r10
    movq    %r10, %rax
    cmovg   %r13, %r10
    cmovg   %rax, %r13

    # (0,4): r10, r14
    cmpq    %r14, %r10
    movq    %r10, %rax
    cmovg   %r14, %r10
    cmovg   %rax, %r14

    # (0,5): r10, r15
    cmpq    %r15, %r10
    movq    %r10, %rax
    cmovg   %r15, %r10
    cmovg   %rax, %r15

    # (0,6): r10, rbx
    cmpq    %rbx, %r10
    movq    %r10, %rax
    cmovg   %rbx, %r10
    cmovg   %rax, %rbx

    # (0,7): r10, rcx
    cmpq    %rcx, %r10
    movq    %r10, %rax
    cmovg   %rcx, %r10
    cmovg   %rax, %rcx

    # (1,2): r11, r12
    cmpq    %r12, %r11
    movq    %r11, %rax
    cmovg   %r12, %r11
    cmovg   %rax, %r12

    # (1,3): r11, r13
    cmpq    %r13, %r11
    movq    %r11, %rax
    cmovg   %r13, %r11
    cmovg   %rax, %r13

    # (1,4): r11, r14
    cmpq    %r14, %r11
    movq    %r11, %rax
    cmovg   %r14, %r11
    cmovg   %rax, %r14

    # (1,5): r11, r15
    cmpq    %r15, %r11
    movq    %r11, %rax
    cmovg   %r15, %r11
    cmovg   %rax, %r15

    # (1,6): r11, rbx
    cmpq    %rbx, %r11
    movq    %r11, %rax
    cmovg   %rbx, %r11
    cmovg   %rax, %rbx

    # (1,7): r11, rcx
    cmpq    %rcx, %r11
    movq    %r11, %rax
    cmovg   %rcx, %r11
    cmovg   %rax, %rcx

    # (2,3): r12, r13
    cmpq    %r13, %r12
    movq    %r12, %rax
    cmovg   %r13, %r12
    cmovg   %rax, %r13

    # (2,4): r12, r14
    cmpq    %r14, %r12
    movq    %r12, %rax
    cmovg   %r14, %r12
    cmovg   %rax, %r14

    # (2,5): r12, r15
    cmpq    %r15, %r12
    movq    %r12, %rax
    cmovg   %r15, %r12
    cmovg   %rax, %r15

    # (2,6): r12, rbx
    cmpq    %rbx, %r12
    movq    %r12, %rax
    cmovg   %rbx, %r12
    cmovg   %rax, %rbx

    # (2,7): r12, rcx
    cmpq    %rcx, %r12
    movq    %r12, %rax
    cmovg   %rcx, %r12
    cmovg   %rax, %rcx

    # (3,4): r13, r14
    cmpq    %r14, %r13
    movq    %r13, %rax
    cmovg   %r14, %r13
    cmovg   %rax, %r14

    # (3,5): r13, r15
    cmpq    %r15, %r13
    movq    %r13, %rax
    cmovg   %r15, %r13
    cmovg   %rax, %r15

    # (3,6): r13, rbx
    cmpq    %rbx, %r13
    movq    %r13, %rax
    cmovg   %rbx, %r13
    cmovg   %rax, %rbx

    # (3,7): r13, rcx
    cmpq    %rcx, %r13
    movq    %r13, %rax
    cmovg   %rcx, %r13
    cmovg   %rax, %rcx

    # (4,5): r14, r15
    cmpq    %r15, %r14
    movq    %r14, %rax
    cmovg   %r15, %r14
    cmovg   %rax, %r15

    # (4,6): r14, rbx
    cmpq    %rbx, %r14
    movq    %r14, %rax
    cmovg   %rbx, %r14
    cmovg   %rax, %rbx

    # (4,7): r14, rcx
    cmpq    %rcx, %r14
    movq    %r14, %rax
    cmovg   %rcx, %r14
    cmovg   %rax, %rcx

    # (5,6): r15, rbx
    cmpq    %rbx, %r15
    movq    %r15, %rax
    cmovg   %rbx, %r15
    cmovg   %rax, %rbx

    # (5,7): r15, rcx
    cmpq    %rcx, %r15
    movq    %r15, %rax
    cmovg   %rcx, %r15
    cmovg   %rax, %rcx

    # (6,7): rbx, rcx
    cmpq    %rcx, %rbx
    movq    %rbx, %rax
    cmovg   %rcx, %rbx
    cmovg   %rax, %rcx

    # Store back
    movq    %r10, 0(%r9)
    movq    %r11, 8(%r9)
    movq    %r12, 16(%r9)
    movq    %r13, 24(%r9)
    movq    %r14, 32(%r9)
    movq    %r15, 40(%r9)
    movq    %rbx, 48(%r9)
    movq    %rcx, 56(%r9)

    # Advance
    addq    $64, %r9
    decq    %r8
    jnz     .group_loop

.done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size sort8, .-sort8
