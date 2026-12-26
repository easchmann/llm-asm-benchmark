.globl atax
.text

atax:
    # System V calling convention:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    movq    %rdi, %rbp      # m
    movq    %rsi, %rbx      # n
    movq    %rdx, %r12      # A
    movq    %rcx, %r13      # x
    movq    %r8,  %r14      # y
    movq    %r9,  %r15      # tmp
    
    # Zero out y: y[j] = 0 for j = 0..n-1
    vpxor   %ymm0, %ymm0, %ymm0
    movq    %rbx, %rax
    shrq    $2, %rax         # number of 4-double groups
    shlq    $5, %rax         # bytes
    xorl    %ecx, %ecx
.Lzero_y_vec:
    cmpq    %rax, %rcx
    jge     .Lzero_y_scalar
    vmovupd %ymm0, (%r14,%rcx)
    addq    $32, %rcx
    jmp     .Lzero_y_vec
.Lzero_y_scalar:
    movq    %rbx, %rdx
    andq    $3, %rdx         # remaining elements
    movq    %rbx, %rsi
    subq    %rdx, %rsi       # start index for scalar
    xorl    %eax, %eax
.Lzero_y_scalar_loop:
    cmpq    %rdx, %rax
    jge     .Lzero_y_done
    vmovsd  %xmm0, (%r14,%rsi,8)
    incq    %rsi
    incq    %rax
    jmp     .Lzero_y_scalar_loop
.Lzero_y_done:
    
    # Main loop over rows i = 0..m-1
    xorl    %r8d, %r8d      # row index i
.Lrow_loop:
    cmpq    %rbp, %r8
    jge     .Ldone
    
    # Compute tmp[i] = sum_j A[i*n+j] * x[j]
    movq    %r8, %rax
    imulq   %rbx, %rax       # i*n
    leaq    (%r12,%rax,8), %r9  # pointer to row start in A
    movq    %r13, %r10       # x pointer
    
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator
    movq    %rbx, %rcx
    shrq    $2, %rcx         # number of 4-double groups
    movq    %rcx, %r11       # save vector count
    testq   %rcx, %rcx
    jz      .Ldot_scalar_only
    
.Ldot_vec:
    vmovupd (%r9), %ymm1
    vmovupd (%r10), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $32, %r9
    addq    $32, %r10
    decq    %rcx
    jnz     .Ldot_vec
    
    # Horizontal sum of ymm0 → xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%r8,8)    # store tmp[i] for now
    
    # Handle remaining scalar elements (n % 4)
    movq    %rbx, %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jz      .Ldot_done_full
    
    # Scalar tail: r9 already points to A[i][4*vector_count]
    # r10 already points to x[4*vector_count]
    vxorpd  %xmm1, %xmm1, %xmm1
    xorl    %eax, %eax
.Ldot_scalar_tail:
    vmovsd  (%r9,%rax,8), %xmm2
    vmulsd  (%r10,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    incq    %rax
    cmpq    %rdx, %rax
    jl      .Ldot_scalar_tail
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%r8,8)    # store final tmp[i]
    jmp     .Ldot_done_full
    
.Ldot_scalar_only:
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
.Ldot_scalar_loop:
    vmovsd  (%r9,%rax,8), %xmm1
    vmulsd  (%r10,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rbx, %rax
    jl      .Ldot_scalar_loop
    vmovsd  %xmm0, (%r15,%r8,8)    # tmp[i]
    
.Ldot_done_full:
    
    # Now update y[j] += A[i][j] * tmp[i] for j = 0..n-1
    movq    %r8, %rax
    imulq   %rbx, %rax       # i*n
    leaq    (%r12,%rax,8), %r9  # A row
    vmovsd  (%r15,%r8,8), %xmm0  # tmp[i]
    vbroadcastsd %xmm0, %ymm0   # [tmp[i]]*4
    
    movq    %rbx, %rcx
    shrq    $2, %rcx         # vector count
    movq    %r14, %rsi       # y pointer
    
    testq   %rcx, %rcx
    jz      .Lupdate_scalar_only
    
.Lupdate_vec:
    vmovupd (%r9), %ymm1    # A[i][j..j+3]
    vmovupd (%rsi), %ymm2   # y[j..j+3]
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%rsi)
    addq    $32, %r9
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lupdate_vec
    
    # Handle remaining scalar elements
    movq    %rbx, %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jz      .Lrow_next
    
    xorl    %eax, %eax
.Lupdate_scalar_tail:
    vmovsd  (%r9,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rsi,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)
    incq    %rax
    cmpq    %rdx, %rax
    jl      .Lupdate_scalar_tail
    jmp     .Lrow_next
    
.Lupdate_scalar_only:
    xorl    %eax, %eax
.Lupdate_scalar_loop:
    vmovsd  (%r9,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r14,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vmovsd  %xmm1, (%r14,%rax,8)
    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lupdate_scalar_loop
    
.Lrow_next:
    incq    %r8
    jmp     .Lrow_loop
    
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
