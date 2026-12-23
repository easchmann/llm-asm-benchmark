.text
.globl popcount
popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to input array)
    # rdx = counts (pointer to output array)
    
    xorq %rcx, %rcx       # rcx = 0 (loop counter)
    
.Lloop:
    cmpq %rdi, %rcx       # compare counter with n
    jge .Ldone            # if counter >= n, done
    
    movq (%rsi,%rcx,8), %rax    # load a[i] into rax
    popcntq %rax, %rax          # count set bits in rax
    movq %rax, (%rdx,%rcx,8)    # store count in counts[i]
    
    incq %rcx             # increment counter
    jmp .Lloop            # continue loop
    
.Ldone:
    ret
