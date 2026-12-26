.globl lower_bound
lower_bound:
    # rdi = n (number of elements in sorted array)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries)
    # rcx = keys (pointer to query keys)
    # r8 = idx (pointer to output indices)
    
    xor r9, r9          # r9 = t (query counter, starts at 0)
    
.loop_queries:
    cmp r9, rdx         # for each query t < q
    jge .done
    
    xor r10, r10        # lo = 0
    mov r11, rdi        # hi = n
    mov r12, [rcx + r9*8]  # r12 = keys[t]
    
.loop_binary:
    cmp r10, r11        # while (lo < hi)
    jge .binary_done
    
    # Calculate mid = lo + (hi - lo) / 2
    mov rax, r11        # rax = hi
    sub rax, r10        # rax = hi - lo
    shr rax, 1          # rax = (hi - lo) / 2
    add rax, r10        # rax = lo + (hi - lo) / 2
    
    # Load sorted[mid] and compare with keys[t]
    mov r13, [rsi + rax*8]  # r13 = sorted[mid]
    cmp r13, r12        # compare sorted[mid] with keys[t]
    jl .update_lo       # if sorted[mid] < keys[t], jump
    
    # else: hi = mid
    mov r11, rax
    jmp .loop_binary
    
.update_lo:
    # lo = mid + 1
    lea r10, [rax + 1]
    jmp .loop_binary
    
.binary_done:
    # idx[t] = lo
    mov [r8 + r9*8], r10
    
    # Next query
    inc r9
    jmp .loop_queries
    
.done:
    ret
