.globl sort8
sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    # Calculate number of groups: n / 8
    mov %rdi, %rax
    shr $3, %rax
    
    # Return if no groups
    test %rax, %rax
    jle .done
    
    xor %r8, %r8          # r8 = group index
    
.group_loop:
    cmp %rax, %r8
    jge .done
    
    # r9 = base offset in bytes = group_index * 64 (8 elements * 8 bytes)
    mov %r8, %r9
    shl $6, %r9
    
    # rdx = rsi + r9 (base address for this group)
    mov %rsi, %rdx
    add %r9, %rdx
    
    # Inner loop: i from 1 to 7
    mov $1, %r10
    
.inner_loop:
    cmp $8, %r10
    jge .next_group
    
    # key = a[base + i]
    movq (%rdx, %r10, 8), %r11
    
    # j = i - 1
    mov %r10, %rcx
    dec %rcx
    
.while_loop:
    test %rcx, %rcx
    js .insert
    
    movq (%rdx, %rcx, 8), %rax
    cmp %r11, %rax
    jle .insert
    
    # Shift a[j] to position j+1
    movq %rax, 8(%rdx, %rcx, 8)
    
    dec %rcx
    jmp .while_loop
    
.insert:
    # Insert key at position j+1
    movq %r11, 8(%rdx, %rcx, 8)
    
    inc %r10
    jmp .inner_loop
    
.next_group:
    inc %r8
    jmp .group_loop
    
.done:
    ret
