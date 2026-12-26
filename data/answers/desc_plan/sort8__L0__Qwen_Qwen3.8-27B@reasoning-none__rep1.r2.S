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
    pushq   %r9

    # %rdi = n, %rsi = a
    movq    %rdi, %r8       # r8 = n
    movq    %rsi, %rbx      # rbx = a (base pointer)
    shrq    $3, %r8         # r8 = n / 8 (number of groups)

    testq   %r8, %r8
    jle     .Lsort8_end

.Lsort8_loop:
    # Load 8 elements into registers
    # v[0] -> %r12
    # v[1] -> %r13
    # v[2] -> %r14
    # v[3] -> %r15
    # v[4] -> %rdx
    # v[5] -> %rdi
    # v[6] -> %rcx
    # v[7] -> %r9

    movq    0(%rbx),  %r12
    movq    8(%rbx),  %r13
    movq    16(%rbx), %r14
    movq    24(%rbx), %r15
    movq    32(%rbx), %rdx
    movq    40(%rbx), %rdi
    movq    48(%rbx), %rcx
    movq    56(%rbx), %r9

    # Comparator Network
    # Each comparator (i, j) ensures v[i] <= v[j] after the step.
    # Pattern:
    #   cmpq  %ri, %rj
    #   cmovgq %rj, %ri   # if v[i] > v[j], v[i] = v[j] (min)
    #   cmovlq %ri, %rj   # if v[i] < v[j] (original), v[j] = v[i] (max)
    # Note: cmovl uses the flags from cmp. If v[i] < v[j], then v[j] should become v[i].
    # Wait, the previous logic was:
    #   cmp a, b
    #   cmovg b, a  (if a > b, a = b)
    #   cmovge a, b (if a >= b, b = a) -> This was slightly off in the plan, let's re-verify.
    
    # Correct branchless min/max swap for registers A and B:
    # We want: A_new = min(A_old, B_old), B_new = max(A_old, B_old)
    # 
    # Option 1:
    #   mov A, T
    #   cmp A, B
    #   cmovg B, A   # If A > B, A = B
    #   cmovl T, B   # If A < B, B = T (which is A_old). If A == B, no change. If A > B, B stays B.
    #   But we don't want to use a temp if we can avoid it? 
    #   Actually, we can do:
    #   cmp A, B
    #   cmovg B, A   # If A > B, A becomes B.
    #   # Now if A > B was true, A = B_old, B = B_old. We need B = A_old.
    #   # If A <= B was true, A = A_old, B = B_old. We need B = B_old.
    #   This doesn't work in 2 instructions without a temp or complex logic.
    
    # Let's stick to the 2-instruction sequence with a temporary register.
    # We have many registers. Let's use %rax as a temporary for the swap source.
    
    # Comparator 0: (0, 1) -> r12, r13
    movq    %r12, %rax
    cmpq    %r12, %r13
    cmovgq  %r13, %r12   # if r12 > r13, r12 = r13
    cmovlq  %rax, %r13   # if r12 (orig) < r13, r13 = rax (r12 orig)

    # Comparator 1: (2, 3) -> r14, r15
    movq    %r14, %rax
    cmpq    %r14, %r15
    cmovgq  %r15, %r14
    cmovlq  %rax, %r15

    # Comparator 2: (4, 5) -> rdx, rdi
    movq    %rdx, %rax
    cmpq    %rdx, %rdi
    cmovgq  %rdi, %rdx
    cmovlq  %rax, %rdi

    # Comparator 3: (6, 7) -> rcx, r9
    movq    %rcx, %rax
    cmpq    %rcx, %r9
    cmovgq  %r9, %rcx
    cmovlq  %rax, %r9

    # Comparator 4: (0, 2) -> r12, r14
    movq    %r12, %rax
    cmpq    %r12, %r14
    cmovgq  %r14, %r12
    cmovlq  %rax, %r14

    # Comparator 5: (1, 3) -> r13, r15
    movq    %r13, %rax
    cmpq    %r13, %r15
    cmovgq  %r15, %r13
    cmovlq  %rax, %r15

    # Comparator 6: (4, 6) -> rdx, rcx
    movq    %rdx, %rax
    cmpq    %rdx, %rcx
    cmovgq  %rcx, %rdx
    cmovlq  %rax, %rcx

    # Comparator 7: (5, 7) -> rdi, r9
    movq    %rdi, %rax
    cmpq    %rdi, %r9
    cmovgq  %r9, %rdi
    cmovlq  %rax, %r9

    # Comparator 8: (1, 2) -> r13, r14
    movq    %r13, %rax
    cmpq    %r13, %r14
    cmovgq  %r14, %r13
    cmovlq  %rax, %r14

    # Comparator 9: (5, 6) -> rdi, rcx
    movq    %rdi, %rax
    cmpq    %rdi, %rcx
    cmovgq  %rcx, %rdi
    cmovlq  %rax, %rcx

    # Comparator 10: (0, 4) -> r12, rdx
    movq    %r12, %rax
    cmpq    %r12, %rdx
    cmovgq  %rdx, %r12
    cmovlq  %rax, %rdx

    # Comparator 11: (3, 7) -> r15, r9
    movq    %r15, %rax
    cmpq    %r15, %r9
    cmovgq  %r9, %r15
    cmovlq  %rax, %r9

    # Comparator 12: (1, 5) -> r13, rdi
    movq    %r13, %rax
    cmpq    %r13, %rdi
    cmovgq  %rdi, %r13
    cmovlq  %rax, %rdi

    # Comparator 13: (2, 6) -> r14, rcx
    movq    %r14, %rax
    cmpq    %r14, %rcx
    cmovgq  %rcx, %r14
    cmovlq  %rax, %rcx

    # Comparator 14: (1, 4) -> r13, rdx
    movq    %r13, %rax
    cmpq    %r13, %rdx
    cmovgq  %rdx, %r13
    cmovlq  %rax, %rdx

    # Comparator 15: (3, 6) -> r15, rcx
    movq    %r15, %rax
    cmpq    %r15, %rcx
    cmovgq  %rcx, %r15
    cmovlq  %rax, %rcx

    # Comparator 16: (2, 4) -> r14, rdx
    movq    %r14, %rax
    cmpq    %r14, %rdx
    cmovgq  %rdx, %r14
    cmovlq  %rax, %rdx

    # Comparator 17: (3, 5) -> r15, rdi
    movq    %r15, %rax
    cmpq    %r15, %rdi
    cmovgq  %rdi, %r15
    cmovlq  %rax, %rdi

    # Comparator 18: (3, 4) -> r15, rdx
    movq    %r15, %rax
    cmpq    %r15, %rdx
    cmovgq  %rdx, %r15
    cmovlq  %rax, %rdx

    # Store results back
    movq    %r12, 0(%rbx)
    movq    %r13, 8(%rbx)
    movq    %r14, 16(%rbx)
    movq    %r15, 24(%rbx)
    movq    %rdx, 32(%rbx)
    movq    %rdi, 40(%rbx)
    movq    %rcx, 48(%rbx)
    movq    %r9,  56(%rbx)

    # Advance pointer and decrement counter
    addq    $64, %rbx
    decq    %r8
    testq   %r8, %r8
    jne     .Lsort8_loop

.Lsort8_end:
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size sort8, .-sort8
