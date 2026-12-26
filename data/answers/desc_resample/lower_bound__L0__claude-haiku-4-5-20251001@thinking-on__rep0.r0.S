.globl lower_bound
lower_bound:
    push r12
    push r13
    push r14
    
    xor r12, r12        # t = 0
    
.outer_loop:
    cmp r12, rdx        # if t >= q
    jge .done
    
    mov rax, [rcx + r12*8]  # rax = keys[t]
    
    xor r13, r13        # lo = 0
    mov r14, rdi        # hi = n
    
.binary_search:
    cmp r13, r14        # if lo >= hi
    jge .binary_done
    
    mov r10, r14
    sub r10, r13        # r10 = hi - lo
    shr r10, 1          # r10 = (hi - lo) / 2
    add r10, r13        # r10 = lo + (hi - lo) / 2
    
    mov r11, [rsi + r10*8]  # r11 = sorted[mid]
    
    cmp r11, rax        # compare sorted[mid] with keys[t]
    jge .else_branch    # if sorted[mid] >= keys[t]
    
    lea r13, [r10 + 1]  # lo = mid + 1
    jmp .binary_search
    
.else_branch:
    mov r14, r10        # hi = mid
    jmp .binary_search
    
.binary_done:
    mov [r8 + r12*8], r13   # idx[t] = lo
    
    inc r12
    jmp .outer_loop
    
.done:
    pop r14
    pop r13
    pop r12
    ret
