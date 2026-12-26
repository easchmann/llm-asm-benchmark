    .text
    .globl sort8

sort8:
    # System V: rdi = n, rsi = a
    # n is a positive multiple of 8
    
    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %rbp
    
    # Set up: rsi = pointer to current group, r12 = number of groups remaining
    movq %rsi, %rsi          # rsi already points to a
    movq %rdi, %r12
    shrq $3, %r12            # number of 8-element groups

    .Lgroup_loop:
        testq %r12, %r12
        je .Lall_done

        # Load 8 elements from current group (pointed to by rsi)
        movq 0*8(%rsi), %r13
        movq 1*8(%rsi), %r14
        movq 2*8(%rsi), %r15
        movq 3*8(%rsi), %r8
        movq 4*8(%rsi), %r9
        movq 5*8(%rsi), %r10
        movq 6*8(%rsi), %r11
        movq 7*8(%rsi), %rbp

        # Compare-exchange network, 19 steps
        # Each: if elem[i] > elem[j], swap

        # (0,1): r13, r14
        movq %r13, %rax
        cmpq %r14, %rax
        jle .Lskip1
        movq %r14, %r13
        movq %rax, %r14
.Lskip1:

        # (2,3): r15, r8
        movq %r15, %rax
        cmpq %r8, %rax
        jle .Lskip2
        movq %r8, %r15
        movq %rax, %r8
.Lskip2:

        # (4,5): r9, r10
        movq %r9, %rax
        cmpq %r10, %rax
        jle .Lskip3
        movq %r10, %r9
        movq %rax, %r10
.Lskip3:

        # (6,7): r11, rbp
        movq %r11, %rax
        cmpq %rbp, %rax
        jle .Lskip4
        movq %rbp, %r11
        movq %rax, %rbp
.Lskip4:

        # (0,2): r13, r15
        movq %r13, %rax
        cmpq %r15, %rax
        jle .Lskip5
        movq %r15, %r13
        movq %rax, %r15
.Lskip5:

        # (1,3): r14, r8
        movq %r14, %rax
        cmpq %r8, %rax
        jle .Lskip6
        movq %r8, %r14
        movq %rax, %r8
.Lskip6:

        # (4,6): r9, r11
        movq %r9, %rax
        cmpq %r11, %rax
        jle .Lskip7
        movq %r11, %r9
        movq %rax, %r11
.Lskip7:

        # (5,7): r10, rbp
        movq %r10, %rax
        cmpq %rbp, %rax
        jle .Lskip8
        movq %rbp, %r10
        movq %rax, %rbp
.Lskip8:

        # (1,2): r14, r15
        movq %r14, %rax
        cmpq %r15, %rax
        jle .Lskip9
        movq %r15, %r14
        movq %rax, %r15
.Lskip9:

        # (5,6): r10, r11
        movq %r10, %rax
        cmpq %r11, %rax
        jle .Lskip10
        movq %r11, %r10
        movq %rax, %r11
.Lskip10:

        # (0,4): r13, r9
        movq %r13, %rax
        cmpq %r9, %rax
        jle .Lskip11
        movq %r9, %r13
        movq %rax, %r9
.Lskip11:

        # (3,7): r8, rbp
        movq %r8, %rax
        cmpq %rbp, %rax
        jle .Lskip12
        movq %rbp, %r8
        movq %rax, %rbp
.Lskip12:

        # (1,5): r14, r10
        movq %r14, %rax
        cmpq %r10, %rax
        jle .Lskip13
        movq %r10, %r14
        movq %rax, %r10
.Lskip13:

        # (2,6): r15, r11
        movq %r15, %rax
        cmpq %r11, %rax
        jle .Lskip14
        movq %r11, %r15
        movq %rax, %r11
.Lskip14:

        # (1,4): r14, r9
        movq %r14, %rax
        cmpq %r9, %rax
        jle .Lskip15
        movq %r9, %r14
        movq %rax, %r9
.Lskip15:

        # (3,6): r8, r11
        movq %r8, %rax
        cmpq %r11, %rax
        jle .Lskip16
        movq %r11, %r8
        movq %rax, %r11
.Lskip16:

        # (2,4): r15, r9
        movq %r15, %rax
        cmpq %r9, %rax
        jle .Lskip17
        movq %r9, %r15
        movq %rax, %r9
.Lskip17:

        # (3,5): r8, r10
        movq %r8, %rax
        cmpq %r10, %rax
        jle .Lskip18
        movq %r10, %r8
        movq %rax, %r10
.Lskip18:

        # (3,4): r8, r9
        movq %r8, %rax
        cmpq %r9, %rax
        jle .Lskip19
        movq %r9, %r8
        movq %rax, %r9
.Lskip19:

        # Store 8 sorted elements back
        movq %r13, 0*8(%rsi)
        movq %r14, 1*8(%rsi)
        movq %r15, 2*8(%rsi)
        movq %r8,  3*8(%rsi)
        movq %r9,  4*8(%rsi)
        movq %r10, 5*8(%rsi)
        movq %r11, 6*8(%rsi)
        movq %rbp, 7*8(%rsi)

        # Advance to next group
        addq $64, %rsi
        decq %r12
        jmp .Lgroup_loop

.Lall_done:
    popq %rbp
    popq %rbx
    ret
