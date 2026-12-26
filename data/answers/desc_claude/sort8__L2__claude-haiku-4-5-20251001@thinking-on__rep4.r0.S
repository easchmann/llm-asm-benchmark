.globl sort8
sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array of 64-bit signed integers)
    # Sort each group of 8 elements in place using insertion sort
    
    xorq %r8, %r8           # i = 0 (starting index of current group)
    
.group_loop:
    cmpq %rdi, %r8
    jge .done
    
    # Calculate base address of current group: rsi + i*8
    leaq (%rsi, %r8, 8), %r9
    
    # Insertion sort for 8 elements starting at r9
    movq $1, %r10           # j = 1 (element to insert)
    
.inner_loop:
    cmpq $8, %r10
    jge .next_group
    
    # Load element to insert: key = a[i+j]
    movq (%r9, %r10, 8), %rax
    
    # k = j - 1 (position to check)
    movq %r10, %r11
    decq %r11
    
.shift_loop:
    # If k < 0, we've reached the beginning
    testq %r11, %r11
    js .insert_done
    
    # Load a[i+k]
    movq (%r9, %r11, 8), %rcx
    
    # If a[i+k] <= key, insertion position found
    cmpq %rax, %rcx
    jle .insert_done
    
    # Shift a[i+k] to a[i+k+1]
    movq %rcx, 8(%r9, %r11, 8)
    
    # Move left
    decq %r11
    jmp .shift_loop
    
.insert_done:
    # Insert key at a[i+k+1]
    movq %rax, 8(%r9, %r11, 8)
    
    # Next element to insert
    incq %r10
    jmp .inner_loop
    
.next_group:
    # Move to next group (i += 8)
    addq $8, %r8
    jmp .group_loop
    
.done:
    ret
