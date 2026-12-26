.globl popcount

popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long array, output)
    
    test rdi, rdi
    jle .done
    
    xor rcx, rcx        # rcx = loop counter
    
.loop:
    cmp rcx, rdi
    jge .done
    
    # Load a[i]
    mov rax, [rsi + rcx*8]
    
    # Count set bits in rax using Brian Kernighan's algorithm
    xor r8, r8          # r8 = count
    
.count_loop:
    test rax, rax
    jz .count_done
    
    # v &= v - 1 (clear the lowest set bit)
    mov r9, rax
    dec r9
    and rax, r9
    
    # increment count
    inc r8
    
    jmp .count_loop
    
.count_done:
    # Store counts[i]
    mov [rdx + rcx*8], r8
    
    inc rcx
    jmp .loop
    
.done:
    ret
