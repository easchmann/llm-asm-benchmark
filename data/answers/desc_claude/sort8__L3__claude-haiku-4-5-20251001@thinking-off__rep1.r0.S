.globl sort8
.type sort8, @function

sort8:
    # rdi = n (number of elements)
    # rsi = *a (pointer to array)
    
    # We need to sort each consecutive group of 8 elements
    # Process n/8 groups of 8 elements each
    
    test %rdi, %rdi
    jz .done
    
    xor %rcx, %rcx          # rcx = group index (0 to n/8-1)
    
.group_loop:
    cmp %rcx, %rdi
    jle .done
    
    # Load 8 longs into ymm registers
    # Group starts at a + rcx*8
    mov %rcx, %rax
    shl $6, %rax            # rax = rcx * 64 (rcx * 8 * 8 bytes)
    add %rsi, %rax          # rax points to start of group
    
    # Load 8 64-bit signed integers
    # We'll use AVX2 to load them
    # vpinsrq can insert 64-bit values
    
    # Load first 4 values into ymm0
    mov 0(%rax), %r8
    mov 8(%rax), %r9
    mov 16(%rax), %r10
    mov 24(%rax), %r11
    
    # Load next 4 values
    mov 32(%rax), %r12
    mov 40(%rax), %r13
    mov 48(%rax), %r14
    mov 56(%rax), %r15
    
    # Now sort these 8 values using a bitonic sort approach
    # We'll use comparisons and conditional moves
    
    # Stage 1: Compare and swap pairs
    # Compare r8, r9
    cmp %r9, %r8
    cmovg %r9, %r8
    cmovg %r9, %r8
    jng 1f
    xchg %r8, %r9
1:
    # Compare r10, r11
    cmp %r11, %r10
    jng 2f
    xchg %r10, %r11
2:
    # Compare r12, r13
    cmp %r13, %r12
    jng 3f
    xchg %r12, %r13
3:
    # Compare r14, r15
    cmp %r15, %r14
    jng 4f
    xchg %r14, %r15
4:
    # Stage 2: Compare across pairs
    # Compare r8, r10
    cmp %r10, %r8
    jng 5f
    xchg %r8, %r10
5:
    # Compare r9, r11
    cmp %r11, %r9
    jng 6f
    xchg %r9, %r11
6:
    # Compare r12, r14
    cmp %r14, %r12
    jng 7f
    xchg %r12, %r14
7:
    # Compare r13, r15
    cmp %r15, %r13
    jng 8f
    xchg %r13, %r15
8:
    # Stage 3: Compare within pairs again
    # Compare r8, r9
    cmp %r9, %r8
    jng 9f
    xchg %r8, %r9
9:
    # Compare r10, r11
    cmp %r11, %r10
    jng 10f
    xchg %r10, %r11
10:
    # Compare r12, r13
    cmp %r13, %r12
    jng 11f
    xchg %r12, %r13
11:
    # Compare r14, r15
    cmp %r15, %r14
    jng 12f
    xchg %r14, %r15
12:
    # Stage 4: Compare 4-element groups
    # Compare r8, r12
    cmp %r12, %r8
    jng 13f
    xchg %r8, %r12
13:
    # Compare r9, r13
    cmp %r13, %r9
    jng 14f
    xchg %r9, %r13
14:
    # Compare r10, r14
    cmp %r14, %r10
    jng 15f
    xchg %r10, %r14
15:
    # Compare r11, r15
    cmp %r15, %r11
    jng 16f
    xchg %r11, %r15
16:
    # Stage 5: Re-sort 2-element groups
    # Compare r8, r9
    cmp %r9, %r8
    jng 17f
    xchg %r8, %r9
17:
    # Compare r10, r11
    cmp %r11, %r10
    jng 18f
    xchg %r10, %r11
18:
    # Compare r12, r13
    cmp %r13, %r12
    jng 19f
    xchg %r12, %r13
19:
    # Compare r14, r15
    cmp %r15, %r14
    jng 20f
    xchg %r14, %r15
20:
    # Store sorted values back
    mov %r8, 0(%rax)
    mov %r9, 8(%rax)
    mov %r10, 16(%rax)
    mov %r11, 24(%rax)
    mov %r12, 32(%rax)
    mov %r13, 40(%rax)
    mov %r14, 48(%rax)
    mov %r15, 56(%rax)
    
    # Next group
    add $8, %rcx
    jmp .group_loop
    
.done:
    ret
