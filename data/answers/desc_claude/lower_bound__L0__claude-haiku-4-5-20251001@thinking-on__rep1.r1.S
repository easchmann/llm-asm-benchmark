.globl lower_bound
lower_bound:
    # Save parameters we'll reuse
    mov r12, rdx        # q
    mov r13, rcx        # keys
    
    # Initialize query loop
    xor r9, r9          # t = 0
    
.query_loop:
    cmp r9, r12         
    jge .finish
    
    # Get current key
    mov r10, [r13 + r9*8]  
    
    # Initialize binary search bounds
    xor r11, r11        # lo = 0
    mov rax, rdi        # hi = n
    
.binary_loop:
    cmp r11, rax        
    jge .search_done
    
    # Calculate mid = lo + (hi - lo) / 2
    mov rcx, rax
    sub rcx, r11
    shr rcx, 1
    add rcx, r11        # mid in rcx
    
    # Load sorted[mid]
    mov rdx, [rsi + rcx*8]  
    
    # Compare and update bounds
    cmp rdx, r10        
    jge .no_increment   
    
    # lo = mid + 1
    mov r11, rcx
    inc r11             
    jmp .binary_loop
    
.no_increment:
    # hi = mid
    mov rax, rcx        
    jmp .binary_loop
    
.search_done:
    # Store result
    mov [r8 + r9*8], r11    
    
    # Next query
    inc r9
    jmp .query_loop
    
.finish:
    ret
