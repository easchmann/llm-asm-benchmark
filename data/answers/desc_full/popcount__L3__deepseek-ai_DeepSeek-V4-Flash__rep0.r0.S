.globl popcount
.text

popcount:
    # rdi = n
    # rsi = a
    # rdx = counts
    
    # We process 4 elements at a time using AVX2
    # Loop counter
    xor     %ecx, %ecx          # i = 0
    
    # Main loop: process 4 at a time
.Lloop4:
    cmp     $4, %rdi            # if (n - i < 4) break
    jl      .Lloop1
    
    # Load 4 unsigned longs from a
    vmovdqu (%rsi,%rcx,8), %ymm0   # ymm0 = a[i], a[i+1], a[i+2], a[i+3]
    
    # Popcount each 64-bit lane
    vpsadbw %ymm0, %ymm0, %ymm1    # This computes sum of bytes, not popcount
    # We need a better approach: use the POPCNT instruction per lane
    # Since POPCNT is scalar, we extract each lane
    vpextrq $0, %xmm0, %rax
    popcnt  %rax, %rax
    mov     %rax, (%rdx,%rcx,8)    # counts[i] = popcount(a[i])
    
    vpextrq $1, %xmm0, %rax
    popcnt  %rax, %rax
    mov     %rax, 8(%rdx,%rcx,8)   # counts[i+1]
    
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $0, %xmm1, %rax
    popcnt  %rax, %rax
    mov     %rax, 16(%rdx,%rcx,8)  # counts[i+2]
    
    vpextrq $1, %xmm1, %rax
    popcnt  %rax, %rax
    mov     %rax, 24(%rdx,%rcx,8)  # counts[i+3]
    
    add     $4, %rcx               # i += 4
    sub     $4, %rdi               # n -= 4
    jmp     .Lloop4
    
    # Handle remaining elements (0-3)
.Lloop1:
    test    %rdi, %rdi
    jz      .Ldone
    
    mov     (%rsi,%rcx,8), %rax
    popcnt  %rax, %rax
    mov     %rax, (%rdx,%rcx,8)
    
    inc     %rcx                   # i++
    dec     %rdi                   # n--
    jmp     .Lloop1
    
.Ldone:
    vzeroupper
    ret
