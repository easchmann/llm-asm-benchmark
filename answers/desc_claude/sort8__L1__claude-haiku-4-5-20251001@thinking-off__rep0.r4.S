.globl sort8
.text

sort8:
    # rdi = n (number of elements, multiple of 8)
    # rsi = a (pointer to array)
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Handle n = 0 edge case
    cmp $0, %rdi
    je .return
    
    # Process groups of 8 elements
    xor %r8, %r8           # r8 = current element index (in elements, not bytes)
    
.group_loop:
    # Check if we've processed all elements
    cmp %rdi, %r8
    jge .return
    
    # Load 8 elements starting at a[r8]
    lea 0(%rsi,%r8,8), %rax     # rax = &a[r8] (r8 is in elements, multiply by 8 for bytes)
    
    # Load 8 long values into registers
    mov 0(%rax), %r9            # v[0]
    mov 8(%rax), %r10           # v[1]
    mov 16(%rax), %r11          # v[2]
    mov 24(%rax), %r12          # v[3]
    mov 32(%rax), %r13          # v[4]
    mov 40(%rax), %r14          # v[5]
    mov 48(%rax), %r15          # v[6]
    mov 56(%rax), %rbx          # v[7]
    
    # Correct sorting network for 8 elements
    # Compare (0,1)
    cmp %r10, %r9
    jle .c01
    xchg %r9, %r10
.c01:
    # Compare (2,3)
    cmp %r12, %r11
    jle .c23
    xchg %r11, %r12
.c23:
    # Compare (4,5)
    cmp %r14, %r13
    jle .c45
    xchg %r13, %r14
.c45:
    # Compare (6,7)
    cmp %rbx, %r15
    jle .c67
    xchg %r15, %rbx
.c67:
    
    # Compare (0,2)
    cmp %r11, %r9
    jle .c02
    xchg %r9, %r11
.c02:
    # Compare (1,3)
    cmp %r12, %r10
    jle .c13
    xchg %r10, %r12
.c13:
    # Compare (4,6)
    cmp %r15, %r13
    jle .c46
    xchg %r13, %r15
.c46:
    # Compare (5,7)
    cmp %rbx, %r14
    jle .c57
    xchg %r14, %rbx
.c57:
    
    # Compare (1,2)
    cmp %r11, %r10
    jle .c12
    xchg %r10, %r11
.c12:
    # Compare (5,6)
    cmp %r15, %r14
    jle .c56
    xchg %r14, %r15
.c56:
    
    # Compare (0,4)
    cmp %r13, %r9
    jle .c04
    xchg %r9, %r13
.c04:
    # Compare (1,5)
    cmp %r14, %r10
    jle .c15
    xchg %r10, %r14
.c15:
    # Compare (2,6)
    cmp %r15, %r11
    jle .c26
    xchg %r11, %r15
.c26:
    # Compare (3,7)
    cmp %rbx, %r12
    jle .c37
    xchg %r12, %rbx
.c37:
    
    # Compare (2,4)
    cmp %r13, %r11
    jle .c24
    xchg %r11, %r13
.c24:
    # Compare (3,5)
    cmp %r14, %r12
    jle .c35
    xchg %r12, %r14
.c35:
    
    # Compare (1,2)
    cmp %r11, %r10
    jle .c12b
    xchg %r10, %r11
.c12b:
    # Compare (3,4)
    cmp %r13, %r12
    jle .c34
    xchg %r12, %r13
.c34:
    # Compare (5,6)
    cmp %r15, %r14
    jle .c56b
    xchg %r14, %r15
.c56b:
    
    # Write back sorted values
    mov %r9, 0(%rax)
    mov %r10, 8(%rax)
    mov %r11, 16(%rax)
    mov %r12, 24(%rax)
    mov %r13, 32(%rax)
    mov %r14, 40(%rax)
    mov %r15, 48(%rax)
    mov %rbx, 56(%rax)
    
    # Move to next group (increment by 8 elements)
    add $8, %r8
    jmp .group_loop
    
.return:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
