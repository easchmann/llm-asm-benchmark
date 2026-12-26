.globl prefix_sum
.text

prefix_sum:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    # Handle edge case: n <= 0
    cmp $0, %rdi
    jle .done
    
    # We'll use a scalar approach for simplicity and correctness
    # rax will hold the running sum
    xor %rax, %rax          # s = 0
    xor %rcx, %rcx          # i = 0
    
.loop:
    cmp %rcx, %rdi           # if (i < n)
    jle .done
    
    # s += a[i]
    add (%rsi, %rcx, 8), %rax   # rax += a[i] (a[i] is at address rsi + i*8)
    
    # out[i] = s
    mov %rax, (%rdx, %rcx, 8)   # out[i] = s (store at rdx + i*8)
    
    # i++
    inc %rcx
    jmp .loop
    
.done:
    ret
