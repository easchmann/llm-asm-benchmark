.globl scal
.type scal, @function

scal:
    # rdi = n (long)
    # rsi = a (double, in xmm0)
    # rdx = x (double*)
    
    # We will process in chunks of 4 doubles (32 bytes) using AVX
    # using vmulpd ymm0, ymm0, ymm1 where ymm1 = a broadcast.
    
    # Broadcast a to all elements of ymm1
    vbroadcastsd %xmm0, %ymm1
    
    # Loop over n elements, 4 at a time
    xor %rcx, %rcx          # i = 0 (index in elements)
.loop:
    cmp %rdi, %rcx          # if i >= n, done
    jge .done
    
    # Check if we have at least 4 remaining
    lea 4(%rcx), %rax       # i+4
    cmp %rdi, %rax          # if i+4 > n, do scalar tail
    jg .tail
    
    # Process 4 doubles
    vmovupd (%rdx,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rcx,8)
    
    add $4, %rcx
    jmp .loop
    
.tail:
    # Process remaining elements (1-3) with scalar SSE2
    # We'll just handle one at a time.
    cmp %rdi, %rcx
    jge .done
    movsd (%rdx,%rcx,8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rdx,%rcx,8)
    inc %rcx
    jmp .tail
    
.done:
    vzeroupper               # clear upper ymm state (good practice)
    ret
.size scal, .-scal
