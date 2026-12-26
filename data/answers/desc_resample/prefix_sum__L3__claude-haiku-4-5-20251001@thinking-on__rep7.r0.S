.globl prefix_sum
.text
prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array)
    # rdx = out (output array)
    
    xor %rax, %rax       # sum = 0
    xor %rcx, %rcx       # i = 0
    
.loop:
    cmp %rcx, %rdi       # compare i with n
    jle .done            # if i >= n, exit loop
    
    add (%rsi, %rcx, 8), %rax    # sum += a[i]
    mov %rax, (%rdx, %rcx, 8)    # out[i] = sum
    
    inc %rcx              # i++
    jmp .loop
    
.done:
    ret
