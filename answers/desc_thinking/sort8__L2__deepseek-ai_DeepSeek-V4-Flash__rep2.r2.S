    .text
    .globl sort8
sort8:
    # rdi = n, rsi = a
    # Sort each block of 8 longs independently
    
    # Save callee-saved registers we use
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # Use rbp as the block counter (number of blocks remaining)
    mov     %rdi, %rbp
    shr     $3, %rbp            # n/8 blocks
    
    # Use rbx as the byte offset into the array
    xor     %rbx, %rbx
    
loop_blocks:
    lea     (%rsi,%rbx), %r10   # pointer to current block
    
    # Load 8 longs
    movq     0(%r10), %rax
    movq     8(%r10), %rcx
    movq    16(%r10), %rdx
    movq    24(%r10), %r8
    movq    32(%r10), %r9
    movq    40(%r10), %r11
    movq    48(%r10), %r12
    movq    56(%r10), %r13
    
    # Sorting network (19 comparators for 8 elements)
    # (0,1)
    cmp     %rcx, %rax
    jle     1f
    xchg    %rax, %rcx
1:
    # (2,3)
    cmp     %r8, %rdx
    jle     2f
    xchg    %rdx, %r8
2:
    # (4,5)
    cmp     %r11, %r9
    jle     3f
    xchg    %r9, %r11
3:
    # (6,7)
    cmp     %r13, %r12
    jle     4f
    xchg    %r12, %r13
4:
    # (0,2)
    cmp     %rdx, %rax
    jle     5f
    xchg    %rax, %rdx
5:
    # (1,3)
    cmp     %r8, %rcx
    jle     6f
    xchg    %rcx, %r8
6:
    # (4,6)
    cmp     %r12, %r9
    jle     7f
    xchg    %r9, %r12
7:
    # (5,7)
    cmp     %r13, %r11
    jle     8f
    xchg    %r11, %r13
8:
    # (2,4)
    cmp     %r9, %rdx
    jle     9f
    xchg    %rdx, %r9
9:
    # (3,5)
    cmp     %r11, %r8
    jle     10f
    xchg    %r8, %r11
10:
    # (1,4)
    cmp     %r9, %rcx
    jle     11f
    xchg    %rcx, %r9
11:
    # (3,6)
    cmp     %r12, %r8
    jle     12f
    xchg    %r8, %r12
12:
    # (1,2)
    cmp     %rdx, %rcx
    jle     13f
    xchg    %rcx, %rdx
13:
    # (3,4)
    cmp     %r9, %r8
    jle     14f
    xchg    %r8, %r9
14:
    # (5,6)
    cmp     %r12, %r11
    jle     15f
    xchg    %r11, %r12
15:
    # (2,3)
    cmp     %r8, %rdx
    jle     16f
    xchg    %rdx, %r8
16:
    # (4,5)
    cmp     %r11, %r9
    jle     17f
    xchg    %r9, %r11
17:
    # (1,2)
    cmp     %rdx, %rcx
    jle     18f
    xchg    %rcx, %rdx
18:
    # (3,4)
    cmp     %r9, %r8
    jle     19f
    xchg    %r8, %r9
19:
    # (5,6)
    cmp     %r12, %r11
    jle     20f
    xchg    %r11, %r12
20:
    # (2,3)
    cmp     %r8, %rdx
    jle     21f
    xchg    %rdx, %r8
21:
    # (4,5)
    cmp     %r11, %r9
    jle     22f
    xchg    %r9, %r11
22:
    # (3,4)
    cmp     %r9, %r8
    jle     23f
    xchg    %r8, %r9
23:
    
    # Store back
    movq    %rax,  0(%r10)
    movq    %rcx,  8(%r10)
    movq    %rdx, 16(%r10)
    movq    %r8,  24(%r10)
    movq    %r9,  32(%r10)
    movq    %r11, 40(%r10)
    movq    %r12, 48(%r10)
    movq    %r13, 56(%r10)
    
    # Advance to next block
    addq    $64, %rbx
    dec     %rbp
    jnz     loop_blocks
    
    # Restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    
    ret
