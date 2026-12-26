.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # Arguments (System V calling convention):
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    # We'll compute prefix sum sequentially since parallel prefix sum
    # is complex and sequential is efficient for cache locality
    
    test    %rdi, %rdi          # Check if n > 0
    jle     .Lreturn            # Return if n <= 0
    
    xor     %rax, %rax          # rax = s (accumulator), initialized to 0
    xor     %rcx, %rcx          # rcx = i (loop counter)
    
.Lloop:
    cmp     %rcx, %rdi          # Check if i < n
    jle     .Lreturn
    
    # Load a[i]
    mov     (%rsi,%rcx,8), %r8  # r8 = a[i]
    
    # s = s + a[i]
    add     %r8, %rax           # rax += r8
    
    # out[i] = s
    mov     %rax, (%rdx,%rcx,8) # out[i] = rax
    
    # i++
    inc     %rcx
    jmp     .Lloop
    
.Lreturn:
    ret
