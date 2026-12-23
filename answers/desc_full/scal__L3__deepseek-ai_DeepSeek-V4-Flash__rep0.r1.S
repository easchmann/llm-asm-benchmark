.globl scal
.type scal, @function

scal:
    # rdi = n (long)
    # xmm0 = a (double)
    # rdx = x (double*)
    
    # Broadcast a to all elements of ymm1
    vbroadcastsd %xmm0, %ymm1
    
    # Save original a for scalar tail
    # (xmm0 already contains a)
    
    # Initialize counter: start at 0
    xor %rcx, %rcx          # i = 0
    
    # Main loop - process 4 doubles at a time using AVX
.loop:
    # Check if i >= n
    cmp %rdi, %rcx
    jge .done
    
    # Check if at least 4 elements remain: i+4 <= n
    lea 4(%rcx), %rax       # rax = i+4
    cmp %rdi, %rax
    jg .tail                # if i+4 > n, not enough for vector
    
    # Process 4 doubles: x[i..i+3] *= a
    vmovupd (%rdx,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rcx,8)
    
    add $4, %rcx            # i += 4
    jmp .loop
    
.tail:
    # Process remaining 1-3 elements with scalar SSE2
    cmp %rdi, %rcx
    jge .done
    
    movsd (%rdx,%rcx,8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rdx,%rcx,8)
    
    inc %rcx                # i++
    jmp .tail
    
.done:
    vzeroupper
    ret
.size scal, .-scal
