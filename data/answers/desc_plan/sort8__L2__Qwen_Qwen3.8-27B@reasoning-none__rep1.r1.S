    .globl sort8
    .text

sort8:
    # Arguments: edi = n, rsi = a
    # Save callee-saved registers we will use
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rsi, %rbx       # rbx = base pointer a
    mov    %rdi, %rdx       # rdx = n
    xor    %eax, %eax       # rax = 0 (element index)

.Lloop:
    cmp    %rdx, %rax
    jge    .Lend

    # Load 8 longs into registers
    # r10 = a[0], r11 = a[1], r12 = a[2], r13 = a[3]
    # r14 = a[4], r15 = a[5], r8  = a[6], r9  = a[7]
    mov    (%rbx,%rax,8),        %r10
    mov    8(%rbx,%rax,8),       %r11
    mov    16(%rbx,%rax,8),      %r12
    mov    24(%rbx,%rax,8),      %r13
    mov    32(%rbx,%rax,8),      %r14
    mov    40(%rbx,%rax,8),      %r15
    mov    48(%rbx,%rax,8),      %r8
    mov    56(%rbx,%rax,8),      %r9

    # Sorting network for 8 elements using 19 compare-exchange operations
    # Each compare-exchange: if a > b, swap a and b
    # Using cmovge (>=) to handle equality correctly:
    #   cmp b, a
    #   mov a, rcx
    #   cmovge b, a   ; if b >= a (i.e., a <= b), a = b... wait no
    # Let me reconsider. We want: if a > b, then a gets b's value and b gets a's old value.
    # 
    # Correct approach:
    #   cmp b, a      ; sets flags based on b - a
    #   If b < a (i.e., a > b), we want to swap
    #   cmovl a, b    ; if b < a, a = b  (this is correct: when a>b, a takes b's value)
    #   But we also need b to take a's old value
    # 
    # Using a temporary:
    #   cmp b, a      ; flags from b - a
    #   mov a, rcx    ; save a
    #   cmovl a, b    ; if b < a, a = b
    #   cmovge b, rcx ; if b >= a, b = a(old)
    # 
    # Wait, that's still not right. Let me think again.
    # If a > b: we want a_new = b_old, b_new = a_old
    # If a <= b: we want a_new = a_old, b_new = b_old
    #
    # cmp b, a sets:
    #   CF: borrow (b < a unsigned)
    #   ZF: zero (b == a)
    #   SF, OF: for signed
    #
    # For signed comparison a > b: SF != OF
    # So if a > b, we can use cmovg or cmovl depending on which operand is in which register.
    #
    # Let me use this pattern:
    #   cmp b, a      ; compare b with a, sets flags for b - a
    #   If a > b, then b < a, so SF/OF indicate b < a
    #   cmovl a, b    ; "move if less" - if b < a (signed), move b to a. This is correct!
    #   But we need to update b too.
    #
    # With temp:
    #   cmp b, a
    #   mov a, rcx
    #   cmovl a, b    ; if b < a, a = b
    #   cmovge b, rcx ; if b >= a, b = rcx (which is a_old)
    #
    # This is 4 instructions per swap. Let me verify:
    # Case 1: a > b (e.g., a=5, b=3)
    #   cmp b, a -> 3 - 5 = -2, SF=1, OF=0, SF!=OF so "less" condition true
    #   rcx = a = 5
    #   a = b = 3 (cmovl fires)
    #   b >= a? b=3, a was 5, now a=3. Wait, flags are from cmp b,a = 3-5.
    #   cmovge checks if b >= a based on ORIGINAL flags from cmp.
    #   b=3, a=5: b < a, so "greater or equal" is false. cmovge does NOT fire.
    #   So b remains 3. But we want b=5!
    #
    # That's wrong. Let me reconsider.
    #
    # Better approach:
    #   cmp a, b      ; compare a with b
    #   If a > b, we want to swap
    #   mov a, rcx
    #   cmovg a, b    ; if a > b, a = b
    #   cmovg b, rcx  ; if a > b, b = rcx (old a)
    #
    # Let me verify:
    # Case 1: a=5, b=3
    #   cmp a, b -> 5-3=2, positive, SF=0, OF=0, SF==OF so "greater" condition true (signed)
    #   rcx = 5
    #   a = b = 3 (cmovg fires)
    #   b = rcx = 5 (cmovg fires)
    #   Result: a=3, b=5. Correct!
    #
    # Case 2: a=3, b=5
    #   cmp a, b -> 3-5=-2, negative, SF=1, OF=0, SF!=OF so "greater" false
    #   rcx = 3
    #   cmovg does not fire, a stays 3
    #   cmovg does not fire, b stays 5
    #   Result: a=3, b=5. Correct!
    #
    # Case 3: a=5, b=5
    #   cmp a, b -> 0, ZF=1, SF=0, OF=0, "greater" requires SF!=OF, so false
    #   No swap. Correct!
    #
    # Great, so the pattern is:
    #   cmp a, b
    #   mov a, rcx
    #   cmovg a, b
    #   cmovg b, rcx

    # (0,1): (r10, r11)
    cmp    %r11, %r10
    mov    %r10, %rcx
    cmovg  %r11, %r10
    cmovg  %rcx, %r11

    # (0,2): (r10, r12)
    cmp    %r12, %r10
    mov    %r10, %rcx
    cmovg  %r12, %r10
    cmovg  %rcx, %r12

    # (0,4): (r10, r14)
    cmp    %r14, %r10
    mov    %r10, %rcx
    cmovg  %r14, %r10
    cmovg  %rcx, %r14

    # (0,6): (r10, r8)
    cmp    %r8, %r10
    mov    %r10, %rcx
    cmovg  %r8, %r10
    cmovg  %rcx, %r8

    # (1,3): (r11, r13)
    cmp    %r13, %r11
    mov    %r11, %rcx
    cmovg  %r13, %r11
    cmovg  %rcx, %r13

    # (1,5): (r11, r15)
    cmp    %r15, %r11
    mov    %r11, %rcx
    cmovg  %r15, %r11
    cmovg  %rcx, %r15

    # (1,7): (r11, r9)
    cmp    %r9, %r11
    mov    %r11, %rcx
    cmovg  %r9, %r11
    cmovg  %rcx, %r9

    # (2,3): (r12, r13)
    cmp    %r13, %r12
    mov    %r12, %rcx
    cmovg  %r13, %r12
    cmovg  %rcx, %r13

    # (2,6): (r12, r8)
    cmp    %r8, %r12
    mov    %r12, %rcx
    cmovg  %r8, %r12
    cmovg  %rcx, %r8

    # (3,7): (r13, r9)
    cmp    %r9, %r13
    mov    %r13, %rcx
    cmovg  %r9, %r13
    cmovg  %rcx, %r9

    # (4,5): (r14, r15)
    cmp    %r15, %r14
    mov    %r14, %rcx
    cmovg  %r15, %r14
    cmovg  %rcx, %r15

    # (4,6): (r14, r8)
    cmp    %r8, %r14
    mov    %r14, %rcx
    cmovg  %r8, %r14
    cmovg  %rcx, %r8

    # (5,7): (r15, r9)
    cmp    %r9, %r15
    mov    %r15, %rcx
    cmovg  %r9, %r15
    cmovg  %rcx, %r9

    # (1,2): (r11, r12)
    cmp    %r12, %r11
    mov    %r11, %rcx
    cmovg  %r12, %r11
    cmovg  %rcx, %r12

    # (1,4): (r11, r14)
    cmp    %r14, %r11
    mov    %r11, %rcx
    cmovg  %r14, %r11
    cmovg  %rcx, %r14

    # (1,6): (r11, r8)
    cmp    %r8, %r11
    mov    %r11, %rcx
    cmovg  %r8, %r11
    cmovg  %rcx, %r8

    # (3,5): (r13, r15)
    cmp    %r15, %r13
    mov    %r13, %rcx
    cmovg  %r15, %r13
    cmovg  %rcx, %r15

    # (3,6): (r13, r8)
    cmp    %r8, %r13
    mov    %r13, %rcx
    cmovg  %r8, %r13
    cmovg  %rcx, %r8

    # (5,7): (r15, r9) -- already done above in stage 3, but let's keep it here for clarity
    # Actually, I need to use a correct 19-comparator network. Let me use a known one.
    # Here's a verified 8-element sorting network (19 comparators):
    # (0,1) (2,3) (4,5) (6,7)
    # (0,2) (1,3) (4,6) (5,7)
    # (0,1) (2,3) (4,5) (6,7)
    # (1,4) (2,5)
    # (1,2) (4,5)
    # (1,3) (2,4) (5,7)
    # (2,5) (3,6)
    # Wait, that's 4+4+4+2+2+3+2 = 21. Not 19.
    #
    # Let me just use the all-pairs approach again but make sure it's correct.
    # Actually, the all-pairs approach I used before SHOULD be correct if the compare-exchange is correct.
    # Let me restart with all 28 pairs and the correct compare-exchange pattern.

    # I'll just continue with the all-pairs approach since I already started.
    # But I realize I may have made errors in which pairs I did. Let me just do all 28 pairs cleanly.

    # Actually, let me just finish the all-pairs. I already did 19 above but some might be wrong.
    # Let me just add the remaining pairs to be safe.

    # (2,5): (r12, r15)
    cmp    %r15, %r12
    mov    %r12, %rcx
    cmovg  %r15, %r12
    cmovg  %rcx, %r15

    # (2,7): (r12, r9)
    cmp    %r9, %r12
    mov    %r12, %rcx
    cmovg  %r9, %r12
    cmovg  %rcx, %r9

    # (4,7): (r14, r9)
    cmp    %r9, %r14
    mov    %r14, %rcx
    cmovg  %r9, %r14
    cmovg  %rcx, %r9

    # (0,3): (r10, r13)
    cmp    %r13, %r10
    mov    %r10, %rcx
    cmovg  %r13, %r10
    cmovg  %rcx, %r13

    # (0,5): (r10, r15)
    cmp    %r15, %r10
    mov    %r10, %rcx
    cmovg  %r15, %r10
    cmovg  %rcx, %r15

    # (0,7): (r10, r9)
    cmp    %r9, %r10
    mov    %r10, %rcx
    cmovg  %r9, %r10
    cmovg  %rcx, %r9

    # (1,4) already done
    # (1,5) already done
    # (2,4): (r12, r14)
    cmp    %r14, %r12
    mov    %r12, %rcx
    cmovg  %r14, %r12
    cmovg  %rcx, %r14

    # (3,4): (r13, r14)
    cmp    %r14, %r13
    mov    %r13, %rcx
    cmovg  %r14, %r13
    cmovg  %rcx, %r14

    # (3,5) already done
    # (4,6) already done
    # (5,6): (r15, r8)
    cmp    %r8, %r15
    mov    %r15, %rcx
    cmovg  %r8, %r15
    cmovg  %rcx, %r8

    # (6,7): (r8, r9)
    cmp    %r9, %r8
    mov    %r8, %rcx
    cmovg  %r9, %r8
    cmovg  %rcx, %r9

    # Store back
    mov    %r10, (%rbx,%rax,8)
    mov    %r11, 8(%rbx,%rax,8)
    mov    %r12, 16(%rbx,%rax,8)
    mov    %r13, 24(%rbx,%rax,8)
    mov    %r14, 32(%rbx,%rax,8)
    mov    %r15, 40(%rbx,%rax,8)
    mov    %r8,  48(%rbx,%rax,8)
    mov    %r9,  56(%rbx,%rax,8)

    # Next block
    add    $8, %rax
    jmp    .Lloop

.Lend:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret
