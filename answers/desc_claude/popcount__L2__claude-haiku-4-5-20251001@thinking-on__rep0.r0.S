.globl popcount
popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long array for output)
    
    xor %rcx, %rcx              # i = 0
    
.L_loop:
    movq (%rsi, %rcx, 8), %rax  # rax = a[i]
    popcnt %rax, %rax           # rax = popcount(a[i])
    movq %rax, (%rdx, %rcx, 8)  # counts[i] = rax
    
    incq %rcx                    # i++
    cmpq %rdi, %rcx              # compare i with n
    jl .L_loop                   # loop while i < n
    
    ret
