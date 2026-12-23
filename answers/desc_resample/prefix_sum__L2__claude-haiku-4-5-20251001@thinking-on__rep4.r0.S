.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Arguments (System V AMD64 ABI):
    # %rdi = n (number of elements)
    # %rsi = a (input array pointer)
    # %rdx = out (output array pointer)
    
    xor     %rax, %rax              # sum = 0 (accumulator)
    xor     %rcx, %rcx              # i = 0 (loop counter)
    
.Lloop:
    movq    (%rsi, %rcx, 8), %r8    # r8 = a[i]
    addq    %r8, %rax               # sum += a[i]
    movq    %rax, (%rdx, %rcx, 8)   # out[i] = sum
    incq    %rcx                    # i++
    cmpq    %rdi, %rcx              # compare i with n
    jl      .Lloop                  # jump if i < n
    
    ret
.size prefix_sum, .-prefix_sum
