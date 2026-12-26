.globl popcount
.text
popcount:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long array for output)
    
    # We'll use a simple loop to process each element
    # For each unsigned long value, we count the set bits
    
    xor rax, rax            # rax will be our loop counter (i)
    
.loop:
    cmp rax, rdi            # if i >= n, we're done
    jge .done
    
    mov rcx, [rsi + rax*8]  # rcx = a[i] (load 64-bit value)
    
    # Count the number of set bits in rcx using the popcnt instruction
    # popcnt is available on modern x86-64 systems (Nehalem and later)
    # The instruction sets the destination to the population count
    xor r8, r8              # r8 will hold the count
    popcnt r8, rcx          # r8 = number of 1-bits in rcx
    
    mov [rdx + rax*8], r8   # counts[i] = r8
    
    inc rax                 # i++
    jmp .loop
    
.done:
    ret
