    .text
    .globl sort8
    .type sort8, @function

# void sort8(long n, long *a)
# Sort each consecutive group of 8 elements ascending, in place.
# n is a positive multiple of 8.

# Uses only caller-saved registers (rax, rcx, rdx, rsi, rdi, r8-r11)
# plus callee-saved rbx and r12 (preserved via push/pop)

sort8:
    push    %rbx
    push    %r12

    xor     %rcx, %rcx              # i = 0

loop_start:
    cmp     %rdi, %rcx
    jge     done

    # Load 8 longs from a[i] into registers
    mov     (%rsi, %rcx, 8), %rax   # v0
    mov     8(%rsi, %rcx, 8), %rbx  # v1
    mov     16(%rsi, %rcx, 8), %rdx # v2
    mov     24(%rsi, %rcx, 8), %r8  # v3
    mov     32(%rsi, %rcx, 8), %r9  # v4
    mov     40(%rsi, %rcx, 8), %r10 # v5
    mov     48(%rsi, %rcx, 8), %r11 # v6
    mov     56(%rsi, %rcx, 8), %r12 # v7

    # Sorting network (19 compare-exchanges) for 8 elements
    # Phase 1: compare-exchanges (0,1), (2,3), (4,5), (6,7)
    cmp     %rbx, %rax
    jle     1f
    xchg    %rax, %rbx
1:
    cmp     %r8, %rdx
    jle     2f
    xchg    %rdx, %r8
2:
    cmp     %r10, %r9
    jle     3f
    xchg    %r9, %r10
3:
    cmp     %r12, %r11
    jle     4f
    xchg    %r11, %r12
4:
    # Phase 2: (0,2), (1,3), (4,6), (5,7)
    cmp     %rdx, %rax
    jle     5f
    xchg    %rax, %rdx
5:
    cmp     %r8, %rbx
    jle     6f
    xchg    %rbx, %r8
6:
    cmp     %r11, %r9
    jle     7f
    xchg    %r9, %r11
7:
    cmp     %r12, %r10
    jle     8f
    xchg    %r10, %r12
8:
    # Phase 3: (1,2), (5,6)
    cmp     %rdx, %rbx
    jle     9f
    xchg    %rbx, %rdx
9:
    cmp     %r11, %r10
    jle     10f
    xchg    %r10, %r11
10:
    # Phase 4: (0,4), (1,5), (2,6), (3,7)
    cmp     %r9, %rax
    jle     11f
    xchg    %rax, %r9
11:
    cmp     %r10, %rbx
    jle     12f
    xchg    %rbx, %r10
12:
    cmp     %r11, %rdx
    jle     13f
    xchg    %rdx, %r11
13:
    cmp     %r12, %r8
    jle     14f
    xchg    %r8, %r12
14:
    # Phase 5: (1,4), (2,4), (3,5), (3,6)
    cmp     %r9, %rbx
    jle     15f
    xchg    %rbx, %r9
15:
    cmp     %r9, %rdx
    jle     16f
    xchg    %rdx, %r9
16:
    cmp     %r10, %r8
    jle     17f
    xchg    %r8, %r10
17:
    cmp     %r11, %r8
    jle     18f
    xchg    %r8, %r11
18:
    # Phase 6: (2,5), (3,4)
    cmp     %r10, %rdx
    jle     19f
    xchg    %rdx, %r10
19:
    cmp     %r9, %r8
    jle     20f
    xchg    %r8, %r9
20:

    # Store sorted values back to memory
    mov     %rax, (%rsi, %rcx, 8)
    mov     %rbx, 8(%rsi, %rcx, 8)
    mov     %rdx, 16(%rsi, %rcx, 8)
    mov     %r8, 24(%rsi, %rcx, 8)
    mov     %r9, 32(%rsi, %rcx, 8)
    mov     %r10, 40(%rsi, %rcx, 8)
    mov     %r11, 48(%rsi, %rcx, 8)
    mov     %r12, 56(%rsi, %rcx, 8)

    add     $8, %rcx
    jmp     loop_start

done:
    pop     %r12
    pop     %rbx
    ret
    .size sort8, .-sort8
