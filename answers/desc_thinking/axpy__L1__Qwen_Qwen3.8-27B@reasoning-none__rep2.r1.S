    .text
    .globl axpy
    .type axpy, @function

axpy:
    # System V calling convention for C:
    #   %rdi = n (long)
    #   %xmm0 = a (double)
    #   %rsi = x (const double *)
    #   %rdx = y (double *)
    #
    # We need to preserve callee-saved registers: %rbx, %rbp, %r12-%r15
    # %rdi, %rsi, %rdx are caller-saved, so we can clobber them.
    # %xmm0 holds 'a' on entry. We'll need to keep it or reload it.
    
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    
    movq %rdi, %rbx    # rbx = n
    movq %rsi, %r12    # r12 = x
    movq %rdx, %r13    # r13 = y
    # %xmm0 already has a. We'll use it as-is for scalar, and broadcast for vector.
    
    testq %rbx, %rbx
    jle .Laxpy_done
    
    # Broadcast a into a YMM register for vector operations
    # We'll use %ymm1 to hold the broadcast of a
    vbroadcastsd %xmm0, %ymm1
    
    # Check if we can do at least one vector iteration (8 elements)
    cmpq $8, %rbx
    jb .Laxpy_scalar_entry
    
.Laxpy_vec_loop:
    # Load 8 doubles from x and y
    vmovupd (%r12), %ymm0       # ymm0 = x[0..7]
    vmovupd (%r13), %ymm2       # ymm2 = y[0..7]
    # Compute y[i] = a * x[i] + y[i]
    # Use FMA: vfmadd231pd src1, src2, dst => dst = dst + src1 * src2
    # We want: ymm2 = ymm1 (a) * ymm0 (x) + ymm2 (y)
    # vfmadd231pd ymm0, ymm1, ymm2  => ymm2 = ymm1 * ymm0 + ymm2? 
    # Let's check the encoding: vfmadd231pd src1, src2, dst => dst += src1 * src2
    # So: vfmadd231pd %ymm0, %ymm1, %ymm2 => ymm2 = ymm0 * ymm1 + ymm2
    # That gives x * a + y, which is what we want.
    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%r13)
    addq $64, %r12
    addq $64, %r13
    subq $8, %rbx
    cmpq $8, %rbx
    jae .Laxpy_vec_loop
    
    # Handle remainder (0 to 7 elements)
    testq %rbx, %rbx
    jz .Laxpy_done

.Laxpy_scalar_entry:
    # Scalar loop for remaining elements
.Laxpy_scalar_loop:
    movsd (%r12), %xmm3
    movsd (%r13), %xmm4
    mulsd %xmm0, %xmm3       # xmm3 = a * x[i]
    addsd %xmm4, %xmm3       # xmm3 = a*x[i] + y[i]
    movsd %xmm3, (%r13)
    addq $8, %r12
    addq $8, %r13
    decq %rbx
    testq %rbx, %rbx
    jnz .Laxpy_scalar_loop

.Laxpy_done:
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    
    .size axpy, .-axpy
