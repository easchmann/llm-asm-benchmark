.globl prefix_sum
prefix_sum:
    # rdi = n
    # rsi = a (const long *a)
    # rdx = out (long *out)
    
    xorq %r8, %r8           # sum = 0
    xorq %rcx, %rcx         # i = 0
    
.loop:
    cmpq %rdi, %rcx         # if i >= n
    jge .done
    
    movq (%rsi, %rcx, 8), %rax   # rax = a[i]
    addq %rax, %r8               # sum += a[i]
    movq %r8, (%rdx, %rcx, 8)    # out[i] = sum
    
    incq %rcx                # i++
    jmp .loop
    
.done:
    ret
