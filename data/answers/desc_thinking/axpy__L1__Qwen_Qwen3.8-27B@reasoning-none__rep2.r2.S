    .text
    .globl axpy
    .type axpy, @function

axpy:
    # System V calling convention:
    #   %rdi = n
    #   %xmm0 = a
    #   %rsi = x
    #   %rdx = y
    #
    # Save callee-saved registers we use: %rbx, %r12, %r13
    pushq %rbx
    pushq %r12
    pushq %r13
    
    movq %rdi, %rbx    # rbx = n (remaining count)
    movq %rsi, %r12    # r12 = x pointer
    movq %rdx, %r13    # r13 = y pointer
    # %xmm0 holds a
    
    testq %rbx, %rbx
    jle .Laxpy_done
    
    # Save a in a callee-saved XMM register? No, XMM registers are caller-saved in System V.
    # So we can clobber xmm0. But we need 'a' throughout.
    # Let's use %xmm1 for the broadcast, and keep a in a memory location? 
    # Actually, we can just reload it or keep it. Since we only have 8 scalar registers (xmm0-xmm7),
    # and we are using xmm0-xmm4 in the scalar part, let's just be careful.
    # Actually, for the vector part, we need to broadcast 'a'.
    
    # Vector loop: 8 doubles at a time (256-bit AVX)
    cmpq $8, %rbx
    jb .Laxpy_scalar_entry
    
    # Broadcast a to ymm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = a (all 8 lanes)
    
.Laxpy_vec_loop:
    # Load x and y
    vmovupd (%r12), %ymm1        # ymm1 = x[0..7]
    vmovupd (%r13), %ymm2        # ymm2 = y[0..7]
    # Compute: y = a * x + y
    # vfmadd231pd %ymm1, %ymm0, %ymm2  =>  ymm2 = ymm0 * ymm1 + ymm2 = a * x + y
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%r13)
    
    addq $64, %r12
    addq $64, %r13
    subq $8, %rbx
    cmpq $8, %rbx
    jae .Laxpy_vec_loop
    
    # Remainder (0..7)
    testq %rbx, %rbx
    jz .Laxpy_done

.Laxpy_scalar_entry:
    # Scalar loop
.Laxpy_scalar_loop:
    movsd (%r12), %xmm1       # xmm1 = x[i]
    mulsd %xmm0, %xmm1        # xmm1 = a * x[i]
    movsd (%r13), %xmm2       # xmm2 = y[i]
    addsd %xmm1, %xmm2        # xmm2 = a*x[i] + y[i]
    movsd %xmm2, (%r13)
    
    addq $8, %r12
    addq $8, %r13
    decq %rbx
    testq %rbx, %rbx
    jnz .Laxpy_scalar_loop

.Laxpy_done:
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size axpy, .-axpy
