.globl sort8
.type sort8, @function
sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Calculate number of groups (n / 8)
    movq %rdi, %rax
    shrq $3, %rax
    
    # Initialize group counter
    xorq %rcx, %rcx
    
.loop_groups:
    cmpq %rax, %rcx
    jge .done
    
    # Calculate byte offset for current group (group * 8 * 8 bytes)
    movq %rcx, %rdx
    shlq $6, %rdx
    
    # Load 8 longs into registers
    movq (%rsi, %rdx), %r8
    movq 8(%rsi, %rdx), %r9
    movq 16(%rsi, %rdx), %r10
    movq 24(%rsi, %rdx), %r11
    movq 32(%rsi, %rdx), %r12
    movq 40(%rsi, %rdx), %r13
    movq 48(%rsi, %rdx), %r14
    movq 56(%rsi, %rdx), %r15
    
    # Bubble sort: 7 passes for 8 elements
    
    # Pass 1
    cmpq %r9, %r8; jle 1f; xchgq %r8, %r9
1:  cmpq %r10, %r9; jle 1f; xchgq %r9, %r10
1:  cmpq %r11, %r10; jle 1f; xchgq %r10, %r11
1:  cmpq %r12, %r11; jle 1f; xchgq %r11, %r12
1:  cmpq %r13, %r12; jle 1f; xchgq %r12, %r13
1:  cmpq %r14, %r13; jle 1f; xchgq %r13, %r14
1:  cmpq %r15, %r14; jle 1f; xchgq %r14, %r15
    
    # Pass 2
1:  cmpq %r9, %r8; jle 1f; xchgq %r8, %r9
1:  cmpq %r10, %r9; jle 1f; xchgq %r9, %r10
1:  cmpq %r11, %r10; jle 1f; xchgq %r10, %r11
1:  cmpq %r12, %r11; jle 1f; xchgq %r11, %r12
1:  cmpq %r13, %r12; jle 1f; xchgq %r12, %r13
1:  cmpq %r14, %r13; jle 1f; xchgq %r13, %r14
    
    # Pass 3
1:  cmpq %r9, %r8; jle 1f; xchgq %r8, %r9
1:  cmpq %r10, %r9; jle 1f; xchgq %r9, %r10
1:  cmpq %r11, %r10; jle 1f; xchgq %r10, %r11
1:  cmpq %r12, %r11; jle 1f; xchgq %r11, %r12
1:  cmpq %r13, %r12; jle 1f; xchgq %r12, %r13
    
    # Pass 4
1:  cmpq %r9, %r8; jle 1f; xchgq %r8, %r9
1:  cmpq %r10, %r9; jle 1f; xchgq %r9, %r10
1:  cmpq %r11, %r10; jle 1f; xchgq %r10, %r11
1:  cmpq %r12, %r11; jle 1f; xchgq %r11, %r12
    
    # Pass 5
1:  cmpq %r9, %r8; jle 1f; xchgq %r8, %r9
1:  cmpq %r10, %r9; jle 1f; xchgq %r9, %r10
1:  cmpq %r11, %r10; jle 1f; xchgq %r10, %r11
    
    # Pass 6
1:  cmpq %r9, %r8; jle 1f; xchgq %r8, %r9
1:  cmpq %r10, %r9; jle 1f; xchgq %r9, %r10
    
    # Pass 7
1:  cmpq %r9, %r8; jle 1f; xchgq %r8, %r9
    
    # Store sorted values back
1:  movq %r8, (%rsi, %rdx)
    movq %r9, 8(%rsi, %rdx)
    movq %r10, 16(%rsi, %rdx)
    movq %r11, 24(%rsi, %rdx)
    movq %r12, 32(%rsi, %rdx)
    movq %r13, 40(%rsi, %rdx)
    movq %r14, 48(%rsi, %rdx)
    movq %r15, 56(%rsi, %rdx)
    
    incq %rcx
    jmp .loop_groups
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
