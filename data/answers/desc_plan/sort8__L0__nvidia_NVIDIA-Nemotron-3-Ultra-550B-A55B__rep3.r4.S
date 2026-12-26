.section .text
.globl sort8
.type sort8, @function

# void sort8(long n, long *a)
# n in %rdi, a in %rsi
# n is a positive multiple of 8.
sort8:
    # Save callee-saved registers used for data
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rcx            # chunk counter
    shr     $3, %rcx              # rcx = n / 8
    test    %rcx, %rcx
    jz      .Lexit

.Lchunk_loop:
    # Load 8 elements into registers
    mov     (%rsi), %r8           # index 0
    mov     8(%rsi), %r9          # index 1
    mov     16(%rsi), %r10        # index 2
    mov     24(%rsi), %r11        # index 3
    mov     32(%rsi), %r12        # index 4
    mov     40(%rsi), %r13        # index 5
    mov     48(%rsi), %r14        # index 6
    mov     56(%rsi), %r15        # index 7

    # ------------------------------------------------------------
    # Sorting network: 19 comparators
    # Each comparator: if (reg_i > reg_j) swap(reg_i, reg_j)
    # Implemented with conditional moves using %rax as temporary.
    # cmp A,B sets flags for B-A.  cmovl triggers when A>B (B-A<0).
    # ------------------------------------------------------------

    # 0: {0,1} -> %r8, %r9
    mov %r8, %rax
    cmp %r8, %r9
    cmovl %r9, %r8
    cmovl %rax, %r9

    # 1: {2,3} -> %r10, %r11
    mov %r10, %rax
    cmp %r10, %r11
    cmovl %r11, %r10
    cmovl %rax, %r11

    # 2: {4,5} -> %r12, %r13
    mov %r12, %rax
    cmp %r12, %r13
    cmovl %r13, %r12
    cmovl %rax, %r13

    # 3: {6,7} -> %r14, %r15
    mov %r14, %rax
    cmp %r14, %r15
    cmovl %r15, %r14
    cmovl %rax, %r15

    # 4: {0,2} -> %r8, %r10
    mov %r8, %rax
    cmp %r8, %r10
    cmovl %r10, %r8
    cmovl %rax, %r10

    # 5: {1,3} -> %r9, %r11
    mov %r9, %rax
    cmp %r9, %r11
    cmovl %r11, %r9
    cmovl %rax, %r11

    # 6: {4,6} -> %r12, %r14
    mov %r12, %rax
    cmp %r12, %r14
    cmovl %r14, %r12
    cmovl %rax, %r14

    # 7: {5,7} -> %r13, %r15
    mov %r13, %rax
    cmp %r13, %r15
    cmovl %r15, %r13
    cmovl %rax, %r15

    # 8: {1,2} -> %r9, %r10
    mov %r9, %rax
    cmp %r9, %r10
    cmovl %r10, %r9
    cmovl %rax, %r10

    # 9: {5,6} -> %r13, %r14
    mov %r13, %rax
    cmp %r13, %r14
    cmovl %r14, %r13
    cmovl %rax, %r14

    # 10: {0,4} -> %r8, %r12
    mov %r8, %rax
    cmp %r8, %r12
    cmovl %r12, %r8
    cmovl %rax, %r12

    # 11: {3,7} -> %r11, %r15
    mov %r11, %rax
    cmp %r11, %r15
    cmovl %r15, %r11
    cmovl %rax, %r15

    # 12: {1,5} -> %r9, %r13
    mov %r9, %rax
    cmp %r9, %r13
    cmovl %r13, %r9
    cmovl %rax, %r13

    # 13: {2,6} -> %r10, %r14
    mov %r10, %rax
    cmp %r10, %r14
    cmovl %r14, %r10
    cmovl %rax, %r14

    # 14: {1,4} -> %r9, %r12
    mov %r9, %rax
    cmp %r9, %r12
    cmovl %r12, %r9
    cmovl %rax, %r12

    # 15: {3,6} -> %r11, %r14
    mov %r11, %rax
    cmp %r11, %r14
    cmovl %r14, %r11
    cmovl %rax, %r14

    # 16: {2,4} -> %r10, %r12
    mov %r10, %rax
    cmp %r10, %r12
    cmovl %r12, %r10
    cmovl %rax, %r12

    # 17: {3,5} -> %r11, %r13
    mov %r11, %rax
    cmp %r11, %r13
    cmovl %r13, %r11
    cmovl %rax, %r13

    # 18: {3,4} -> %r11, %r12
    mov %r11, %rax
    cmp %r11, %r12
    cmovl %r12, %r11
    cmovl %rax, %r12

    # ------------------------------------------------------------
    # Store sorted chunk back to memory
    # ------------------------------------------------------------
    mov %r8, (%rsi)
    mov %r9, 8(%rsi)
    mov %r10, 16(%rsi)
    mov %r11, 24(%rsi)
    mov %r12, 32(%rsi)
    mov %r13, 40(%rsi)
    mov %r14, 48(%rsi)
    mov %r15, 56(%rsi)

    # Next chunk
    add     $64, %rsi
    dec     %rcx
    jnz     .Lchunk_loop

.Lexit:
    # Restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret

.size sort8, .-sort8
