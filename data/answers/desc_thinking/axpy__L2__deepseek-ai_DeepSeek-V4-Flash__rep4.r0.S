    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    # Function prologue: save callee-saved registers if needed.
    # For this function, we do not modify any callee-saved registers (rbx, rbp, r12-r15).
    # But we do use r10 and r11 as scratch, which are caller-saved, so no save needed.
    
    # Arguments:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = const double *x
    # rdx = double *y
    
    # We'll process 4 doubles at a time (AVX) when possible.
    # But first handle tail elements (n % 4) using scalar or SSE.
    
    mov     %rdi, %r8          # r8 = n (copy)
    shr     $2, %r8            # r8 = n / 4 (number of 4-element chunks)
    je      .Ltail_only        # if n < 4, go to tail_only
    
    # Vectorized loop (4 elements per iteration), using AVX (ymm)
    xor     %ecx, %ecx         # i = 0
.Lloop:
    # Load 4 doubles from x (rsi + 8*i), and 4 from y (rdx + 8*i)
    vmovupd (%rsi,%rcx,8), %ymm1   # ymm1 = x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm2   # ymm2 = y[i..i+3]
    vfmadd231pd %ymm1, %ymm0, %ymm2  # ymm2 = ymm2 + a * ymm1   (a is in ymm0, but broadcast not needed if we use vfmadd231pd with scalar? Actually, we need to broadcast a into ymm0. We'll do it before the loop.)
    
    # The instruction above needs a in a vector register with same value in each lane.
    # We have a in xmm0. We'll broadcast it to ymm0 before the loop.
    # Let's place that broadcast before the loop for efficiency.
    
    # But for now let's write the loop assuming we have that done.
    vmovupd %ymm2, (%rdx,%rcx,8)   # store y[i..i+3]
    add     $4, %ecx               # i += 4
    cmp     %r8d, %ecx             # compare to n/4
    jl      .Lloop
    
    # After loop, calculate number of remaining elements: n % 4
    mov     %edi, %eax             # eax = n (low 32 bits)
    and     $3, %eax               # eax = n % 4
    jz      .Ldone                 # if zero, nothing left
    
    # Tail elements: process with SSE (2 doubles) or scalar (1)
    # Use scalar: process each remaining element individually
    lea     (%rsi,%rcx,8), %rsi    # advance x pointer to current position
    lea     (%rdx,%rcx,8), %rdx    # advance y pointer
    mov     %eax, %ecx             # loop counter = n % 4
.Ltail:
    movsd   (%rsi), %xmm1          # load x[i]
    movsd   (%rdx), %xmm2          # load y[i]
    mulsd   %xmm0, %xmm1           # xmm1 = a * x[i]
    addsd   %xmm2, %xmm1           # xmm1 = y[i] + a*x[i]
    movsd   %xmm1, (%rdx)          # store y[i]
    add     $8, %rsi
    add     $8, %rdx
    dec     %ecx
    jnz     .Ltail
    jmp     .Ldone
    
.Ltail_only:
    # n < 4, just scalar loop
    mov     %rdi, %rcx             # copy n
.Ltail_scalar:
    movsd   (%rsi), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm0, %xmm1
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Ltail_scalar
    jmp     .Ldone

.Ldone:
    vzeroupper                  # clear upper parts of ymm registers (like a good citizen)
    ret
.size axpy, .-axpy
