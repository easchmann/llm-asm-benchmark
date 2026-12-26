.globl prefix_sum
.text
prefix_sum:
    # Arguments (System V AMD64 ABI):
    # %rdi = n (number of elements)
    # %rsi = a (pointer to input array)
    # %rdx = out (pointer to output array)
    
    xor %rax, %rax      # rax = running sum (initially 0)
    xor %rcx, %rcx      # rcx = loop counter (initially 0)
    
.L_loop:
    cmp %rdi, %rcx      # Compare rcx with rdi
    jge .L_done         # Jump if rcx >= rdi (loop complete)
    
    add (%rsi,%rcx,8), %rax  # sum += a[rcx]
    mov %rax, (%rdx,%rcx,8)  # out[rcx] = sum
    
    inc %rcx             # rcx++
    jmp .L_loop
    
.L_done:
    ret
