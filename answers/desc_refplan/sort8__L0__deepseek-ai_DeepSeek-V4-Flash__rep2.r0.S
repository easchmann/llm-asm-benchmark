.globl sort8
.text

sort8:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp

    # rdi = n (positive multiple of 8)
    # rsi = a
    movq %rdi, %rcx          # will use rcx as loop counter for groups
    shrq $3, %rcx            # number of groups = n / 8

group_loop:
    testq %rcx, %rcx
    jz done

    # Load 8 elements into rax, rdx, r8, r9, r10, r11, rbx, rbp
    movq 0(%rsi), %rax       # v[0]
    movq 8(%rsi), %rdx       # v[1]
    movq 16(%rsi), %r8       # v[2]
    movq 24(%rsi), %r9       # v[3]
    movq 32(%rsi), %r10      # v[4]
    movq 40(%rsi), %r11      # v[5]
    movq 48(%rsi), %rbx      # v[6]
    movq 56(%rsi), %rbp      # v[7]

    # 19 compare-exchange steps
    # Step 0: (0,1)
    movq %rax, %r14
    cmpq %rdx, %rax
    cmovgq %rdx, %rax
    cmovgq %r14, %rdx

    # Step 1: (2,3)
    movq %r8, %r14
    cmpq %r9, %r8
    cmovgq %r9, %r8
    cmovgq %r14, %r9

    # Step 2: (4,5)
    movq %r10, %r14
    cmpq %r11, %r10
    cmovgq %r11, %r10
    cmovgq %r14, %r11

    # Step 3: (6,7)
    movq %rbx, %r14
    cmpq %rbp, %rbx
    cmovgq %rbp, %rbx
    cmovgq %r14, %rbp

    # Step 4: (0,2)
    movq %rax, %r14
    cmpq %r8, %rax
    cmovgq %r8, %rax
    cmovgq %r14, %r8

    # Step 5: (1,3)
    movq %rdx, %r14
    cmpq %r9, %rdx
    cmovgq %r9, %rdx
    cmovgq %r14, %r9

    # Step 6: (4,6)
    movq %r10, %r14
    cmpq %rbx, %r10
    cmovgq %rbx, %r10
    cmovgq %r14, %rbx

    # Step 7: (5,7)
    movq %r11, %r14
    cmpq %rbp, %r11
    cmovgq %rbp, %r11
    cmovgq %r14, %rbp

    # Step 8: (1,2)
    movq %rdx, %r14
    cmpq %r8, %rdx
    cmovgq %r8, %rdx
    cmovgq %r14, %r8

    # Step 9: (5,6)
    movq %r11, %r14
    cmpq %rbx, %r11
    cmovgq %rbx, %r11
    cmovgq %r14, %rbx

    # Step 10: (0,4)
    movq %rax, %r14
    cmpq %r10, %rax
    cmovgq %r10, %rax
    cmovgq %r14, %r10

    # Step 11: (3,7)
    movq %r9, %r14
    cmpq %rbp, %r9
    cmovgq %rbp, %r9
    cmovgq %r14, %rbp

    # Step 12: (1,5)
    movq %rdx, %r14
    cmpq %r11, %rdx
    cmovgq %r11, %rdx
    cmovgq %r14, %r11

    # Step 13: (2,6)
    movq %r8, %r14
    cmpq %rbx, %r8
    cmovgq %rbx, %r8
    cmovgq %r14, %rbx

    # Step 14: (1,4)
    movq %rdx, %r14
    cmpq %r10, %rdx
    cmovgq %r10, %rdx
    cmovgq %r14, %r10

    # Step 15: (3,6)
    movq %r9, %r14
    cmpq %rbx, %r9
    cmovgq %rbx, %r9
    cmovgq %r14, %rbx

    # Step 16: (2,4)
    movq %r8, %r14
    cmpq %r10, %r8
    cmovgq %r10, %r8
    cmovgq %r14, %r10

    # Step 17: (3,5)
    movq %r9, %r14
    cmpq %r11, %r9
    cmovgq %r11, %r9
    cmovgq %r14, %r11

    # Step 18: (3,4)
    movq %r9, %r14
    cmpq %r10, %r9
    cmovgq %r10, %r9
    cmovgq %r14, %r10

    # Store back
    movq %rax, 0(%rsi)
    movq %rdx, 8(%rsi)
    movq %r8,  16(%rsi)
    movq %r9,  24(%rsi)
    movq %r10, 32(%rsi)
    movq %r11, 40(%rsi)
    movq %rbx, 48(%rsi)
    movq %rbp, 56(%rsi)

    # Advance pointer and decrement counter
    addq $64, %rsi
    decq %rcx
    jmp group_loop

done:
    popq %rbp
    popq %rbx
    ret
