    .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n, rsi = a
    # We process blocks of 8 elements
    
    # Save callee-saved registers we'll use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r8 = pointer to current block
    mov %rsi, %r8
    # r9 = end pointer after last block
    lea (,%rdi,8), %rax
    add %rsi, %rax
    mov %rax, %r9
    
.Lloop:
    cmp %r9, %r8
    jge .Ldone
    
    # Load 8 elements into registers
    mov 0(%r8), %rax
    mov 8(%r8), %rbx
    mov 16(%r8), %rcx
    mov 24(%r8), %rdx
    mov 32(%r8), %r10
    mov 40(%r8), %r11
    mov 48(%r8), %r12
    mov 56(%r8), %r13
    
    # Sorting network for 8 elements (19 comparisons)
    # Using optimal network from literature
    
    # Compare and swap (0,1)
    cmp %rbx, %rax
    jle .L0
    xchg %rax, %rbx
.L0:
    # (2,3)
    cmp %rdx, %rcx
    jle .L1
    xchg %rcx, %rdx
.L1:
    # (4,5)
    cmp %r11, %r10
    jle .L2
    xchg %r10, %r11
.L2:
    # (6,7)
    cmp %r13, %r12
    jle .L3
    xchg %r12, %r13
.L3:
    # (0,2)
    cmp %rcx, %rax
    jle .L4
    xchg %rax, %rcx
.L4:
    # (1,3)
    cmp %rdx, %rbx
    jle .L5
    xchg %rbx, %rdx
.L5:
    # (4,6)
    cmp %r12, %r10
    jle .L6
    xchg %r10, %r12
.L6:
    # (5,7)
    cmp %r13, %r11
    jle .L7
    xchg %r11, %r13
.L7:
    # (0,4)
    cmp %r10, %rax
    jle .L8
    xchg %rax, %r10
.L8:
    # (1,5)
    cmp %r11, %rbx
    jle .L9
    xchg %rbx, %r11
.L9:
    # (2,6)
    cmp %r12, %rcx
    jle .L10
    xchg %rcx, %r12
.L10:
    # (3,7)
    cmp %r13, %rdx
    jle .L11
    xchg %rdx, %r13
.L11:
    # (1,2)
    cmp %rcx, %rbx
    jle .L12
    xchg %rbx, %rcx
.L12:
    # (3,4)
    cmp %r10, %rdx
    jle .L13
    xchg %rdx, %r10
.L13:
    # (5,6)
    cmp %r12, %r11
    jle .L14
    xchg %r11, %r12
.L14:
    # (2,3)
    cmp %rdx, %rcx
    jle .L15
    xchg %rcx, %rdx
.L15:
    # (4,5)
    cmp %r11, %r10
    jle .L16
    xchg %r10, %r11
.L16:
    # (3,4)
    cmp %r10, %rdx
    jle .L17
    xchg %rdx, %r10
.L17:
    # (2,5)
    cmp %r11, %rcx
    jle .L18
    xchg %rcx, %r11
.L18:
    
    # Store back sorted values
    mov %rax, 0(%r8)
    mov %rbx, 8(%r8)
    mov %rcx, 16(%r8)
    mov %rdx, 24(%r8)
    mov %r10, 32(%r8)
    mov %r11, 40(%r8)
    mov %r12, 48(%r8)
    mov %r13, 56(%r8)
    
    # Move to next block
    add $64, %r8
    jmp .Lloop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size sort8, .-sort8
