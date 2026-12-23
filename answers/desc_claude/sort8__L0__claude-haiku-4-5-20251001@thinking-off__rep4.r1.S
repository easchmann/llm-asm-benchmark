.globl sort8
.text
sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    # We need to process groups of 8 elements
    # For each group, apply the bitonic sorting network
    
    test    %rdi, %rdi
    jz      .L_end
    
    # rax will be the group counter (g)
    xor     %rax, %rax
    
.L_group_loop:
    # Check if we've processed all groups
    cmp     %rax, %rdi
    jle     .L_end
    
    # v = a + g (rsi + rax*8 since elements are 8 bytes)
    lea     (%rsi, %rax, 8), %r8
    
    # Now apply the sorting network
    # We have 19 comparators to apply in sequence
    
    # Comparator 0: (0, 1)
    mov     (%r8), %r9
    mov     8(%r8), %r10
    cmp     %r10, %r9
    jle     .L_c0_skip
    mov     %r10, (%r8)
    mov     %r9, 8(%r8)
.L_c0_skip:
    
    # Comparator 1: (2, 3)
    mov     16(%r8), %r9
    mov     24(%r8), %r10
    cmp     %r10, %r9
    jle     .L_c1_skip
    mov     %r10, 16(%r8)
    mov     %r9, 24(%r8)
.L_c1_skip:
    
    # Comparator 2: (4, 5)
    mov     32(%r8), %r9
    mov     40(%r8), %r10
    cmp     %r10, %r9
    jle     .L_c2_skip
    mov     %r10, 32(%r8)
    mov     %r9, 40(%r8)
.L_c2_skip:
    
    # Comparator 3: (6, 7)
    mov     48(%r8), %r9
    mov     56(%r8), %r10
    cmp     %r10, %r9
    jle     .L_c3_skip
    mov     %r10, 48(%r8)
    mov     %r9, 56(%r8)
.L_c3_skip:
    
    # Comparator 4: (0, 2)
    mov     (%r8), %r9
    mov     16(%r8), %r10
    cmp     %r10, %r9
    jle     .L_c4_skip
    mov     %r10, (%r8)
    mov     %r9, 16(%r8)
.L_c4_skip:
    
    # Comparator 5: (1, 3)
    mov     8(%r8), %r9
    mov     24(%r8), %r10
    cmp     %r10, %r9
    jle     .L_c5_skip
    mov     %r10, 8(%r8)
    mov     %r9, 24(%r8)
.L_c5_skip:
    
    # Comparator 6: (4, 6)
    mov     32(%r8), %r9
    mov     48(%r8), %r10
    cmp     %r10, %r9
    jle     .L_c6_skip
    mov     %r10, 32(%r8)
    mov     %r9, 48(%r8)
.L_c6_skip:
    
    # Comparator 7: (5, 7)
    mov     40(%r8), %r9
    mov     56(%r8), %r10
    cmp     %r10, %r9
    jle     .L_c7_skip
    mov     %r10, 40(%r8)
    mov     %r9, 56(%r8)
.L_c7_skip:
    
    # Comparator 8: (1, 2)
    mov     8(%r8), %r9
    mov     16(%r8), %r10
    cmp     %r10, %r9
    jle     .L_c8_skip
    mov     %r10, 8(%r8)
    mov     %r9, 16(%r8)
.L_c8_skip:
    
    # Comparator 9: (5, 6)
    mov     40(%r8), %r9
    mov     48(%r8), %r10
    cmp     %r10, %r9
    jle     .L_c9_skip
    mov     %r10, 40(%r8)
    mov     %r9, 48(%r8)
.L_c9_skip:
    
    # Comparator 10: (0, 4)
    mov     (%r8), %r9
    mov     32(%r8), %r10
    cmp     %r10, %r9
    jle     .L_c10_skip
    mov     %r10, (%r8)
    mov     %r9, 32(%r8)
.L_c10_skip:
    
    # Comparator 11: (3, 7)
    mov     24(%r8), %r9
    mov     56(%r8), %r10
    cmp     %r10, %r9
    jle     .L_c11_skip
    mov     %r10, 24(%r8)
    mov     %r9, 56(%r8)
.L_c11_skip:
    
    # Comparator 12: (1, 5)
    mov     8(%r8), %r9
    mov     40(%r8), %r10
    cmp     %r10, %r9
    jle     .L_c12_skip
    mov     %r10, 8(%r8)
    mov     %r9, 40(%r8)
.L_c12_skip:
    
    # Comparator 13: (2, 6)
    mov     16(%r8), %r9
    mov     48(%r8), %r10
    cmp     %r10, %r9
    jle     .L_c13_skip
    mov     %r10, 16(%r8)
    mov     %r9, 48(%r8)
.L_c13_skip:
    
    # Comparator 14: (1, 4)
    mov     8(%r8), %r9
    mov     32(%r8), %r10
    cmp     %r10, %r9
    jle     .L_c14_skip
    mov     %r10, 8(%r8)
    mov     %r9, 32(%r8)
.L_c14_skip:
    
    # Comparator 15: (3, 6)
    mov     24(%r8), %r9
    mov     48(%r8), %r10
    cmp     %r10, %r9
    jle     .L_c15_skip
    mov     %r10, 24(%r8)
    mov     %r9, 48(%r8)
.L_c15_skip:
    
    # Comparator 16: (2, 4)
    mov     16(%r8), %r9
    mov     32(%r8), %r10
    cmp     %r10, %r9
    jle     .L_c16_skip
    mov     %r10, 16(%r8)
    mov     %r9, 32(%r8)
.L_c16_skip:
    
    # Comparator 17: (3, 5)
    mov     24(%r8), %r9
    mov     40(%r8), %r10
    cmp     %r10, %r9
    jle     .L_c17_skip
    mov     %r10, 24(%r8)
    mov     %r9, 40(%r8)
.L_c17_skip:
    
    # Comparator 18: (3, 4)
    mov     24(%r8), %r9
    mov     32(%r8), %r10
    cmp     %r10, %r9
    jle     .L_c18_skip
    mov     %r10, 24(%r8)
    mov     %r9, 32(%r8)
.L_c18_skip:
    
    # Move to next group
    add     $8, %rax
    jmp     .L_group_loop
    
.L_end:
    ret
