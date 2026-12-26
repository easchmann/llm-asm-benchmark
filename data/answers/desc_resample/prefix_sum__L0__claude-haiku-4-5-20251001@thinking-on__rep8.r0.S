.globl prefix_sum
.text
prefix_sum:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    xor %rax, %rax         # sum = 0 (accumulator for running prefix sum)
    xor %rcx, %rcx         # i = 0 (loop counter)
    test %rdi, %rdi        # if n <= 0, skip loop
    jle .done
    
.loop:
    addq (%rsi, %rcx, 8), %rax    # sum += a[i] (load a[i] and add to sum)
    movq %rax, (%rdx, %rcx, 8)    # out[i] = sum (store sum to output)
    inc %rcx                       # i++
    cmp %rcx, %rdi                 # i < n?
    jl .loop
    
.done:
    ret
