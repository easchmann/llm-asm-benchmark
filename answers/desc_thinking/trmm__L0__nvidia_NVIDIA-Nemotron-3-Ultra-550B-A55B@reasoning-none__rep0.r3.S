.text
.globl trmm
.type trmm, @function

trmm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register mapping:
    # %rdi = m, %rsi = n, %xmm0 = alpha
    # %rdx = A, %rcx = B
    
    movq    %rdi, %r13        # r13 = m
    movq    %rsi, %r14        # r14 = n
    movq    %rdx, %r15        # r15 = A
    movq    %rcx, %r12        # r12 = B
    
    # Save alpha in xmm10
    movapd  %xmm0, %xmm10
    
    xorq    %rbx, %rbx        # i = 0
.L_outer_loop:
    cmpq    %r13, %rbx
    jge     .L_done
    
    # Process columns in chunks of 4 using AVX (ymm = 4 doubles)
    movq    %r14, %rax
    andq    $-4, %rax         # aligned_n = n & ~3
    movq    %rax, %r8         # r8 = aligned_n
    
    testq   %rax, %rax
    jz      .L_scalar_columns
    
    # Vectorized column loop (j in steps of 4)
    xorq    %rbp, %rbp        # j = 0
.L_vec_j_loop:
    # Address of B[i*n + j]
    imulq   %r14, %rbx, %rax  # i * n
    addq    %rbp, %rax        # i * n + j
    leaq    (%r12,%rax,8), %r9 # r9 = &B[i*n + j]
    
    # Initialize accumulator with B[i*n + j : j+4]
    vmovupd (%r9), %ymm0
    
    # Inner loop over k = i+1 .. m-1
    leaq    1(%rbx), %r10     # k = i + 1
    cmpq    %r13, %r10
    jge     .L_no_inner_vec
    
    .p2align 4
.L_inner_k_vec:
    # Load B[k*n + j : j+4]
    imulq   %r14, %r10, %rax  # k * n
    addq    %rbp, %rax        # k * n + j
    vmovupd (%r12,%rax,8), %ymm1
    
    # Load A[k*m + i] and broadcast to ymm2
    imulq   %r13, %r10, %rax  # k * m
    addq    %rbx, %rax        # k * m + i
    vmovsd  (%r15,%rax,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    
    # FMA: ymm0 += ymm2 * ymm1
    vfmadd231pd %ymm2, %ymm1, %ymm0
    
    incq    %r10
    cmpq    %r13, %r10
    jl      .L_inner_k_vec
    
.L_no_inner_vec:
    # Multiply by alpha
    vbroadcastsd %xmm10, %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    
    # Store result
    vmovupd %ymm0, (%r9)
    
    addq    $4, %rbp
    cmpq    %r8, %rbp
    jl      .L_vec_j_loop
    
.L_scalar_columns:
    # Handle remaining columns (n % 4)
    movq    %r14, %rax
    subq    %r8, %rax         # remaining = n - aligned_n
    testq   %rax, %rax
    jz      .L_next_i
    
    movq    %rax, %r11        # r11 = remaining count (1, 2, or 3)
    movq    %r8, %rbp         # j = aligned_n
.L_scalar_j_loop:
    # Address of B[i*n + j]
    imulq   %r14, %rbx, %rax  # i * n
    addq    %rbp, %rax        # i * n + j
    leaq    (%r12,%rax,8), %r9 # r9 = &B[i*n + j]
    
    # Load B[i*n + j]
    movsd   (%r9), %xmm0
    
    # Inner loop over k = i+1 .. m-1
    leaq    1(%rbx), %r10     # k = i + 1
    cmpq    %r13, %r10
    jge     .L_scalar_mul
    
    .p2align 4
.L_inner_k_scalar:
    # Load A[k*m + i]
    imulq   %r13, %r10, %rax  # k * m
    addq    %rbx, %rax        # k * m + i
    movsd   (%r15,%rax,8), %xmm1
    
    # Load B[k*n + j]
    imulq   %r14, %r10, %rax  # k * n
    addq    %rbp, %rax        # k * n + j
    movsd   (%r12,%rax,8), %xmm2
    
    # Accumulate
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    
    incq    %r10
    cmpq    %r13, %r10
    jl      .L_inner_k_scalar
    
.L_scalar_mul:
    # Multiply by alpha
    mulsd   %xmm10, %xmm0
    
    # Store result
    movsd   %xmm0, (%r9)
    
    incq    %rbp
    decq    %r11
    jnz     .L_scalar_j_loop
    
.L_next_i:
    incq    %rbx
    jmp     .L_outer_loop

.L_done:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
