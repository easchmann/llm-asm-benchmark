    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Arguments:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp
    # r8 = x, r9 = y (note: not on stack!)
    
    movq    %rdi, %r10          # r10 = n
    movq    %rsi, %r11          # r11 = A
    movq    %rdx, %r12          # r12 = B
    movq    %rcx, %r13          # r13 = tmp
    movq    %r8, %r14           # r14 = x
    movq    %r9, %r15           # r15 = y
    
    # Save alpha and beta in xmm6, xmm7
    vmovapd %xmm0, %xmm6
    vmovapd %xmm1, %xmm7
    
    # Check if n <= 4 - use scalar
    cmpq    $4, %r10
    jle     .Lscalar
    
    # Main loop: compute tmp = alpha * A * x
    xorl    %r8d, %r8d          # i = 0
    
.Lloop_i:
    cmpq    %r10, %r8
    jge     .Lcompute_y
    
    vxorpd  %ymm0, %ymm0, %ymm0  # sum = 0
    
    xorl    %r9d, %r9d          # j = 0
    movq    %r8, %rax
    imulq   %r10, %rax          # i*n
    
.Lloop_j:
    leaq    (%rax,%r9), %rcx    # offset = i*n + j
    cmpq    %r10, %r9
    jge     .Lstore_tmp
    
    # Process 4 elements at a time if possible
    movq    %r10, %rdx
    subq    %r9, %rdx
    cmpq    $4, %rdx
    jl      .Lscalar_remainder
    
    # Vectorized multiply-accumulate
    vmovupd (%r11,%rcx,8), %ymm1   # A[i][j:j+4]
    vmovupd (%r14,%r9,8), %ymm2    # x[j:j+4]
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    
    addq    $4, %r9
    addq    $4, %rcx
    jmp     .Lloop_j
    
.Lscalar_remainder:
    movsd   (%r11,%rcx,8), %xmm1
    movsd   (%r14,%r9,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %r9
    incq    %rcx
    jmp     .Lloop_j
    
.Lstore_tmp:
    # Scale by alpha
    vbroadcastsd %xmm6, %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r8,8)
    
    incq    %r8
    jmp     .Lloop_i
    
.Lcompute_y:
    # Now compute y = beta * B * x + tmp
    xorl    %r8d, %r8d          # i = 0
    
.Ly_loop_i:
    cmpq    %r10, %r8
    jge     .Ldone
    
    vxorpd  %ymm0, %ymm0, %ymm0  # sum = 0
    
    xorl    %r9d, %r9d          # j = 0
    movq    %r8, %rax
    imulq   %r10, %rax          # i*n
    
.Ly_loop_j:
    leaq    (%rax,%r9), %rcx    # offset = i*n + j
    cmpq    %r10, %r9
    jge     .Lstore_y
    
    movq    %r10, %rdx
    subq    %r9, %rdx
    cmpq    $4, %rdx
    jl      .Ly_scalar_remainder
    
    vmovupd (%r12,%rcx,8), %ymm1   # B[i][j:j+4]
    vmovupd (%r14,%r9,8), %ymm2    # x[j:j+4]
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    
    addq    $4, %r9
    addq    $4, %rcx
    jmp     .Ly_loop_j
    
.Ly_scalar_remainder:
    movsd   (%r12,%rcx,8), %xmm1
    movsd   (%r14,%r9,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %r9
    incq    %rcx
    jmp     .Ly_loop_j
    
.Lstore_y:
    # Scale by beta and add tmp
    vbroadcastsd %xmm7, %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  (%r13,%r8,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%r8,8)
    
    incq    %r8
    jmp     .Ly_loop_i

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Lscalar:
    # Handle small n with scalar code
    xorl    %r8d, %r8d
.Lscalar_i:
    cmpq    %r10, %r8
    jge     .Ldone_scalar
    
    xorpd   %xmm0, %xmm0
    xorl    %r9d, %r9d
    movq    %r8, %rax
    imulq   %r10, %rax
    
.Lscalar_j:
    cmpq    %r10, %r9
    jge     .Lstore_scalar_tmp
    
    movsd   (%r11,%rax,8), %xmm1
    movsd   (%r14,%r9,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    
    incq    %r9
    incq    %rax
    jmp     .Lscalar_j
    
.Lstore_scalar_tmp:
    mulsd   %xmm6, %xmm0        # alpha * sum
    movsd   %xmm0, (%r13,%r8,8)
    
    incq    %r8
    jmp     .Lscalar_i

.Ldone_scalar:
    xorl    %r8d, %r8d
.Lscalar_y_i:
    cmpq    %r10, %r8
    jge     .Ldone
    
    xorpd   %xmm0, %xmm0
    xorl    %r9d, %r9d
    movq    %r8, %rax
    imulq   %r10, %rax
    
.Lscalar_y_j:
    cmpq    %r10, %r9
    jge     .Lstore_scalar_y
    
    movsd   (%r12,%rax,8), %xmm1
    movsd   (%r14,%r9,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    
    incq    %r9
    incq    %rax
    jmp     .Lscalar_y_j
    
.Lstore_scalar_y:
    mulsd   %xmm7, %xmm0        # beta * sum
    movsd   (%r13,%r8,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15,%r8,8)
    
    incq    %r8
    jmp     .Lscalar_y_i
    
    .size gesummv, .-gesummv
