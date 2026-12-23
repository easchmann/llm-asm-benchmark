.globl sort8
.text
sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    # Process n elements in chunks of 8
    # For each group of 8 elements, sort them
    
    test rdi, rdi
    jz .Ldone
    
    xor r8, r8              # r8 = current group index (g)
    
.Lgroup_loop:
    cmp r8, rdi
    jge .Ldone
    
    # Load 8 elements starting at a[8*g]
    mov rax, r8
    shl rax, 3              # multiply by 8
    lea r9, [rsi + rax]     # r9 points to a[8*g]
    
    # Load 8 longs into registers
    mov r10, [r9]           # a[0]
    mov r11, [r9 + 8]       # a[1]
    mov r12, [r9 + 16]      # a[2]
    mov r13, [r9 + 24]      # a[3]
    mov r14, [r9 + 32]      # a[4]
    mov r15, [r9 + 40]      # a[5]
    mov rax, [r9 + 48]      # a[6]
    mov rcx, [r9 + 56]      # a[7]
    
    # Now sort these 8 values using a sorting network
    # We'll use bitonic sort approach with comparisons
    
    # Stage 1: Compare pairs (0,1), (2,3), (4,5), (6,7)
    cmp r10, r11
    jle .Lskip_swap_01
    xchg r10, r11
.Lskip_swap_01:
    
    cmp r12, r13
    jle .Lskip_swap_23
    xchg r12, r13
.Lskip_swap_23:
    
    cmp r14, r15
    jle .Lskip_swap_45
    xchg r14, r15
.Lskip_swap_45:
    
    cmp rax, rcx
    jle .Lskip_swap_67
    xchg rax, rcx
.Lskip_swap_67:
    
    # Stage 2: Compare pairs (0,2), (1,3), (4,6), (5,7)
    cmp r10, r12
    jle .Lskip_swap_02
    xchg r10, r12
.Lskip_swap_02:
    
    cmp r11, r13
    jle .Lskip_swap_13
    xchg r11, r13
.Lskip_swap_13:
    
    cmp r14, rax
    jle .Lskip_swap_46
    xchg r14, rax
.Lskip_swap_46:
    
    cmp r15, rcx
    jle .Lskip_swap_57
    xchg r15, rcx
.Lskip_swap_57:
    
    # Stage 3: Compare pairs (0,4), (1,5), (2,6), (3,7)
    cmp r10, r14
    jle .Lskip_swap_04
    xchg r10, r14
.Lskip_swap_04:
    
    cmp r11, r15
    jle .Lskip_swap_15
    xchg r11, r15
.Lskip_swap_15:
    
    cmp r12, rax
    jle .Lskip_swap_26
    xchg r12, rax
.Lskip_swap_26:
    
    cmp r13, rcx
    jle .Lskip_swap_37
    xchg r13, rcx
.Lskip_swap_37:
    
    # Stage 4: Compare pairs (0,1), (2,3), (4,5), (6,7) again
    cmp r10, r11
    jle .Lskip_swap_01b
    xchg r10, r11
.Lskip_swap_01b:
    
    cmp r12, r13
    jle .Lskip_swap_23b
    xchg r12, r13
.Lskip_swap_23b:
    
    cmp r14, r15
    jle .Lskip_swap_45b
    xchg r14, r15
.Lskip_swap_45b:
    
    cmp rax, rcx
    jle .Lskip_swap_67b
    xchg rax, rcx
.Lskip_swap_67b:
    
    # Stage 5: Compare pairs (0,2), (1,3), (4,6), (5,7)
    cmp r10, r12
    jle .Lskip_swap_02b
    xchg r10, r12
.Lskip_swap_02b:
    
    cmp r11, r13
    jle .Lskip_swap_13b
    xchg r11, r13
.Lskip_swap_13b:
    
    cmp r14, rax
    jle .Lskip_swap_46b
    xchg r14, rax
.Lskip_swap_46b:
    
    cmp r15, rcx
    jle .Lskip_swap_57b
    xchg r15, rcx
.Lskip_swap_57b:
    
    # Stage 6: Compare pairs (1,2), (3,4), (5,6)
    cmp r11, r12
    jle .Lskip_swap_12
    xchg r11, r12
.Lskip_swap_12:
    
    cmp r13, r14
    jle .Lskip_swap_34
    xchg r13, r14
.Lskip_swap_34:
    
    cmp r15, rax
    jle .Lskip_swap_56
    xchg r15, rax
.Lskip_swap_56:
    
    # Store sorted values back
    mov [r9], r10
    mov [r9 + 8], r11
    mov [r9 + 16], r12
    mov [r9 + 24], r13
    mov [r9 + 32], r14
    mov [r9 + 40], r15
    mov [r9 + 48], rax
    mov [r9 + 56], rcx
    
    # Next group
    add r8, 8
    jmp .Lgroup_loop
    
.Ldone:
    ret
