.globl sort8
.text
sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    # Process n elements in chunks of 8
    # For each group of 8 elements, sort them
    
    testq %rdi, %rdi
    jz .Ldone
    
    xorq %r8, %r8              # r8 = current group index (g)
    
.Lgroup_loop:
    cmpq %r8, %rdi
    jge .Ldone
    
    # Load 8 elements starting at a[8*g]
    movq %r8, %rax
    shlq $3, %rax             # multiply by 8
    leaq 0(%rsi,%rax,1), %r9  # r9 points to a[8*g]
    
    # Load 8 longs into registers
    movq 0(%r9), %r10         # a[0]
    movq 8(%r9), %r11         # a[1]
    movq 16(%r9), %r12        # a[2]
    movq 24(%r9), %r13        # a[3]
    movq 32(%r9), %r14        # a[4]
    movq 40(%r9), %r15        # a[5]
    movq 48(%r9), %rax        # a[6]
    movq 56(%r9), %rcx        # a[7]
    
    # Now sort these 8 values using a bitonic sorting network
    
    # Stage 1: Compare pairs (0,1), (2,3), (4,5), (6,7)
    cmpq %r11, %r10
    jle .Lskip_swap_01
    xchgq %r10, %r11
.Lskip_swap_01:
    
    cmpq %r13, %r12
    jle .Lskip_swap_23
    xchgq %r12, %r13
.Lskip_swap_23:
    
    cmpq %r15, %r14
    jle .Lskip_swap_45
    xchgq %r14, %r15
.Lskip_swap_45:
    
    cmpq %rcx, %rax
    jle .Lskip_swap_67
    xchgq %rax, %rcx
.Lskip_swap_67:
    
    # Stage 2: Compare pairs (0,2), (1,3), (4,6), (5,7)
    cmpq %r12, %r10
    jle .Lskip_swap_02
    xchgq %r10, %r12
.Lskip_swap_02:
    
    cmpq %r13, %r11
    jle .Lskip_swap_13
    xchgq %r11, %r13
.Lskip_swap_13:
    
    cmpq %rax, %r14
    jle .Lskip_swap_46
    xchgq %r14, %rax
.Lskip_swap_46:
    
    cmpq %rcx, %r15
    jle .Lskip_swap_57
    xchgq %r15, %rcx
.Lskip_swap_57:
    
    # Stage 3: Compare pairs (0,4), (1,5), (2,6), (3,7)
    cmpq %r14, %r10
    jle .Lskip_swap_04
    xchgq %r10, %r14
.Lskip_swap_04:
    
    cmpq %r15, %r11
    jle .Lskip_swap_15
    xchgq %r11, %r15
.Lskip_swap_15:
    
    cmpq %rax, %r12
    jle .Lskip_swap_26
    xchgq %r12, %rax
.Lskip_swap_26:
    
    cmpq %rcx, %r13
    jle .Lskip_swap_37
    xchgq %r13, %rcx
.Lskip_swap_37:
    
    # Stage 4: Compare pairs (0,1), (2,3), (4,5), (6,7) again
    cmpq %r11, %r10
    jle .Lskip_swap_01b
    xchgq %r10, %r11
.Lskip_swap_01b:
    
    cmpq %r13, %r12
    jle .Lskip_swap_23b
    xchgq %r12, %r13
.Lskip_swap_23b:
    
    cmpq %r15, %r14
    jle .Lskip_swap_45b
    xchgq %r14, %r15
.Lskip_swap_45b:
    
    cmpq %rcx, %rax
    jle .Lskip_swap_67b
    xchgq %rax, %rcx
.Lskip_swap_67b:
    
    # Stage 5: Compare pairs (0,2), (1,3), (4,6), (5,7)
    cmpq %r12, %r10
    jle .Lskip_swap_02b
    xchgq %r10, %r12
.Lskip_swap_02b:
    
    cmpq %r13, %r11
    jle .Lskip_swap_13b
    xchgq %r11, %r13
.Lskip_swap_13b:
    
    cmpq %rax, %r14
    jle .Lskip_swap_46b
    xchgq %r14, %rax
.Lskip_swap_46b:
    
    cmpq %rcx, %r15
    jle .Lskip_swap_57b
    xchgq %r15, %rcx
.Lskip_swap_57b:
    
    # Stage 6: Compare pairs (1,2), (3,4), (5,6)
    cmpq %r12, %r11
    jle .Lskip_swap_12
    xchgq %r11, %r12
.Lskip_swap_12:
    
    cmpq %r14, %r13
    jle .Lskip_swap_34
    xchgq %r13, %r14
.Lskip_swap_34:
    
    cmpq %rax, %r15
    jle .Lskip_swap_56
    xchgq %r15, %rax
.Lskip_swap_56:
    
    # Store sorted values back
    movq %r10, 0(%r9)
    movq %r11, 8(%r9)
    movq %r12, 16(%r9)
    movq %r13, 24(%r9)
    movq %r14, 32(%r9)
    movq %r15, 40(%r9)
    movq %rax, 48(%r9)
    movq %rcx, 56(%r9)
    
    # Next group
    addq $8, %r8
    jmp .Lgroup_loop
    
.Ldone:
    ret
