.globl sort8
sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    xor %r8, %r8                    # g = 0 (group index)
    
.group_loop:
    cmp %r8, %rdi                   # Compare g with n
    jle .done                       # Jump if g >= n
    
    lea (%rsi, %r8, 8), %r9         # r9 = a + g*8 (pointer to current group)
    
    # Comparison 0: {0, 1}
    mov (%r9), %rax
    mov 8(%r9), %rcx
    cmp %rcx, %rax
    jle .skip_0
    mov %rcx, (%r9)
    mov %rax, 8(%r9)
.skip_0:
    
    # Comparison 1: {2, 3}
    mov 16(%r9), %rax
    mov 24(%r9), %rcx
    cmp %rcx, %rax
    jle .skip_1
    mov %rcx, 16(%r9)
    mov %rax, 24(%r9)
.skip_1:
    
    # Comparison 2: {4, 5}
    mov 32(%r9), %rax
    mov 40(%r9), %rcx
    cmp %rcx, %rax
    jle .skip_2
    mov %rcx, 32(%r9)
    mov %rax, 40(%r9)
.skip_2:
    
    # Comparison 3: {6, 7}
    mov 48(%r9), %rax
    mov 56(%r9), %rcx
    cmp %rcx, %rax
    jle .skip_3
    mov %rcx, 48(%r9)
    mov %rax, 56(%r9)
.skip_3:
    
    # Comparison 4: {0, 2}
    mov (%r9), %rax
    mov 16(%r9), %rcx
    cmp %rcx, %rax
    jle .skip_4
    mov %rcx, (%r9)
    mov %rax, 16(%r9)
.skip_4:
    
    # Comparison 5: {1, 3}
    mov 8(%r9), %rax
    mov 24(%r9), %rcx
    cmp %rcx, %rax
    jle .skip_5
    mov %rcx, 8(%r9)
    mov %rax, 24(%r9)
.skip_5:
    
    # Comparison 6: {4, 6}
    mov 32(%r9), %rax
    mov 48(%r9), %rcx
    cmp %rcx, %rax
    jle .skip_6
    mov %rcx, 32(%r9)
    mov %rax, 48(%r9)
.skip_6:
    
    # Comparison 7: {5, 7}
    mov 40(%r9), %rax
    mov 56(%r9), %rcx
    cmp %rcx, %rax
    jle .skip_7
    mov %rcx, 40(%r9)
    mov %rax, 56(%r9)
.skip_7:
    
    # Comparison 8: {1, 2}
    mov 8(%r9), %rax
    mov 16(%r9), %rcx
    cmp %rcx, %rax
    jle .skip_8
    mov %rcx, 8(%r9)
    mov %rax, 16(%r9)
.skip_8:
    
    # Comparison 9: {5, 6}
    mov 40(%r9), %rax
    mov 48(%r9), %rcx
    cmp %rcx, %rax
    jle .skip_9
    mov %rcx, 40(%r9)
    mov %rax, 48(%r9)
.skip_9:
    
    # Comparison 10: {0, 4}
    mov (%r9), %rax
    mov 32(%r9), %rcx
    cmp %rcx, %rax
    jle .skip_10
    mov %rcx, (%r9)
    mov %rax, 32(%r9)
.skip_10:
    
    # Comparison 11: {3, 7}
    mov 24(%r9), %rax
    mov 56(%r9), %rcx
    cmp %rcx, %rax
    jle .skip_11
    mov %rcx, 24(%r9)
    mov %rax, 56(%r9)
.skip_11:
    
    # Comparison 12: {1, 5}
    mov 8(%r9), %rax
    mov 40(%r9), %rcx
    cmp %rcx, %rax
    jle .skip_12
    mov %rcx, 8(%r9)
    mov %rax, 40(%r9)
.skip_12:
    
    # Comparison 13: {2, 6}
    mov 16(%r9), %rax
    mov 48(%r9), %rcx
    cmp %rcx, %rax
    jle .skip_13
    mov %rcx, 16(%r9)
    mov %rax, 48(%r9)
.skip_13:
    
    # Comparison 14: {1, 4}
    mov 8(%r9), %rax
    mov 32(%r9), %rcx
    cmp %rcx, %rax
    jle .skip_14
    mov %rcx, 8(%r9)
    mov %rax, 32(%r9)
.skip_14:
    
    # Comparison 15: {3, 6}
    mov 24(%r9), %rax
    mov 48(%r9), %rcx
    cmp %rcx, %rax
    jle .skip_15
    mov %rcx, 24(%r9)
    mov %rax, 48(%r9)
.skip_15:
    
    # Comparison 16: {2, 4}
    mov 16(%r9), %rax
    mov 32(%r9), %rcx
    cmp %rcx, %rax
    jle .skip_16
    mov %rcx, 16(%r9)
    mov %rax, 32(%r9)
.skip_16:
    
    # Comparison 17: {3, 5}
    mov 24(%r9), %rax
    mov 40(%r9), %rcx
    cmp %rcx, %rax
    jle .skip_17
    mov %rcx, 24(%r9)
    mov %rax, 40(%r9)
.skip_17:
    
    # Comparison 18: {3, 4}
    mov 24(%r9), %rax
    mov 32(%r9), %rcx
    cmp %rcx, %rax
    jle .skip_18
    mov %rcx, 24(%r9)
    mov %rax, 32(%r9)
.skip_18:
    
    add $8, %r8
    jmp .group_loop
    
.done:
    ret
