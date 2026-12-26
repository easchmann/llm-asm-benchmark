    .text
    .globl sort8
    .type sort8, @function

# void sort8(long n, long *a)
# rdi = n, rsi = a
sort8:
    # Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # rcx = n/8
    mov %rdi, %rcx
    shr $3, %rcx

    # If n == 0, return
    test %rcx, %rcx
    jz done

loop_groups:
    # Load 8 longs into r8-r15
    mov 0(%rsi), %r8
    mov 8(%rsi), %r9
    mov 16(%rsi), %r10
    mov 24(%rsi), %r11
    mov 32(%rsi), %r12
    mov 40(%rsi), %r13
    mov 48(%rsi), %r14
    mov 56(%rsi), %r15

    # Sorting network (19 compare–exchange steps for 8 elements)
    # Step (0,1)
    cmp %r9, %r8
    jle 1f
    xchg %r8, %r9
1:
    # (2,3)
    cmp %r11, %r10
    jle 2f
    xchg %r10, %r11
2:
    # (4,5)
    cmp %r13, %r12
    jle 3f
    xchg %r12, %r13
3:
    # (6,7)
    cmp %r15, %r14
    jle 4f
    xchg %r14, %r15
4:
    # (0,2)
    cmp %r10, %r8
    jle 5f
    xchg %r8, %r10
5:
    # (1,3)
    cmp %r11, %r9
    jle 6f
    xchg %r9, %r11
6:
    # (4,6)
    cmp %r14, %r12
    jle 7f
    xchg %r12, %r14
7:
    # (5,7)
    cmp %r15, %r13
    jle 8f
    xchg %r13, %r15
8:
    # (1,2)
    cmp %r10, %r9
    jle 9f
    xchg %r9, %r10
9:
    # (5,6)
    cmp %r14, %r13
    jle 10f
    xchg %r13, %r14
10:
    # (0,4)
    cmp %r12, %r8
    jle 11f
    xchg %r8, %r12
11:
    # (1,5)
    cmp %r13, %r9
    jle 12f
    xchg %r9, %r13
12:
    # (2,6)
    cmp %r14, %r10
    jle 13f
    xchg %r10, %r14
13:
    # (3,7)
    cmp %r15, %r11
    jle 14f
    xchg %r11, %r15
14:
    # (2,4)
    cmp %r12, %r10
    jle 15f
    xchg %r10, %r12
15:
    # (3,5)
    cmp %r13, %r11
    jle 16f
    xchg %r11, %r13
16:
    # (1,2)
    cmp %r10, %r9
    jle 17f
    xchg %r9, %r10
17:
    # (3,4)
    cmp %r12, %r11
    jle 18f
    xchg %r11, %r12
18:
    # (5,6)
    cmp %r14, %r13
    jle 19f
    xchg %r13, %r14
19:
    # (0,1)
    cmp %r9, %r8
    jle 20f
    xchg %r8, %r9
20:
    # (2,3)
    cmp %r11, %r10
    jle 21f
    xchg %r10, %r11
21:
    # (4,5)
    cmp %r13, %r12
    jle 22f
    xchg %r12, %r13
22:
    # (6,7)
    cmp %r15, %r14
    jle 23f
    xchg %r14, %r15
23:
    # (3,4) final
    cmp %r12, %r11
    jle 24f
    xchg %r11, %r12
24:

    # Store back
    mov %r8, 0(%rsi)
    mov %r9, 8(%rsi)
    mov %r10, 16(%rsi)
    mov %r11, 24(%rsi)
    mov %r12, 32(%rsi)
    mov %r13, 40(%rsi)
    mov %r14, 48(%rsi)
    mov %r15, 56(%rsi)

    add $64, %rsi
    dec %rcx
    jnz loop_groups

done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size sort8, .-sort8
