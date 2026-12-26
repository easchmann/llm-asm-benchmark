.globl lower_bound

lower_bound:
    push r12
    push r13
    
    xor r9, r9              # r9 = t (query counter) = 0
    
.L_query_loop:
    cmp r9, rdx
    jge .L_done
    
    mov rax, [rcx + r9*8]   # rax = keys[t]
    
    xor r10, r10            # r10 = lo = 0
    mov r11, rdi            # r11 = hi = n
    
.L_binary_search:
    cmp r10, r11
    jge .L_store
    
    # mid = lo + (hi - lo) / 2
    mov r12, r11
    sub r12, r10
    shr r12, 1
    add r12, r10
    
    mov r13, [rsi + r12*8]  # r13 = sorted[mid]
    
    cmp r13, rax            # sorted[mid] < keys[t]?
    jge .L_adjust_high
    
    # sorted[mid] < keys[t]: lo = mid + 1
    lea r10, [r12 + 1]
    jmp .L_binary_search
    
.L_adjust_high:
    # sorted[mid] >= keys[t]: hi = mid
    mov r11, r12
    jmp .L_binary_search
    
.L_store:
    mov [r8 + r9*8], r10    # idx[t] = lo
    
    inc r9
    jmp .L_query_loop
    
.L_done:
    pop r13
    pop r12
    ret
