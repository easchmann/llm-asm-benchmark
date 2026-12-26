.globl sort8
.type sort8, @function

sort8:
    # rdi = n (positive multiple of 8)
    # rsi = pointer to long array a
    
    # Save callee-saved registers we use
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Compute number of 8-element groups
    mov %rdi, %rax          # rax = n
    shr $3, %rax            # rax = n / 8 (number of groups)
    mov %rax, %rcx          # rcx = group counter
    
    test %rcx, %rcx
    jz .L_done              # if zero groups (n==0)
    
.L_group_loop:
    # Load 8 longs into registers
    movq  0(%rsi), %rax
    movq  8(%rsi), %rbx
    movq 16(%rsi), %rdx
    movq 24(%rsi), %r8
    movq 32(%rsi), %r9
    movq 40(%rsi), %r10
    movq 48(%rsi), %r11
    movq 56(%rsi), %r12
    
    # Sorting network (19 compare-exchange operations)
    # (0,1)
    cmp %rbx, %rax
    jle .L10
    xchg %rax, %rbx
.L10:
    # (2,3)
    cmp %r8, %rdx
    jle .L11
    xchg %rdx, %r8
.L11:
    # (4,5)
    cmp %r10, %r9
    jle .L12
    xchg %r9, %r10
.L12:
    # (6,7)
    cmp %r12, %r11
    jle .L13
    xchg %r11, %r12
.L13:
    
    # (0,2)
    cmp %rdx, %rax
    jle .L20
    xchg %rax, %rdx
.L20:
    # (1,3)
    cmp %r8, %rbx
    jle .L21
    xchg %rbx, %r8
.L21:
    # (4,6)
    cmp %r11, %r9
    jle .L22
    xchg %r9, %r11
.L22:
    # (5,7)
    cmp %r12, %r10
    jle .L23
    xchg %r10, %r12
.L23:
    
    # (1,2)
    cmp %rdx, %rbx
    jle .L30
    xchg %rbx, %rdx
.L30:
    # (5,6)
    cmp %r11, %r10
    jle .L31
    xchg %r10, %r11
.L31:
    
    # (0,4)
    cmp %r9, %rax
    jle .L40
    xchg %rax, %r9
.L40:
    # (1,5)
    cmp %r10, %rbx
    jle .L41
    xchg %rbx, %r10
.L41:
    # (2,6)
    cmp %r11, %rdx
    jle .L42
    xchg %rdx, %r11
.L42:
    # (3,7)
    cmp %r12, %r8
    jle .L43
    xchg %r8, %r12
.L43:
    
    # (2,4)
    cmp %r9, %rdx
    jle .L50
    xchg %rdx, %r9
.L50:
    # (3,5)
    cmp %r10, %r8
    jle .L51
    xchg %r8, %r10
.L51:
    
    # (1,2)
    cmp %rdx, %rbx
    jle .L60
    xchg %rbx, %rdx
.L60:
    # (3,4)
    cmp %r9, %r8
    jle .L61
    xchg %r8, %r9
.L61:
    # (5,6)
    cmp %r11, %r10
    jle .L62
    xchg %r10, %r11
.L62:
    
    # Store back
    movq %rax,  0(%rsi)
    movq %rbx,  8(%rsi)
    movq %rdx, 16(%rsi)
    movq %r8,  24(%rsi)
    movq %r9,  32(%rsi)
    movq %r10, 40(%rsi)
    movq %r11, 48(%rsi)
    movq %r12, 56(%rsi)
    
    # Increment pointer, decrement counter
    add $64, %rsi
    dec %rcx
    jnz .L_group_loop
    
.L_done:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size sort8, .-sort8
