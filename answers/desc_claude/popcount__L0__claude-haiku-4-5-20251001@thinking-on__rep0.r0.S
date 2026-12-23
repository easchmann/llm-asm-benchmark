.global popcount
popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to array of unsigned long)
    # rdx = counts (pointer to output array)
    
    xor rcx, rcx        # i = 0
    
.loop:
    cmp rcx, rdi        # if (i >= n)
    jge .done           #   return
    
    mov rax, [rsi + rcx*8]  # v = a[i]
    xor r8, r8          # c = 0
    
.bit_loop:
    test rax, rax       # if (v == 0)
    jz .bit_done        #   break
    
    mov r9, rax         # r9 = v
    dec r9              # r9 = v - 1
    and rax, r9         # v &= v - 1 (clear lowest set bit)
    inc r8              # c++
    jmp .bit_loop
    
.bit_done:
    mov [rdx + rcx*8], r8   # counts[i] = c
    inc rcx              # i++
    jmp .loop
    
.done:
    ret
