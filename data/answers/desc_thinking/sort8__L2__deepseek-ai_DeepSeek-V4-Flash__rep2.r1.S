    .text
    .globl sort8
sort8:
    # rdi = n, rsi = a
    # sort each block of 8 longs independently

    xor     %rcx, %rcx              # byte offset into array

loop_blocks:
    lea     (%rsi,%rcx), %r10       # pointer to current block

    # Load 8 longs into 8 registers
    movq     0(%r10), %rax
    movq     8(%r10), %rbx
    movq    16(%r10), %rcx
    movq    24(%r10), %rdx
    movq    32(%r10), %r8
    movq    40(%r10), %r9
    movq    48(%r10), %r11
    movq    56(%r10), %r15

    # ---- sorting network: 19 comparators for 8 elements ----
    # (0,1)
    cmp     %rbx, %rax
    jle     1f
    xchg    %rax, %rbx
1:
    # (2,3)
    cmp     %rcx, %rdx
    jle     2f
    xchg    %rdx, %rcx
2:
    # (4,5)
    cmp     %r9, %r8
    jle     3f
    xchg    %r8, %r9
3:
    # (6,7)
    cmp     %r15, %r11
    jle     4f
    xchg    %r11, %r15
4:
    # (0,2)
    cmp     %rcx, %rax
    jle     5f
    xchg    %rax, %rcx
5:
    # (1,3)
    cmp     %rdx, %rbx
    jle     6f
    xchg    %rbx, %rdx
6:
    # (4,6)
    cmp     %r11, %r8
    jle     7f
    xchg    %r8, %r11
7:
    # (5,7)
    cmp     %r15, %r9
    jle     8f
    xchg    %r9, %r15
8:
    # (2,4)
    cmp     %r8, %rcx
    jle     9f
    xchg    %rcx, %r8
9:
    # (3,5)
    cmp     %r9, %rdx
    jle     10f
    xchg    %rdx, %r9
10:
    # (1,4)
    cmp     %r8, %rbx
    jle     11f
    xchg    %rbx, %r8
11:
    # (3,6)
    cmp     %r11, %rdx
    jle     12f
    xchg    %rdx, %r11
12:
    # (1,2)
    cmp     %rcx, %rbx
    jle     13f
    xchg    %rbx, %rcx
13:
    # (3,4)
    cmp     %r8, %rdx
    jle     14f
    xchg    %rdx, %r8
14:
    # (5,6)
    cmp     %r11, %r9
    jle     15f
    xchg    %r9, %r11
15:
    # (2,3)
    cmp     %rcx, %rdx
    jle     16f
    xchg    %rdx, %rcx
16:
    # (4,5)
    cmp     %r9, %r8
    jle     17f
    xchg    %r8, %r9
17:
    # (1,2)
    cmp     %rcx, %rbx
    jle     18f
    xchg    %rbx, %rcx
18:
    # (3,4)
    cmp     %r8, %rdx
    jle     19f
    xchg    %rdx, %r8
19:
    # (5,6)
    cmp     %r11, %r9
    jle     20f
    xchg    %r9, %r11
20:
    # (2,3)
    cmp     %rcx, %rdx
    jle     21f
    xchg    %rdx, %rcx
21:
    # (4,5)
    cmp     %r9, %r8
    jle     22f
    xchg    %r8, %r9
22:
    # (3,4)
    cmp     %r8, %rdx
    jle     23f
    xchg    %rdx, %r8
23:

    # Store back
    movq    %rax,  0(%r10)
    movq    %rbx,  8(%r10)
    movq    %rcx, 16(%r10)
    movq    %rdx, 24(%r10)
    movq    %r8,  32(%r10)
    movq    %r9,  40(%r10)
    movq    %r11, 48(%r10)
    movq    %r15, 56(%r10)

    # Advance to next block
    addq    $64, %r10
    subq    $64, %rdi
    jnz     loop_blocks

    ret
