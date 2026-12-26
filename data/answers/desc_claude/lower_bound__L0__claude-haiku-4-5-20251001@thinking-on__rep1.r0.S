.globl lower_bound
lower_bound:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8 = idx
    
    # Save rdx (q) and rcx (keys) since we'll use rdx and rcx as temporaries
    mov r12, rdx        # r12 = q
    mov r13, rcx        # r13 = keys
    
    xor r9, r9          # r9 = t (query counter)
    
.query_loop:
    cmp r9, r12         # if (t >= q) break
    jge .finish
    
    # Load keys[t]
    mov r10, [r13 + r9*8]  # r10 = keys[t]
    
    # Binary search initialization
    xor r11, r11        # r11 = lo = 0
    mov rax, rdi        # rax = hi = n
    
.binary_loop:
    cmp r11, rax        # while (lo < hi)
    jge .search_done
    
    # mid = lo + (hi - lo) / 2
    mov rcx, rax        # rcx = hi
    sub rcx, r11        # rcx = hi - lo
    shr rcx, 1          # rcx = (hi - lo) / 2
    add rcx, r11        # rcx = mid
    
    # Load sorted[mid]
    mov rdx, [rsi + rcx*8]  # rdx = sorted[mid]
    
    # if (sorted[mid] < keys[t])
    cmp rdx, r10        # compare sorted[mid] with keys[t]
    jge .no_increment   # if sorted[mid] >= keys[t], skip increment
    
    # lo = mid + 1
    mov r11, rcx
    inc r11
    jmp .binary_loop
    
.no_increment:
    # hi = mid
    mov rax, rcx
    jmp .binary_loop
    
.search_done:
    # idx[t] = lo
    mov [r8 + r9*8], r11
    
    # Next query
    inc r9
    jmp .query_loop
    
.finish:
    ret
