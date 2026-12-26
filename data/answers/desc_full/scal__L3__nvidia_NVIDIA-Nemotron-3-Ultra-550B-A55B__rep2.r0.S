.text
.globl scal
.type scal, @function
scal:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double*)
    
    # Broadcast scalar 'a' to all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Compute number of 4-element chunks
    mov %rdi, %rcx
    shr $2, %rcx              # rcx = n / 4
    jz 1f                     # if zero, skip vector loop
    
    # Vector loop: process 4 doubles per iteration
2:
    vmovupd (%rsi), %ymm1     # load 4 doubles (unaligned)
    vmulpd %ymm0, %ymm1, %ymm1 # multiply by a
    vmovupd %ymm1, (%rsi)     # store back
    add $32, %rsi             # advance pointer by 32 bytes
    dec %rcx
    jnz 2b
    
    # Clean up upper YMM state to avoid AVX-SSE transition penalties
    vzeroupper
    
1:
    # Handle remainder (0-3 elements)
    and $3, %rdi              # rdi = n % 4
    jz 3f                     # if zero, done
    
    # Scalar loop for remaining elements
4:
    vmovsd (%rsi), %xmm1      # load one double
    vmulsd %xmm0, %xmm1, %xmm1 # multiply by a (low 64 bits of xmm0)
    vmovsd %xmm1, (%rsi)      # store back
    add $8, %rsi
    dec %rdi
    jnz 4b
    
3:
    ret
.size scal, .-scal
