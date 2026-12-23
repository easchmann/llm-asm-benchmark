.globl lower_bound
lower_bound:
    # rdi = n (number of elements in sorted)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    # Save callee-saved registers
    push r12
    push r13
    
    # Initialize query loop counter
    xor r9, r9          # t = 0
    
.loop_queries:
    cmp r9, rdx         # if (t >= q)
    jge .done           #   exit
    
    # Initialize binary search variables
    xor r10, r10        # lo = 0
    mov r11, rdi        # hi = n
    
    # Load keys[t]
    mov rax, [rcx + r9*8]
    
.while_loop:
    cmp r10, r11        # if (lo >= hi)
    jge .while_done     #   exit binary search
    
    # Calculate mid = lo + (hi - lo) / 2
    mov r12, r11        
    sub r12, r10        # r12 = hi - lo
    shr r12, 1          # r12 = (hi - lo) / 2
    add r12, r10        # r12 = lo + (hi - lo) / 2
    
    # Load sorted[mid] and compare with keys[t]
    mov r13, [rsi + r12*8]  # r13 = sorted[mid]
    cmp r13, rax            # compare sorted[mid] with keys[t]
    jl .less_than           # if sorted[mid] < keys[t], jump
    
    # sorted[mid] >= keys[t], so hi = mid
    mov r11, r12
    jmp .while_loop
    
.less_than:
    # sorted[mid] < keys[t], so lo = mid + 1
    lea r10, [r12 + 1]
    jmp .while_loop
    
.while_done:
    # Store lo in idx[t]
    mov [r8 + r9*8], r10
    
    # Advance to next query
    inc r9
    jmp .loop_queries
    
.done:
    # Restore callee-saved registers
    pop r13
    pop r12
    ret
