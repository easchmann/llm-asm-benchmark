.globl sort8
.type sort8, @function
sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array of longs)
    
    # Handle n == 0
    testq %rdi, %rdi
    jz .Lend
    
    # rax = number of groups (n / 8)
    movq %rdi, %rax
    shrq $3, %rax
    
    # r8 = current group index
    xorq %r8, %r8
    
.Louter_loop:
    # Continue while r8 < rax
    cmpq %rax, %r8
    jge .Lend
    
    # Calculate group base: r11 = rsi + r8*64 (8 elements * 8 bytes each)
    movq %r8, %r11
    shlq $6, %r11
    addq %rsi, %r11
    
    # r9 = element index within group (start at 1)
    movq $1, %r9
    
.Linsert_loop:
    cmpq $8, %r9
    jge .Lnext_group
    
    # Load element at index r9 within group
    movq (%r11, %r9, 8), %rax
    
    # r10 = j = i - 1
    movq %r9, %r10
    decq %r10
    
.Lshift_loop:
    # Exit if j < 0
    testq %r10, %r10
    js .Linsert_here
    
    # Load element at index j
    movq (%r11, %r10, 8), %rcx
    
    # If a[j] <= a[i], we're done shifting
    cmpq %rax, %rcx
    jle .Linsert_here
    
    # Shift a[j] to a[j+1]
    movq %rcx, 8(%r11, %r10, 8)
    
    # Decrement j
    decq %r10
    jmp .Lshift_loop
    
.Linsert_here:
    # Insert element i at position j+1
    movq %rax, 8(%r11, %r10, 8)
    
    # Move to next element in group
    incq %r9
    jmp .Linsert_loop
    
.Lnext_group:
    # Move to next group
    incq %r8
    jmp .Louter_loop
    
.Lend:
    ret
