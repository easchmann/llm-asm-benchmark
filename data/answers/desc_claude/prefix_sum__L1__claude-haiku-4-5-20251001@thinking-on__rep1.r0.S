.globl prefix_sum
prefix_sum:
    # rdi = n
    # rsi = a (const long*)
    # rdx = out (long*)
    
    xorq %rax, %rax        # s = 0 (running sum)
    xorq %rcx, %rcx        # i = 0 (loop counter)
    
    cmpq %rdi, %rcx        # check if i < n
    jge .Ldone             # if i >= n, we're done
    
.Lloop:
    movq (%rsi, %rcx, 8), %r8  # r8 = a[i]
    addq %r8, %rax             # s += a[i]
    movq %rax, (%rdx, %rcx, 8) # out[i] = s
    addq $1, %rcx              # i++
    cmpq %rdi, %rcx            # check if i < n
    jl .Lloop                  # if i < n, continue loop
    
.Ldone:
    ret
