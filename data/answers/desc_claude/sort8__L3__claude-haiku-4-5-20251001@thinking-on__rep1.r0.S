.text
.globl sort8

sort8:
    # Arguments:
    # rdi = n (number of elements, multiple of 8)
    # rsi = a (pointer to array of longs)
    
    # r8 = start index of current group (in element count, not bytes)
    xorq %r8, %r8
    
group_loop:
    # Check if we have more groups (r8 + 8 <= n)
    leaq 8(%r8), %rax
    cmpq %rdi, %rax
    jg done
    
    # Insertion sort for the 8-element group starting at index r8
    # r9 = current insertion position (starts at r8 + 1)
    leaq 1(%r8), %r9
    
insertion_loop:
    # Check if we've processed all 8 elements in this group
    leaq 8(%r8), %rax
    cmpq %rax, %r9
    jge next_group
    
    # Load the element at a[r9] that we want to insert
    movq (%rsi, %r9, 8), %r10
    
    # Find the correct position by shifting larger elements right
    # rcx = write position, starts at r9
    movq %r9, %rcx
    
shift_loop:
    # Check if we've reached the beginning of this group
    cmpq %r8, %rcx
    jle do_insert
    
    # Load element at a[rcx-1]
    movq -8(%rsi, %rcx, 8), %rax
    
    # If a[rcx-1] <= element, we found the insertion point
    cmpq %r10, %rax
    jle do_insert
    
    # Shift a[rcx-1] to position rcx
    movq %rax, (%rsi, %rcx, 8)
    decq %rcx
    jmp shift_loop
    
do_insert:
    # Insert element at position rcx
    movq %r10, (%rsi, %rcx, 8)
    
    # Move to next element in this group
    incq %r9
    jmp insertion_loop
    
next_group:
    # Move to next group of 8 elements
    addq $8, %r8
    jmp group_loop
    
done:
    retq
