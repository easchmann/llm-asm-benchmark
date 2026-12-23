    .text
    .globl scal
    .type scal, @function

scal:
    # System V calling convention:
    # rdi = n (long)
    # xmm0 = a (double)
    # rdx = x (double *)
    
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Set up
    movq    %rdx, %rbx      # rbx = x
    movq    %rdi, %r12      # r12 = n
    
    # Broadcast a to ymm1
    vbroadcastsd  %xmm0, %ymm1   # ymm1 = [a, a, a, a]
    
    # r13 = current pointer
    movq    %rbx, %r13
    
    # Compute end pointer
    movq    %r12, %r14
    shlq    $3, %r14         # r14 = n * 8
    addq    %rbx, %r14       # r14 = x + n*8
    
    # Number of 8-element chunks
    movq    %r12, %r15
    shrq    $3, %r15         # r15 = n / 8
    
    # Process 8 at a time
    testq   %r15, %r15
    jz      .Lscal_remainder
    
.Lscal_loop8:
    vmovapd   (%r13), %ymm0
    vmulpd    %ymm1, %ymm0, %ymm0
    vmovapd   %ymm0, (%r13)
    addq    $64, %r13
    decq    %r15
    jnz     .Lscal_loop8

.Lscal_remainder:
    # Process remaining 0-7 elements
    # remainder = n & 7
    movq    %r12, %r15
    andq    $7, %r15         # r15 = n % 8
    
    testq   %r15, %r15
    jz      .Lscal_done
    
.Lscal_loop1:
    # Use movq to load/store a single double to avoid alignment issues
    # and to work with scalar doubles
    movq    (%r13), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    movq    %xmm2, (%r13)
    addq    $8, %r13
    decq    %r15
    jnz     .Lscal_loop1

.Lscal_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size scal, .-scal
