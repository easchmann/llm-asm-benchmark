.section .text
.globl popcount
popcount:
    # rdi = n
    # rsi = a
    # rdx = counts
    
    xorq %rax, %rax         # i = 0
    
.Lloop:
    cmpq %rdi, %rax         # if (i >= n)
    jge .Lend
    
    movq (%rsi, %rax, 8), %rcx  # v = a[i]
    xorq %r8, %r8           # c = 0
    
.Linner:
    testq %rcx, %rcx        # if (v == 0)
    jz .Ldone
    
    movq %rcx, %r9
    decq %r9                # r9 = v - 1
    andq %r9, %rcx          # v &= v - 1
    incq %r8                # c++
    
    jmp .Linner
    
.Ldone:
    movq %r8, (%rdx, %rax, 8)  # counts[i] = c
    incq %rax               # i++
    jmp .Lloop
    
.Lend:
    ret
