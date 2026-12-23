.globl sort8
.type sort8, @function
sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array of longs)
    
    # Handle n == 0
    test rdi, rdi
    jz .Lend
    
    # rax = number of groups (n / 8)
    mov rax, rdi
    shr rax, 3
    
    # r8 = current group index
    xor r8, r8
    
.Louter_loop:
    cmp r8, rax
    jge .Lend
    
    # r11 = byte offset of first element in group r8 (r8 * 64)
    mov r11, r8
    shl r11, 6
    
    # r9 = element index within group (start at 1)
    mov r9, 1
    
.Linsert_loop:
    cmp r9, 8
    jge .Lnext_group
    
    # Load element at index r9 within group
    mov rax, [rsi + r11 + r9*8]
    
    # r10 = j = i - 1
    mov r10, r9
    dec r10
    
.Lshift_loop:
    # Exit if j < 0
    test r10, r10
    js .Linsert_here
    
    # Load element at index j
    mov rcx, [rsi + r11 + r10*8]
    
    # If a[j] <= a[i], we're done shifting
    cmp rcx, rax
    jle .Linsert_here
    
    # Shift a[j] to a[j+1]
    mov [rsi + r11 + r10*8 + 8], rcx
    
    # Decrement j
    dec r10
    jmp .Lshift_loop
    
.Linsert_here:
    # Insert element i at position j+1
    mov [rsi + r11 + r10*8 + 8], rax
    
    # Move to next element in group
    inc r9
    jmp .Linsert_loop
    
.Lnext_group:
    # Move to next group
    inc r8
    jmp .Louter_loop
    
.Lend:
    ret
