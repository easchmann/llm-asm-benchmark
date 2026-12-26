.globl popcount
.text
popcount:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long array for output)
    
    xorq %rax, %rax            # rax will be our loop counter (i)
    
.loop:
    cmpq %rdi, %rax            # if i >= n, we're done
    jge .done
    
    movq (%rsi,%rax,8), %rcx   # rcx = a[i] (load 64-bit value)
    
    # Count the number of set bits in rcx using the popcnt instruction
    popcntq %rcx, %r8          # r8 = number of 1-bits in rcx
    
    movq %r8, (%rdx,%rax,8)    # counts[i] = r8
    
    incq %rax                  # i++
    jmp .loop
    
.done:
    ret
