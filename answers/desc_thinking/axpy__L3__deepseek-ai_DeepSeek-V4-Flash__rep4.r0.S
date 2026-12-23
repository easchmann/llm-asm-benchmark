.text
.globl axpy
axpy:
    # Function: void axpy(long n, double a, const double *x, double *y)
    # System V ABI: %rdi = n, %xmm0 = a, %rsi = x, %rdx = y
    # Returns nothing.

    # Save non-volatile registers we will use
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # Keep y pointer in %r12, x pointer in %r13
    mov %rdx, %r12        # r12 = y
    mov %rsi, %r13        # r13 = x
    
    # Broadcast scalar a to all lanes (for AVX/SSE use)
    vbroadcastsd %xmm0, %ymm0   # broadcast a into all 4 doubles of ymm0
    
    # Main loop: process 4 elements at a time if possible
    mov %rdi, %rax        # rax = n
    mov %rax, %rcx
    shr $2, %rcx          # rcx = n / 4 (number of 4-element groups)
    and $3, %rax          # rax = n % 4 (remainder)
    
    # Pointers for vector loads
    mov %r13, %r8         # r8 = x_ptr
    mov %r12, %r9         # r9 = y_ptr
    
    test %rcx, %rcx
    jz .Lremainder        # if no full vector groups, go to remainder
    
.Lvector_loop:
    # Process 4 doubles using AVX
    vmovupd (%r8), %ymm1       # load 4 x values
    vmovupd (%r9), %ymm2       # load 4 y values
    vfmadd231pd %ymm1, %ymm0, %ymm2   # y = a*x + y (fused multiply-add)
    vmovupd %ymm2, (%r9)       # store result back to y
    
    # Advance pointers
    add $32, %r8
    add $32, %r9
    
    dec %rcx
    jnz .Lvector_loop
    
.Lremainder:
    # Process remaining elements one at a time
    test %rax, %rax
    jz .Ldone             # if no remainder, done
    
    # Since remainder is 1-3, do scalar loop
    mov %rax, %rcx        # rcx = remainder count
    
.Lscalar_loop:
    movsd (%r8), %xmm1    # load x[i]
    movsd (%r9), %xmm2    # load y[i]
    mulsd %xmm0, %xmm1    # xmm1 = a * x[i]  (only low double of xmm0 used here)
    addsd %xmm1, %xmm2    # xmm2 = y[i] + a*x[i]
    movsd %xmm2, (%r9)    # store result
    
    add $8, %r8
    add $8, %r9
    
    dec %rcx
    jnz .Lscalar_loop
    
.Ldone:
    # Restore registers
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
