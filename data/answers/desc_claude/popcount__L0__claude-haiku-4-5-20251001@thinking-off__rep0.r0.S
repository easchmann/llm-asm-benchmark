.globl popcount
.text
popcount:
    # rdi = n
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long array for output)
    
    xor     %rcx, %rcx          # i = 0
    
.Lloop_start:
    cmp     %rcx, %rdi          # compare i with n
    jle     .Lend               # if i >= n, exit
    
    # Load a[i]
    mov     (%rsi,%rcx,8), %rax # rax = a[i]
    
    # Count set bits
    xor     %r8, %r8            # count = 0
    
.Lcount_bits:
    test    %rax, %rax          # test if rax is zero
    jz      .Lcount_done
    
    # v &= v - 1
    lea     -1(%rax), %r9       # r9 = rax - 1
    and     %r9, %rax           # rax &= (rax - 1)
    
    inc     %r8                 # count++
    jmp     .Lcount_bits
    
.Lcount_done:
    # Store result in counts[i]
    mov     %r8, (%rdx,%rcx,8)  # counts[i] = count
    
    inc     %rcx                # i++
    jmp     .Lloop_start
    
.Lend:
    ret
