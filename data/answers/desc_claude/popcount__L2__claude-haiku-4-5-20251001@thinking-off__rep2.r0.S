.globl popcount
.type popcount, @function

popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to array of unsigned long)
    # rdx = counts (pointer to output array of long)
    
    test rdi, rdi
    jle .done
    
    xor rax, rax        # rax = i = 0
    
.loop:
    cmp rax, rdi
    jge .done
    
    # Load a[i]
    mov rcx, [rsi + rax*8]
    
    # Count population bits using POPCNT (available on most modern x86-64)
    popcnt r8, rcx
    
    # Store result in counts[i]
    mov [rdx + rax*8], r8
    
    # Next element
    inc rax
    jmp .loop
    
.done:
    ret
