.globl lower_bound
lower_bound:
    push rbx
    
    xor r9, r9          # t = 0
    
.outer_loop:
    cmp r9, rdx         # if t >= q, exit
    jge .done
    
    # Load keys[t] once per outer iteration
    mov r10, [rcx + r9 * 8]   # r10 = keys[t]
    
    xor r11, r11        # lo = 0
    mov rbx, rdi        # hi = n
    
.binary_search:
    cmp r11, rbx        # if lo < hi?
    jge .search_done
    
    # mid = lo + (hi - lo) / 2
    mov rax, rbx
    sub rax, r11        # rax = hi - lo
    shr rax, 1          # rax = (hi - lo) / 2
    add rax, r11        # rax = mid
    
    # sorted[mid] < keys[t]?
    cmp qword [rsi + rax * 8], r10  # compare sorted[mid] with keys[t]
    jle .else_branch                # if sorted[mid] >= keys[t], jump
    
    # lo = mid + 1
    mov r11, rax
    inc r11
    jmp .binary_search
    
.else_branch:
    # hi = mid
    mov rbx, rax
    jmp .binary_search
    
.search_done:
    # idx[t] = lo
    mov [r8 + r9 * 8], r11
    
    # t++
    inc r9
    jmp .outer_loop
    
.done:
    pop rbx
    ret
