.text
.globl axpy

axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    # Compute: y[i] = a*x[i] + y[i] for i = 0..n-1
    
    vbroadcastsd %xmm0, %ymm0  # Broadcast a to 4 lanes
    
    mov     %rdi, %rcx
    shr     $2, %rcx            # rcx = n / 4
    
    test    %rcx, %rcx
    jz      .L_cleanup
    
.L_loop4:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)
    
    add     $32, %rsi
    add     $32, %rdx
    
    dec     %rcx
    jnz     .L_loop4
    
.L_cleanup:
    and     $3, %rdi            # rdi = n % 4
    test    %rdi, %rdi
    jz      .L_done
    
.L_loop1:
    movsd   (%rsi), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm0, %xmm1
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rdx)
    
    add     $8, %rsi
    add     $8, %rdx
    
    dec     %rdi
    jnz     .L_loop1
    
.L_done:
    ret
