.section .text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (pointer to input array)
    # rdx = out (pointer to output array)
    
    xor     %rax, %rax      # accumulator = 0
    xor     %rcx, %rcx      # i = 0
    
.Lloop:
    cmp     %rcx, %rdi      # if i >= n, done
    jle     .Ldone
    
    add     (%rsi, %rcx, 8), %rax  # accumulator += a[i]
    mov     %rax, (%rdx, %rcx, 8)  # out[i] = accumulator
    
    inc     %rcx            # i++
    jmp     .Lloop
    
.Ldone:
    ret
