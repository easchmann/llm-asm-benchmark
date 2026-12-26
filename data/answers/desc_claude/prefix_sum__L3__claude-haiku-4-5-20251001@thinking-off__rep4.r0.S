.globl prefix_sum
.type prefix_sum, @function

/*
 * void prefix_sum(long n, const long *a, long *out)
 * 
 * Arguments (System V calling convention):
 *   rdi = n (number of elements)
 *   rsi = a (input array pointer)
 *   rdx = out (output array pointer)
 */

prefix_sum:
    # Handle edge case where n <= 0
    test    %rdi, %rdi
    jle     .return
    
    # Initialize sum to 0
    xor     %rax, %rax          # sum = 0
    xor     %rcx, %rcx          # loop counter = 0
    
.loop:
    # Load a[i]
    mov     (%rsi, %rcx, 8), %r8  # r8 = a[i]
    
    # Add to running sum
    add     %r8, %rax           # sum += a[i]
    
    # Store sum to out[i]
    mov     %rax, (%rdx, %rcx, 8)  # out[i] = sum
    
    # Increment counter and check loop condition
    inc     %rcx                # i++
    cmp     %rdi, %rcx          # compare i with n
    jl      .loop               # if i < n, continue loop
    
.return:
    ret
