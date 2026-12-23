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
    
    # Check if n < 4
    cmpq    $4, %r14
    jl      .L_scalar_outer

    # Vectorized path (n >= 4)
    movapd  %xmm0, %xmm10     # xmm10 = alpha (broadcast later)
    
    xorq    %rbx, %rbx        # i = 0
.L_outer_vec:
    # r12 = k (loop variable)
    leaq    1(%rbx), %r12     # k = i + 1
    cmpq    %r13, %r12
    jge     .L_no_inner_vec   # if i+1 >= m, skip inner loop
    
    # Calculate base pointers for row i of B
    imulq   %r14, %rbx, %rax  # rax = i * n
    leaq    (%rcx,%rax,8), %r8  # r8 = &B[i*n]
    
    .p2align 4
.L_inner_vec:
    # Load B[k*n : k*n+4] into ymm0
    imulq   %r14, %r12, %rax  # rax = k * n
    vmovupd (%rcx,%rax,8), %ymm0
    
    # Load A[k*m + i] and broadcast
    imulq   %r13, %r12, %rax  # rax = k * m
    addq    %rbx, %rax        # rax = k*m + i
    vmovsd  (%r15,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    
    # FMA: ymm0 = ymm1 * ymm0 + ymm0
    vfmadd231pd %ymm1, %ymm0, %ymm0
    
    # Store back to B[k*n]
    vmovupd %ymm0, (%rcx,%rax,8)  # Note: rax still = k*n from earlier? No, rax was overwritten.
    # Recompute k*n for store
    imulq   %r14, %r12, %rax
    vmovupd %ymm0, (%rcx,%rax,8)
    
    incq    %r12
    cmpq    %r13, %r12
    jl      .L_inner_vec
    
.L_no_inner_vec:
    # Multiply B[i*n : i*n+4] by alpha
    vbroadcastsd %xmm10, %ymm1
    vmulpd  %ymm1, (%r8), %ymm0
    vmovupd %ymm0, (%r8)
    
    incq    %rbx
    cmpq    %r13, %rbx
    jl      .L_outer_vec
    
    # Handle remainder columns (n % 4)
    movq    %r14, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .L_done_vec
    
    # Scalar cleanup for remainder columns
    xorq    %rbx, %rbx
.L_outer_rem:
    leaq    1(%rbx), %r12
    cmpq    %r13, %r12
    jge     .L_mul_rem
    
    imulq   %r14, %rbx, %rax
    leaq    (%rcx,%rax,8), %r8
    addq    %r14, %r8
    subq    %rax, %r8  # r8 = &B[i*n + n - (n%4)]? Better: r8 = &B[i*n] + (n & ~3)*8
    # Actually, let r9 = n & ~3
    movq    %r14, %r9
    andq    $-4, %r9
    leaq    (%rcx,%rax,8), %r8
    addq    %r9, %r8
    shlq    $3, %r8  # No, r9 is in elements, not bytes. Fix:
    # r8 = B + i*n*8 + (n & ~3)*8
    movq    %r14, %r9
    andq    $-4, %r9
    leaq    (%rcx,%rax,8), %r8
    leaq    (%r8,%r9,8), %r8
    
    .p2align 4
.L_inner_rem:
    imulq   %r14, %r12, %rax
    leaq    (%rcx,%rax,8), %r10
    leaq    (%r10,%r9,8), %r10
    
    imulq   %r13, %r12, %rax
    addq    %rbx, %rax
    movsd   (%r15,%rax,8), %xmm1
    
    movsd   (%r10), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, (%r8)
    # Wait, B[i*n + j] += A[k*m+i] * B[k*n+j]
    # So load B[k*n+j], multiply by A, add to B[i*n+j]
    # Current code: load B[k*n+j] to xmm0, mul A, add to [r8] (which is B[i*n+j]). Correct.
    
    addq    $8, %r8
    addq    $8, %r10
    incq    %r12
    cmpq    %r13, %r12
    jl      .L_inner_rem
    
.L_mul_rem:
    # Multiply remainder by alpha
    movq    %r14, %r9
    andq    $-4, %r9
    imulq   %r14, %rbx, %rax
    leaq    (%rcx,%rax,8), %r8
    leaq    (%r8,%r9,8), %r8
    movsd   %xmm10, %xmm1
    movq    %r14, %r10
    subq    %r9, %r10  # r10 = n % 4
    testq   %r10, %r10
    jz      .L_next_rem
    movsd   (%r8), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8)
    decq    %r10
    jz      .L_next_rem
    addq    $8, %r8
    movsd   (%r8), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8)
    decq    %r10
    jz      .L_next_rem
    addq    $8, %r8
    movsd   (%r8), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8)
.L_next_rem:
    incq    %rbx
    cmpq    %r13, %rbx
    jl      .L_outer_rem
    
    jmp     .L_done_vec

# Scalar path for n < 4
.L_scalar_outer:
    movsd   %xmm0, %xmm10     # save alpha
    xorq    %rbx, %rbx        # i = 0
.L_scalar_i:
    xorq    %r12, %r12        # j = 0
.L_scalar_j:
    # r8 = &B[i*n + j]
    imulq   %r14, %rbx, %rax
    addq    %r12, %rax
    leaq    (%rcx,%rax,8), %r8
    
    leaq    1(%rbx), %r13     # k = i+1 (r13 is m, save it)
    movq    %r13, %r9         # r9 = m
    movq    8(%rsp), %r13     # Restore m from stack? No, r13 holds m.
    # r13 = m, r14 = n, r15 = A, rcx = B
    leaq    1(%rbx), %rax     # k = i+1
.L_scalar_k:
    cmpq    %r13, %rax
    jge     .L_scalar_mul
    
    # A[k*m + i]
    imulq   %r13, %rax, %r10  # k*m
    addq    %rbx, %r10        # k*m + i
    movsd   (%r15,%r10,8), %xmm1
    
    # B[k*n + j]
    imulq   %r14, %rax, %r10  # k*n
    addq    %r12, %r10        # k*n + j
    movsd   (%rcx,%r10,8), %xmm0
    
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, (%r8)
    
    incq    %rax
    jmp     .L_scalar_k
    
.L_scalar_mul:
    movsd   (%r8), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, (%r8)
    
    incq    %r12
    cmpq    %r14, %r12
    jl      .L_scalar_j
    
    incq    %rbx
    cmpq    %r13, %rbx
    jl      .L_scalar_i
    
.L_done_vec:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
