.globl lower_bound
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    
    push r12                # Preserve callee-saved register
    
    xor r9, r9              # t = 0
    
.outer_loop:
    cmp r9, rdx             # if (t >= q)
    jge .done               # break
    
    mov rax, [rcx + r9*8]   # rax = keys[t]
    xor r10, r10            # lo = 0
    mov r11, rdi            # hi = n
    
.search:
    cmp r10, r11            # if (lo >= hi)
    jge .found              # break binary search
    
    # Compute mid = (lo + hi) / 2
    lea r12, [r10 + r11]    # r12 = lo + hi
    shr r12, 1              # r12 = (lo + hi) / 2
    
    # Compare sorted[mid] with keys[t]
    cmp rax, [rsi + r12*8]  # sorted[mid] - keys[t]
    jge .right              # if sorted[mid] >= keys[t]
    
    # sorted[mid] < keys[t], so lo = mid + 1
    lea r10, [r12 + 1]
    jmp .search
    
.right:
    # sorted[mid] >= keys[t], so hi = mid
    mov r11, r12
    jmp .search
    
.found:
    # Store lower bound in idx[t]
    mov [r8 + r9*8], r10
    
    # Move to next key
    inc r9
    jmp .outer_loop
    
.done:
    pop r12                 # Restore r12
    ret
