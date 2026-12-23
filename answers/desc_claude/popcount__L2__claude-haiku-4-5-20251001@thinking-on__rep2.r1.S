.text
.globl popcount
popcount:
    xorq %rcx, %rcx         # i = 0
    
.loop:
    cmpq %rcx, %rdi         # if i >= n
    jge .done
    
    movq (%rsi, %rcx, 8), %rax   # rax = a[i]
    xorq %r8, %r8                # count = 0
    
.bit_loop:
    testq %rax, %rax         # if rax == 0
    jz .bit_done
    
    leaq -1(%rax), %r9       # r9 = rax - 1
    andq %r9, %rax           # rax &= rax - 1 (clears lowest set bit)
    incq %r8                 # count++
    jmp .bit_loop
    
.bit_done:
    movq %r8, (%rdx, %rcx, 8)   # counts[i] = count
    incq %rcx
    jmp .loop
    
.done:
    ret
