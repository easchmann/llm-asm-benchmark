.att_syntax prefix
.globl sort8

sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array of longs)
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    testq %rdi, %rdi
    jz .L_done
    
    xorq %r8, %r8           # r8 = chunk counter
    movq %rdi, %r9
    shrq $3, %r9            # r9 = n / 8 (number of chunks)
    
.L_chunk_loop:
    cmpq %r9, %r8
    jge .L_done
    
    # Process chunk starting at index r8*8
    movq %r8, %r10
    salq $3, %r10           # r10 = r8 * 8 (in elements)
    leaq (%rsi,%r10,8), %r11  # r11 = pointer to chunk start
    
    # Load 8 longs into registers
    movq 0(%r11), %rax       # a[0]
    movq 8(%r11), %rbx       # a[1]
    movq 16(%r11), %rcx      # a[2]
    movq 24(%r11), %rdx      # a[3]
    movq 32(%r11), %r12      # a[4]
    movq 40(%r11), %r13      # a[5]
    movq 48(%r11), %r14      # a[6]
    movq 56(%r11), %r15      # a[7]
    
    # Bitonic sorting network for 8 elements
    # Stage 1: pairs at distance 1
    cmpq %rbx, %rax
    jbe .L_skip_swap_01
    xchgq %rax, %rbx
.L_skip_swap_01:
    
    cmpq %rdx, %rcx
    jbe .L_skip_swap_23
    xchgq %rcx, %rdx
.L_skip_swap_23:
    
    cmpq %r13, %r12
    jbe .L_skip_swap_45
    xchgq %r12, %r13
.L_skip_swap_45:
    
    cmpq %r15, %r14
    jbe .L_skip_swap_67
    xchgq %r14, %r15
.L_skip_swap_67:
    
    # Stage 2: pairs at distance 2
    cmpq %rcx, %rax
    jbe .L_skip_swap_02
    xchgq %rax, %rcx
.L_skip_swap_02:
    
    cmpq %rdx, %rbx
    jbe .L_skip_swap_13
    xchgq %rbx, %rdx
.L_skip_swap_13:
    
    cmpq %r14, %r12
    jbe .L_skip_swap_46
    xchgq %r12, %r14
.L_skip_swap_46:
    
    cmpq %r15, %r13
    jbe .L_skip_swap_57
    xchgq %r13, %r15
.L_skip_swap_57:
    
    # Stage 3: pairs at distance 1 (reverse order)
    cmpq %rbx, %rax
    jbe .L_skip_swap_01b
    xchgq %rax, %rbx
.L_skip_swap_01b:
    
    cmpq %rdx, %rcx
    jbe .L_skip_swap_23b
    xchgq %rcx, %rdx
.L_skip_swap_23b:
    
    cmpq %r13, %r12
    jbe .L_skip_swap_45b
    xchgq %r12, %r13
.L_skip_swap_45b:
    
    cmpq %r15, %r14
    jbe .L_skip_swap_67b
    xchgq %r14, %r15
.L_skip_swap_67b:
    
    # Stage 4: pairs at distance 4
    cmpq %r12, %rax
    jbe .L_skip_swap_04
    xchgq %rax, %r12
.L_skip_swap_04:
    
    cmpq %r13, %rbx
    jbe .L_skip_swap_15
    xchgq %rbx, %r13
.L_skip_swap_15:
    
    cmpq %r14, %rcx
    jbe .L_skip_swap_26
    xchgq %rcx, %r14
.L_skip_swap_26:
    
    cmpq %r15, %rdx
    jbe .L_skip_swap_37
    xchgq %rdx, %r15
.L_skip_swap_37:
    
    # Stage 5: pairs at distance 2
    cmpq %rcx, %rax
    jbe .L_skip_swap_02b
    xchgq %rax, %rcx
.L_skip_swap_02b:
    
    cmpq %rdx, %rbx
    jbe .L_skip_swap_13b
    xchgq %rbx, %rdx
.L_skip_swap_13b:
    
    cmpq %r14, %r12
    jbe .L_skip_swap_46b
    xchgq %r12, %r14
.L_skip_swap_46b:
    
    cmpq %r15, %r13
    jbe .L_skip_swap_57b
    xchgq %r13, %r15
.L_skip_swap_57b:
    
    # Stage 6: pairs at distance 1
    cmpq %rbx, %rax
    jbe .L_skip_swap_01c
    xchgq %rax, %rbx
.L_skip_swap_01c:
    
    cmpq %rdx, %rcx
    jbe .L_skip_swap_23c
    xchgq %rcx, %rdx
.L_skip_swap_23c:
    
    cmpq %r13, %r12
    jbe .L_skip_swap_45c
    xchgq %r12, %r13
.L_skip_swap_45c:
    
    cmpq %r15, %r14
    jbe .L_skip_swap_67c
    xchgq %r14, %r15
.L_skip_swap_67c:
    
    # Store sorted values back
    movq %rax, 0(%r11)
    movq %rbx, 8(%r11)
    movq %rcx, 16(%r11)
    movq %rdx, 24(%r11)
    movq %r12, 32(%r11)
    movq %r13, 40(%r11)
    movq %r14, 48(%r11)
    movq %r15, 56(%r11)
    
    incq %r8
    jmp .L_chunk_loop
    
.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
