.globl popcount
.text
popcount:
    # Register usage:
    # rdi = n
    # rsi = a
    # rdx = counts
    
    test %rdi, %rdi
    jle .Ldone          # if n <= 0, return (shouldn't happen per spec, but safe)
    
    xor %ecx, %ecx      # i = 0 (loop counter)
    
.Lloop:
    # Load a[i] and compute popcount
    movq (%rsi,%rcx,8), %rax   # rax = a[i]
    
    # Popcount using popcnt instruction (SSE4.2, but allowed)
    popcnt %rax, %rax
    
    # Store result
    movq %rax, (%rdx,%rcx,8)   # counts[i] = popcount(a[i])
    
    inc %rcx
    cmp %rdi, %rcx
    jl .Lloop
    
.Ldone:
    ret
