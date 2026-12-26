.globl prefix_sum
.p2align 4
prefix_sum:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements)
    # rsi = a (pointer to input array)
    # rdx = out (pointer to output array)
    
    # Check if n <= 0 (shouldn't happen per spec, but be safe)
    test    %rdi, %rdi
    jle     .Ldone
    
    # Initialize accumulator to 0
    xor     %rax, %rax        # s = 0
    xor     %rcx, %rcx        # i = 0
    
.Lloop:
    # Load a[i]
    mov     (%rsi, %rcx, 8), %r8
    
    # s += a[i]
    add     %r8, %rax
    
    # out[i] = s
    mov     %rax, (%rdx, %rcx, 8)
    
    # i++
    inc     %rcx
    
    # if i < n, continue
    cmp     %rcx, %rdi
    jg      .Lloop
    
.Ldone:
    ret
