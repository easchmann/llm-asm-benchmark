.section .text
.globl prefix_sum
prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    xorq %rax, %rax      # rax = sum = 0
    xorq %rcx, %rcx      # rcx = i = 0
    
.Lloop:
    cmpq %rdi, %rcx      # if i >= n, exit loop
    jge .Ldone
    
    # sum += a[i]
    addq (%rsi, %rcx, 8), %rax  # rax += a[i]
    
    # out[i] = sum
    movq %rax, (%rdx, %rcx, 8)  # out[i] = rax
    
    incq %rcx            # i++
    jmp .Lloop
    
.Ldone:
    ret
