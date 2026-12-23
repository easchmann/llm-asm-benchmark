.globl axpy
.type axpy, @function
axpy:
    # System V AMD64 ABI arguments:
    # rdi = n (number of elements)
    # xmm0 = a (scalar multiplier)
    # rsi = x (input vector pointer)
    # rdx = y (input/output vector pointer)
    
    # Early return if n <= 0
    test %rdi, %rdi
    jz .Ldone
    
    # Allocate stack space to save parameters
    sub $16, %rsp
    
    # Save 'a' on stack and 'n' in r8
    movsd %xmm0, (%rsp)
    mov %rdi, %r8
    
    # Broadcast 'a' to all 4 lanes of ymm0 for AVX2 vectorization
    vbroadcastsd (%rsp), %ymm0
    
    # Initialize index counter to zero
    xor %rcx, %rcx
    
    # Calculate number of 4-element chunks
    mov %r8, %r9
    shr $2, %r9           # r9 = n / 4
    
    # Vector loop: process 4 doubles at a time
.Lloop_vec:
    test %r9, %r9
    jz .Lloop_scalar_setup
    
    # Load 4 elements from x[rcx:rcx+4]
    vmovupd (%rsi, %rcx, 8), %ymm1
    
    # Load 4 elements from y[rcx:rcx+4]
    vmovupd (%rdx, %rcx, 8), %ymm2
    
    # Multiply x by a
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Add to y
    vaddpd %ymm1, %ymm2, %ymm2
    
    # Store result back to y
    vmovupd %ymm2, (%rdx, %rcx, 8)
    
    # Advance to next 4 elements (4 * 8 bytes = 32 bytes)
    add $4, %rcx
    
    # Loop
    dec %r9
    jnz .Lloop_vec
    
.Lloop_scalar_setup:
    # Restore 'a' from stack for scalar loop
    movsd (%rsp), %xmm0
    
    # Calculate remaining element count (n % 4)
    mov %r8, %r9
    and $3, %r9
    
    # Scalar loop: process remaining 0-3 elements
.Lloop_scalar:
    test %r9, %r9
    jz .Ldone_cleanup
    
    # Load one double from x[rcx]
    movsd (%rsi, %rcx, 8), %xmm1
    
    # Load one double from y[rcx]
    movsd (%rdx, %rcx, 8), %xmm2
    
    # Multiply x[rcx] by a
    mulsd %xmm0, %xmm1
    
    # Add to y[rcx]
    addsd %xmm1, %xmm2
    
    # Store result back to y[rcx]
    movsd %xmm2, (%rdx, %rcx, 8)
    
    # Advance to next element
    inc %rcx
    
    # Loop
    dec %r9
    jnz .Lloop_scalar
    
.Ldone_cleanup:
    # Deallocate stack space
    add $16, %rsp
    
.Ldone:
    ret
