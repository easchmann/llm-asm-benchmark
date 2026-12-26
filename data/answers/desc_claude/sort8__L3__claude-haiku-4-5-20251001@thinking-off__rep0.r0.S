.globl sort8
.text

sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    # We need to sort each consecutive group of 8 elements
    # Process groups of 8 longs at a time
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # rdi = n, rsi = a
    test %rdi, %rdi
    jz .done
    
    xor %r8, %r8            # r8 = group index
    
.group_loop:
    cmp %r8, %rdi
    jle .done
    
    # Load 8 elements into registers for sorting
    # We'll use registers for the 8 longs: rax, rbx, rcx, rdx, r9, r10, r11, r12
    mov (%rsi, %r8, 8), %rax
    mov 8(%rsi, %r8, 8), %rbx
    mov 16(%rsi, %r8, 8), %rcx
    mov 24(%rsi, %r8, 8), %rdx
    mov 32(%rsi, %r8, 8), %r9
    mov 40(%rsi, %r8, 8), %r10
    mov 48(%rsi, %r8, 8), %r11
    mov 56(%rsi, %r8, 8), %r12
    
    # Now we perform sorting network for 8 elements
    # Using bitonic sort or similar approach
    
    # Stage 1: Compare pairs (0,1), (2,3), (4,5), (6,7)
    cmp %rbx, %rax
    jle .skip1
    xchg %rax, %rbx
.skip1:
    cmp %rdx, %rcx
    jle .skip2
    xchg %rcx, %rdx
.skip2:
    cmp %r10, %r9
    jle .skip3
    xchg %r9, %r10
.skip3:
    cmp %r12, %r11
    jle .skip4
    xchg %r11, %r12
.skip4:
    
    # Stage 2: Compare (0,2), (1,3), (4,6), (5,7)
    cmp %rcx, %rax
    jle .skip5
    xchg %rax, %rcx
.skip5:
    cmp %rdx, %rbx
    jle .skip6
    xchg %rbx, %rdx
.skip6:
    cmp %r11, %r9
    jle .skip7
    xchg %r9, %r11
.skip7:
    cmp %r12, %r10
    jle .skip8
    xchg %r10, %r12
.skip8:
    
    # Stage 3: Compare (1,2)
    cmp %rcx, %rbx
    jle .skip9
    xchg %rbx, %rcx
.skip9:
    cmp %r11, %r10
    jle .skip10
    xchg %r10, %r11
.skip10:
    
    # Stage 4: Compare (0,4), (1,5), (2,6), (3,7)
    cmp %r9, %rax
    jle .skip11
    xchg %rax, %r9
.skip11:
    cmp %r10, %rbx
    jle .skip12
    xchg %rbx, %r10
.skip12:
    cmp %r11, %rcx
    jle .skip13
    xchg %rcx, %r11
.skip13:
    cmp %r12, %rdx
    jle .skip14
    xchg %rdx, %r12
.skip14:
    
    # Stage 5: Compare (2,4), (3,5)
    cmp %r11, %rcx
    jle .skip15
    xchg %rcx, %r11
.skip15:
    cmp %r12, %rdx
    jle .skip16
    xchg %rdx, %r12
.skip16:
    
    # Stage 6: Compare (1,2), (5,6)
    cmp %rcx, %rbx
    jle .skip17
    xchg %rbx, %rcx
.skip17:
    cmp %r11, %r10
    jle .skip18
    xchg %r10, %r11
.skip18:
    
    # Stage 7: Compare (3,4), (6,7)
    cmp %r10, %rdx
    jle .skip19
    xchg %rdx, %r10
.skip19:
    cmp %r12, %r11
    jle .skip20
    xchg %r11, %r12
.skip20:
    
    # Stage 8: Compare (4,5)
    cmp %r10, %r9
    jle .skip21
    xchg %r9, %r10
.skip21:
    
    # Store sorted values back
    mov %rax, (%rsi, %r8, 8)
    mov %rbx, 8(%rsi, %r8, 8)
    mov %rcx, 16(%rsi, %r8, 8)
    mov %rdx, 24(%rsi, %r8, 8)
    mov %r9, 32(%rsi, %r8, 8)
    mov %r10, 40(%rsi, %r8, 8)
    mov %r11, 48(%rsi, %r8, 8)
    mov %r12, 56(%rsi, %r8, 8)
    
    add $8, %r8             # Move to next group
    jmp .group_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %r11
    pop %rbx
    pop %rbp
    ret
