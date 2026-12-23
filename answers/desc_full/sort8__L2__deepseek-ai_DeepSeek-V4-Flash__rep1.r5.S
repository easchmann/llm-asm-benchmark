.globl sort8
.type sort8, @function

.text
sort8:
    # rdi = n (positive multiple of 8)
    # rsi = a
    
    xor %ecx, %ecx          # counter for groups
    
.Lloop_groups:
    cmp %rcx, %rdi          # compare n with (group_index * 8)
    je .Ldone
    
    # Process group at a + rcx*8
    mov %rsi, %r8           # base pointer for this group
    add %rcx, %r8           # r8 = a + rcx*8 (since rcx is offset in bytes)
    
    # Load 8 values into registers
    mov (%r8), %r10
    mov 8(%r8), %r11
    mov 16(%r8), %r12
    mov 24(%r8), %r13
    mov 32(%r8), %r14
    mov 40(%r8), %r15
    mov 48(%r8), %rax
    mov 56(%r8), %rdx
    
    # Sorting network (16 compare-exchange operations)
    # Using a technique with cmov to avoid branch mispredictions
    
    # Compare 0-1
    cmp %r11, %r10
    cmovg %r11, %r10
    cmovg %r10, %r11  # This is wrong, need separate temps
    
    # Let me use a cleaner approach with xchg
    # Actually, I'll use a proper sorting network with registers
    # The standard 8-element sorting network uses 19 compare-exchanges
    
    # Let me reload and do this properly with rbx, rbp as temps
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov (%r8), %r10
    mov 8(%r8), %r11
    mov 16(%r8), %r12
    mov 24(%r8), %r13
    mov 32(%r8), %r14
    mov 40(%r8), %r15
    mov 48(%r8), %rax
    mov 56(%r8), %rdx
    
    # Define a macro-like sequence for compare-exchange
    # We'll use rbx and rbp as temporary registers for swapping
    
    # 0-1: variables r10, r11
    mov %r10, %rbx
    mov %r11, %rbp
    cmp %r11, %r10
    cmovg %rbp, %r10
    cmovg %rbx, %r11
    
    # 2-3: variables r12, r13
    mov %r12, %rbx
    mov %r13, %rbp
    cmp %r13, %r12
    cmovg %rbp, %r12
    cmovg %rbx, %r13
    
    # 4-5: variables r14, r15
    mov %r14, %rbx
    mov %r15, %rbp
    cmp %r15, %r14
    cmovg %rbp, %r14
    cmovg %rbx, %r15
    
    # 6-7: variables rax, rdx
    mov %rax, %rbx
    mov %rdx, %rbp
    cmp %rdx, %rax
    cmovg %rbp, %rax
    cmovg %rbx, %rdx
    
    # 0-2: variables r10, r12
    mov %r10, %rbx
    mov %r12, %rbp
    cmp %r12, %r10
    cmovg %rbp, %r10
    cmovg %rbx, %r12
    
    # 1-3: variables r11, r13
    mov %r11, %rbx
    mov %r13, %rbp
    cmp %r13, %r11
    cmovg %rbp, %r11
    cmovg %rbx, %r13
    
    # 4-6: variables r14, rax
    mov %r14, %rbx
    mov %rax, %rbp
    cmp %rax, %r14
    cmovg %rbp, %r14
    cmovg %rbx, %rax
    
    # 5-7: variables r15, rdx
    mov %r15, %rbx
    mov %rdx, %rbp
    cmp %rdx, %r15
    cmovg %rbp, %r15
    cmovg %rbx, %rdx
    
    # 0-4: variables r10, r14
    mov %r10, %rbx
    mov %r14, %rbp
    cmp %r14, %r10
    cmovg %rbp, %r10
    cmovg %rbx, %r14
    
    # 1-5: variables r11, r15
    mov %r11, %rbx
    mov %r15, %rbp
    cmp %r15, %r11
    cmovg %rbp, %r11
    cmovg %rbx, %r15
    
    # 2-6: variables r12, rax
    mov %r12, %rbx
    mov %rax, %rbp
    cmp %rax, %r12
    cmovg %rbp, %r12
    cmovg %rbx, %rax
    
    # 3-7: variables r13, rdx
    mov %r13, %rbx
    mov %rdx, %rbp
    cmp %rdx, %r13
    cmovg %rbp, %r13
    cmovg %rbx, %rdx
    
    # 1-2: variables r11, r12
    mov %r11, %rbx
    mov %r12, %rbp
    cmp %r12, %r11
    cmovg %rbp, %r11
    cmovg %rbx, %r12
    
    # 3-4: variables r13, r14
    mov %r13, %rbx
    mov %r14, %rbp
    cmp %r14, %r13
    cmovg %rbp, %r13
    cmovg %rbx, %r14
    
    # 5-6: variables r15, rax
    mov %r15, %rbx
    mov %rax, %rbp
    cmp %rax, %r15
    cmovg %rbp, %r15
    cmovg %rbx, %rax
    
    # Store back
    mov %r10, (%r8)
    mov %r11, 8(%r8)
    mov %r12, 16(%r8)
    mov %r13, 24(%r8)
    mov %r14, 32(%r8)
    mov %r15, 40(%r8)
    mov %rax, 48(%r8)
    mov %rdx, 56(%r8)
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    
    add $8, %rcx            # move to next group
    jmp .Lloop_groups
    
.Ldone:
    ret
.size sort8, .-sort8
