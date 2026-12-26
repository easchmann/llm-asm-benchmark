    .globl scal
    .text

scal:
    # rdi = n
    # rsi = x
    # xmm0 = a (double)

    # Save n in ecx for later comparison
    movl    %edi, %ecx        # ecx = n

    # Compute n & -4 (end of the vector part)
    movl    %edi, %eax
    andl    $-4, %eax         # eax = n & -4 (number of elements in vector part)

    # If n < 4, skip vector loop
    cmpl    $3, %eax
    jle     .Lskip_vec        # if n < 4, jump to scalar tail

    # Broadcast a to all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Set up vector loop using a pointer
    leaq    0(%rsi), %rdx     # rdx = x (current pointer for vector loop)
    leaq    (%rsi, %rax, 8), %r10  # r10 = x + (n&-4)*8 (end of vector part)
    
    .Lvec_loop:
    vmovupd 0(%rdx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, 0(%rdx)
    addq    $32, %rdx
    cmpq    %r10, %rdx
    jl      .Lvec_loop
    
    # After vector loop, rdx points to start of scalar tail
    # Update rsi to rdx for scalar tail
    movq    %rdx, %rsi
    
    # Scalar tail: process remaining elements
    # Number of remaining elements = n - (n & -4)
    movl    %edi, %ecx
    subl    %eax, %ecx        # ecx = remaining count
    
    jz      .Ldone

    .Lscalar_loop:
    vmulsd  0(%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rsi)
    addq    $8, %rsi
    decl    %ecx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.Lskip_vec:
    # Scalar-only path: process all n elements
    movl    %edi, %ecx        # ecx = n
    
    jz      .Ldone

    .Lscalar_only_loop:
    vmulsd  0(%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rsi)
    addq    $8, %rsi
    decl    %ecx
    jnz     .Lscalar_only_loop

    jmp     .Ldone
