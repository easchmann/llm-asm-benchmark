.globl popcount
popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to array of unsigned long)
    # rdx = counts (pointer to output array)
    
    xorq %rcx, %rcx         # i = 0
    
.loop:
    cmpq %rdi, %rcx         # compare i with n
    jge .done                # if i >= n, return
    
    movq (%rsi, %rcx, 8), %rax  # v = a[i]
    xorq %r8, %r8            # c = 0
    
.bit_loop:
    testq %rax, %rax        # test if v == 0
    jz .bit_done             # if v == 0, break
    
    movq %rax, %r9           # r9 = v
    decq %r9                 # r9 = v - 1
    andq %r9, %rax           # v &= v - 1
    incq %r8                 # c++
    jmp .bit_loop
    
.bit_done:
    movq %r8, (%rdx, %rcx, 8)   # counts[i] = c
    incq %rcx                # i++
    jmp .loop
    
.done:
    ret
