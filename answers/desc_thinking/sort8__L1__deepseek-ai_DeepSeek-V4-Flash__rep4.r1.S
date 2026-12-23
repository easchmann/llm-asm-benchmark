    .text
    .globl sort8
    .type sort8, @function

sort8:
    # Function: void sort8(long n, long *a)
    # rdi = n, rsi = a

    # We process groups of 8, so we need n/8 iterations
    mov     %rdi, %rcx
    shr     $3, %rcx              # rcx = n/8

    # Process each group
group_loop:
    # Load 8 elements into registers (use r8-r15 as scratch)
    mov     (%rsi), %rax
    mov     8(%rsi), %rbx
    mov     16(%rsi), %rcx
    mov     24(%rsi), %rdx
    mov     32(%rsi), %r8
    mov     40(%rsi), %r9
    mov     48(%rsi), %r10
    mov     56(%rsi), %r11

    # Sorting network: 28 comparisons (optimal for 8 elements)
    # Compare-and-swap (0,1)
    cmp     %rbx, %rax
    jle     1f
    xchg    %rax, %rbx
1:
    # Compare-and-swap (2,3)
    cmp     %rdx, %rcx
    jle     2f
    xchg    %rcx, %rdx
2:
    # Compare-and-swap (4,5)
    cmp     %r9, %r8
    jle     3f
    xchg    %r8, %r9
3:
    # Compare-and-swap (6,7)
    cmp     %r11, %r10
    jle     4f
    xchg    %r10, %r11
4:
    # Compare-and-swap (0,2)
    cmp     %rcx, %rax
    jle     5f
    xchg    %rax, %rcx
5:
    # Compare-and-swap (1,3)
    cmp     %rdx, %rbx
    jle     6f
    xchg    %rbx, %rdx
6:
    # Compare-and-swap (4,6)
    cmp     %r10, %r8
    jle     7f
    xchg    %r8, %r10
7:
    # Compare-and-swap (5,7)
    cmp     %r11, %r9
    jle     8f
    xchg    %r9, %r11
8:
    # Compare-and-swap (0,4)
    cmp     %r8, %rax
    jle     9f
    xchg    %rax, %r8
9:
    # Compare-and-swap (1,5)
    cmp     %r9, %rbx
    jle     10f
    xchg    %rbx, %r9
10:
    # Compare-and-swap (2,6)
    cmp     %r10, %rcx
    jle     11f
    xchg    %rcx, %r10
11:
    # Compare-and-swap (3,7)
    cmp     %r11, %rdx
    jle     12f
    xchg    %rdx, %r11
12:
    # Compare-and-swap (1,2)
    cmp     %rcx, %rbx
    jle     13f
    xchg    %rbx, %rcx
13:
    # Compare-and-swap (3,4)
    cmp     %r8, %rdx
    jle     14f
    xchg    %rdx, %r8
14:
    # Compare-and-swap (5,6)
    cmp     %r10, %r9
    jle     15f
    xchg    %r9, %r10
15:
    # Compare-and-swap (1,4)
    cmp     %r8, %rbx
    jle     16f
    xchg    %rbx, %r8
16:
    # Compare-and-swap (2,5)
    cmp     %r9, %rcx
    jle     17f
    xchg    %rcx, %r9
17:
    # Compare-and-swap (3,6)
    cmp     %r10, %rdx
    jle     18f
    xchg    %rdx, %r10
18:
    # Compare-and-swap (2,3)
    cmp     %rdx, %rcx
    jle     19f
    xchg    %rcx, %rdx
19:
    # Compare-and-swap (4,5)
    cmp     %r9, %r8
    jle     20f
    xchg    %r8, %r9
20:
    # Compare-and-swap (1,2)
    cmp     %rcx, %rbx
    jle     21f
    xchg    %rbx, %rcx
21:
    # Compare-and-swap (3,4)
    cmp     %r8, %rdx
    jle     22f
    xchg    %rdx, %r8
22:
    # Compare-and-swap (5,6)
    cmp     %r10, %r9
    jle     23f
    xchg    %r9, %r10
23:
    # Compare-and-swap (0,1)
    cmp     %rbx, %rax
    jle     24f
    xchg    %rax, %rbx
24:
    # Compare-and-swap (2,3)
    cmp     %rdx, %rcx
    jle     25f
    xchg    %rcx, %rdx
25:
    # Compare-and-swap (4,5)
    cmp     %r9, %r8
    jle     26f
    xchg    %r8, %r9
26:
    # Compare-and-swap (6,7)
    cmp     %r11, %r10
    jle     27f
    xchg    %r10, %r11
27:
    # Compare-and-swap (2,4)
    cmp     %r8, %rcx
    jle     28f
    xchg    %rcx, %r8
28:
    # Compare-and-swap (3,5)
    cmp     %r9, %rdx
    jle     29f
    xchg    %rdx, %r9
29:

    # Store sorted results back to memory
    mov     %rax, (%rsi)
    mov     %rbx, 8(%rsi)
    mov     %rcx, 16(%rsi)
    mov     %rdx, 24(%rsi)
    mov     %r8, 32(%rsi)
    mov     %r9, 40(%rsi)
    mov     %r10, 48(%rsi)
    mov     %r11, 56(%rsi)

    # Advance to next group
    add     $64, %rsi
    dec     %rdi  # This will be n/8; use rdi for loop counter
    jnz     group_loop

    ret
    .size sort8, .-sort8
