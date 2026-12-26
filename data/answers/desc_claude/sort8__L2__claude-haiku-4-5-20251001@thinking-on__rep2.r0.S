.globl sort8

sort8:
    # Arguments: rdi = n, rsi = pointer to array
    # Sorts n elements in chunks of 8 using insertion sort
    
    xorq %rcx, %rcx        # rcx = group index
    movq %rdi, %r8         # r8 = n
    shrq $3, %r8           # r8 = n / 8 (number of groups)
    
group_loop:
    cmpq %r8, %rcx
    jge done               # If we've processed all groups, return
    
    # Calculate address of current group
    movq %rcx, %r9
    shlq $6, %r9           # r9 = group * 64
    addq %rsi, %r9         # r9 = base + group * 64
    
    # Sort 8 elements at r9 using insertion sort
    movq $1, %r10          # i = 1
    
sort_loop:
    cmpq $8, %r10
    jge group_done         # If i >= 8, move to next group
    
    # key = a[i]
    movq (%r9, %r10, 8), %rax
    
    # j = i - 1
    movq %r10, %r11
    decq %r11
    
compare_loop:
    # If j < 0, stop shifting
    js insert_here
    
    # If a[j] <= key, stop shifting
    movq (%r9, %r11, 8), %rdx
    cmpq %rax, %rdx
    jle insert_here
    
    # Shift a[j] to a[j+1]
    movq (%r9, %r11, 8), %rdx
    movq %rdx, 8(%r9, %r11, 8)
    
    # j--
    decq %r11
    jmp compare_loop
    
insert_here:
    # Insert key at position j+1
    movq %rax, 8(%r9, %r11, 8)
    
    # i++
    incq %r10
    jmp sort_loop
    
group_done:
    # Move to next group
    incq %rcx
    jmp group_loop
    
done:
    ret
