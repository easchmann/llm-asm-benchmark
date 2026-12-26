.globl axpy
.text
axpy:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double *)
    # rdx = y (double *)
    
    xor %rax, %rax              # i = 0
    cmp $4, %rdi                # if n < 4
    jb .scalar_only
    
    # Use AVX2 for bulk processing (4 doubles at a time)
    vbroadcastsd %xmm0, %ymm0  # Broadcast a to all 4 positions in ymm0
    mov %rdi, %rcx              # rcx = n
    sub $4, %rcx                # rcx = n - 4
    
.vector_loop:
    cmp %rcx, %rax              # if i > n - 4
    ja .scalar_only
    
    vmovupd (%rsi, %rax, 8), %ymm1      # Load x[i..i+3]
    vmovupd (%rdx, %rax, 8), %ymm2      # Load y[i..i+3]
    vmulpd %ymm0, %ymm1, %ymm1          # ymm1 = a * x[i..i+3]
    vaddpd %ymm1, %ymm2, %ymm2          # ymm2 = a * x[i..i+3] + y[i..i+3]
    vmovupd %ymm2, (%rdx, %rax, 8)      # Store back to y[i..i+3]
    
    add $4, %rax                        # i += 4
    jmp .vector_loop
    
.scalar_only:
.scalar_loop:
    cmp %rax, %rdi               # if i >= n
    jbe .done
    
    movsd (%rsi, %rax, 8), %xmm1        # xmm1 = x[i]
    movsd (%rdx, %rax, 8), %xmm2        # xmm2 = y[i]
    mulsd %xmm0, %xmm1                  # xmm1 = a * x[i]
    addsd %xmm1, %xmm2                  # xmm2 = a * x[i] + y[i]
    movsd %xmm2, (%rdx, %rax, 8)        # y[i] = result
    
    inc %rax                            # i++
    jmp .scalar_loop
    
.done:
    vzeroupper                          # Clear upper half of ymm registers
    ret
