.globl axpy
.text

axpy:
    # Function prologue not needed (leaf function, no push/pop required)
    
    # Arguments:
    # rdi = n
    # xmm0 = a
    # rsi = x
    # rdx = y
    
    # Check if n >= 8 for vectorized path
    cmp $8, %rdi
    jl .Lscalar
    
    # Vectorized path (process 8 doubles at a time)
    mov %rdi, %rcx          # save n
    shr $3, %rcx            # rcx = n / 8 (number of 8-vector iterations)
    test %rcx, %rcx
    jz .Lscalar             # if less than 8 elements, go scalar
    
    # Broadcast 'a' to all lanes
    vbroadcastsd %xmm0, %ymm1
    
    .Lvector_loop:
        vmovupd (%rsi), %ymm2           # load 4 doubles from x
        vmovupd (%rdx), %ymm3           # load 4 doubles from y
        vfmadd231pd %ymm2, %ymm1, %ymm3 # y = y + a*x
        vmovupd %ymm3, (%rdx)           # store back to y
        
        # Advance pointers
        add $32, %rsi                   # move past 4 doubles (32 bytes)
        add $32, %rdx
        add $32, %rdi                   # subtract 4 elements from count (use rdi)
        
        dec %rcx
        jnz .Lvector_loop
    
    # Handle leftover elements < 8 (could be 0-7)
    test %rdi, %rdi
    jz .Ldone
    
    .Lscalar:
        # Scalar loop for remaining elements
        mov %rdi, %rcx                  # number of elements
    .Lscalar_loop:
        movsd (%rsi), %xmm1             # load x[i]
        mulsd %xmm0, %xmm1              # xmm1 = a * x[i]
        addsd (%rdx), %xmm1             # xmm1 = a*x[i] + y[i]
        movsd %xmm1, (%rdx)             # store y[i]
        
        add $8, %rsi
        add $8, %rdx
        dec %rcx
        jnz .Lscalar_loop
    
    .Ldone:
    vzeroupper                          # clear upper ymm registers for ABI compliance
    ret
