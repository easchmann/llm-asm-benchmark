    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    # Arguments:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = const double *x
    # rdx = double *y
    
    # Broadcast a to ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Check if n >= 4
    mov     %rdi, %r8
    shr     $2, %r8            # r8 = n/4
    je      .Ltail_only        # if n < 4, go to tail
    
    # Vectorized loop - 4 elements at a time
    xor     %ecx, %ecx         # i = 0
.Lloop:
    vmovupd (%rsi,%rcx,8), %ymm1   # load 4 x elements
    vmovupd (%rdx,%rcx,8), %ymm2   # load 4 y elements
    vmulpd  %ymm1, %ymm0, %ymm3    # ymm3 = a * x
    vaddpd  %ymm3, %ymm2, %ymm2    # ymm2 = y + a*x
    vmovupd %ymm2, (%rdx,%rcx,8)   # store result
    add     $4, %ecx
    cmp     %r8d, %ecx
    jl      .Lloop
    
    # Process remaining elements
    mov     %edi, %eax
    and     $3, %eax
    jz      .Ldone
    
    # Tail elements - scalar loop
    mov     %eax, %ecx             # tail count
    lea     (%rsi,%r8,8), %rsi     # advance x to tail position (r8*4*2 = r8*8 bytes for 4 elements each)
    lea     (%rdx,%r8,8), %rdx     # advance y to tail position
.Ltail:
    movsd   (%rsi), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %ecx
    jnz     .Ltail
    jmp     .Ldone
    
.Ltail_only:
    # n < 4, just scalar loop
    mov     %rdi, %rcx
.Ltail_scalar:
    movsd   (%rsi), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Ltail_scalar

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy
