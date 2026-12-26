.globl sort8
.text
sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    # Handle the case where n <= 0
    test %rdi, %rdi
    jle .Ldone
    
    # We'll process 8 elements at a time
    # rax will be the group index (g)
    xor %rax, %rax
    
.Lgroup_loop:
    # Check if we've processed all groups
    cmp %rax, %rdi
    jle .Ldone
    
    # v = a + g (rsi + rax*8)
    lea (%rsi, %rax, 8), %r8
    
    # Comparator 0: {0, 1}
    movq 0(%r8), %r9
    movq 8(%r8), %r10
    cmp %r10, %r9
    jle .L0_done
    movq %r10, 0(%r8)
    movq %r9, 8(%r8)
.L0_done:
    
    # Comparator 1: {2, 3}
    movq 16(%r8), %r9
    movq 24(%r8), %r10
    cmp %r10, %r9
    jle .L1_done
    movq %r10, 16(%r8)
    movq %r9, 24(%r8)
.L1_done:
    
    # Comparator 2: {4, 5}
    movq 32(%r8), %r9
    movq 40(%r8), %r10
    cmp %r10, %r9
    jle .L2_done
    movq %r10, 32(%r8)
    movq %r9, 40(%r8)
.L2_done:
    
    # Comparator 3: {6, 7}
    movq 48(%r8), %r9
    movq 56(%r8), %r10
    cmp %r10, %r9
    jle .L3_done
    movq %r10, 48(%r8)
    movq %r9, 56(%r8)
.L3_done:
    
    # Comparator 4: {0, 2}
    movq 0(%r8), %r9
    movq 16(%r8), %r10
    cmp %r10, %r9
    jle .L4_done
    movq %r10, 0(%r8)
    movq %r9, 16(%r8)
.L4_done:
    
    # Comparator 5: {1, 3}
    movq 8(%r8), %r9
    movq 24(%r8), %r10
    cmp %r10, %r9
    jle .L5_done
    movq %r10, 8(%r8)
    movq %r9, 24(%r8)
.L5_done:
    
    # Comparator 6: {4, 6}
    movq 32(%r8), %r9
    movq 48(%r8), %r10
    cmp %r10, %r9
    jle .L6_done
    movq %r10, 32(%r8)
    movq %r9, 48(%r8)
.L6_done:
    
    # Comparator 7: {5, 7}
    movq 40(%r8), %r9
    movq 56(%r8), %r10
    cmp %r10, %r9
    jle .L7_done
    movq %r10, 40(%r8)
    movq %r9, 56(%r8)
.L7_done:
    
    # Comparator 8: {1, 2}
    movq 8(%r8), %r9
    movq 16(%r8), %r10
    cmp %r10, %r9
    jle .L8_done
    movq %r10, 8(%r8)
    movq %r9, 16(%r8)
.L8_done:
    
    # Comparator 9: {5, 6}
    movq 40(%r8), %r9
    movq 48(%r8), %r10
    cmp %r10, %r9
    jle .L9_done
    movq %r10, 40(%r8)
    movq %r9, 48(%r8)
.L9_done:
    
    # Comparator 10: {0, 4}
    movq 0(%r8), %r9
    movq 32(%r8), %r10
    cmp %r10, %r9
    jle .L10_done
    movq %r10, 0(%r8)
    movq %r9, 32(%r8)
.L10_done:
    
    # Comparator 11: {3, 7}
    movq 24(%r8), %r9
    movq 56(%r8), %r10
    cmp %r10, %r9
    jle .L11_done
    movq %r10, 24(%r8)
    movq %r9, 56(%r8)
.L11_done:
    
    # Comparator 12: {1, 5}
    movq 8(%r8), %r9
    movq 40(%r8), %r10
    cmp %r10, %r9
    jle .L12_done
    movq %r10, 8(%r8)
    movq %r9, 40(%r8)
.L12_done:
    
    # Comparator 13: {2, 6}
    movq 16(%r8), %r9
    movq 48(%r8), %r10
    cmp %r10, %r9
    jle .L13_done
    movq %r10, 16(%r8)
    movq %r9, 48(%r8)
.L13_done:
    
    # Comparator 14: {1, 4}
    movq 8(%r8), %r9
    movq 32(%r8), %r10
    cmp %r10, %r9
    jle .L14_done
    movq %r10, 8(%r8)
    movq %r9, 32(%r8)
.L14_done:
    
    # Comparator 15: {3, 6}
    movq 24(%r8), %r9
    movq 48(%r8), %r10
    cmp %r10, %r9
    jle .L15_done
    movq %r10, 24(%r8)
    movq %r9, 48(%r8)
.L15_done:
    
    # Comparator 16: {2, 4}
    movq 16(%r8), %r9
    movq 32(%r8), %r10
    cmp %r10, %r9
    jle .L16_done
    movq %r10, 16(%r8)
    movq %r9, 32(%r8)
.L16_done:
    
    # Comparator 17: {3, 5}
    movq 24(%r8), %r9
    movq 40(%r8), %r10
    cmp %r10, %r9
    jle .L17_done
    movq %r10, 24(%r8)
    movq %r9, 40(%r8)
.L17_done:
    
    # Comparator 18: {3, 4}
    movq 24(%r8), %r9
    movq 32(%r8), %r10
    cmp %r10, %r9
    jle .L18_done
    movq %r10, 24(%r8)
    movq %r9, 32(%r8)
.L18_done:
    
    # Move to next group
    add $8, %rax
    jmp .Lgroup_loop
    
.Ldone:
    ret
