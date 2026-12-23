.globl popcount
popcount:
    xor %rcx, %rcx      # rcx = i = 0
    
.loop:
    cmp %rcx, %rdi      # if (i >= n)
    jle .done           # exit outer loop
    
    mov (%rsi, %rcx, 8), %rax   # rax = a[i]
    
    xor %r8, %r8        # r8 = count = 0
    
.inner_loop:
    test %rax, %rax     # if (v == 0)
    jz .inner_done      # exit inner loop
    
    lea -1(%rax), %r9   # r9 = v - 1
    and %r9, %rax       # rax = v & (v - 1)
    
    inc %r8             # count++
    
    jmp .inner_loop
    
.inner_done:
    mov %r8, (%rdx, %rcx, 8)    # counts[i] = count
    
    inc %rcx            # i++
    jmp .loop
    
.done:
    ret
