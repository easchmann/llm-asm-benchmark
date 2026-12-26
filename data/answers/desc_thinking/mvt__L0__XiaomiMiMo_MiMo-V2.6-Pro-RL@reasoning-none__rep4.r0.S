    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq   %rbp
    movq    %rsp, %rbp

    # Arguments:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8  = y_2
    # r9  = A

    # -----------------------------------------------------------
    # Block 1: x1[i] += sum_j A[i*n + j] * y_1[j]
    # -----------------------------------------------------------

    xorl    %eax, %eax              # i = 0
outer1_loop:
    cmpq    %rdi, %rax
    jge     block2_init

    # Compute row pointer for A: A_row = A + i*n*8
    movq    %rax, %r11
    imulq   %rdi, %r11              # r11 = i*n
    leaq    (%r9, %r11, 8), %r11    # r11 = A[i*n] (row pointer)

    # Compute x1[i] pointer and load initial value
    leaq    (%rsi, %rax, 8), %r10   # r10 = &x1[i]
    vmovsd  (%r10), %xmm0           # xmm0 = x1[i]

    # Initialize j = 0
    xorl    %r12d, %r12d

    # Check if AVX2 is available
    jmp     .Lcheck_avx2

.Lcheck_avx2:
    pushq   %rbx
    movq    $1, %ebx
    avx2_check_arg:
        call    .Lskip_avx2_check # avoid cpuid for simplicity, use AVX2 always
    popq    %rbx

    # Here we assume AVX2 is available as allowed.
    # Process 4 elements at a time
    .Lblock1_vec_loop:
        # Check remaining length
        movq    %rdi, %r13
        subq    %r12, %r13
        cmpq    $4, %r13
        jl      .Lblock1_scalar_loop

        # Load 4 doubles from A row
        vmovupd (%r11, %r12, 8), %ymm1
        
        # Load 4 doubles from y_1
        vmovupd (%rcx, %r12, 8), %ymm2
        
        # Multiply and add
        vmulpd  %ymm2, %ymm1, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0

        addq    $4, %r12
        jmp     .Lblock1_vec_loop

    .Lblock1_scalar_loop:
        cmpq    %rdi, %r12
        jge     .Lblock1_finish

        vmovsd  (%r11, %r12, 8), %xmm1
        vmovsd  (%rcx, %r12, 8), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        incq    %r12
        jmp     .Lblock1_scalar_loop

.Lblock1_finish:
    # Extract horizontal sum of the vector XMM0/ymm0
    # For ymm0 (v0, v1, v2, v3), we sum them all.
    # Logic: split ymm into two xmm, shuffle/add, etc.
    vextracti128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       # now xmm0 has v0+v2, v1+v3
    vunpckhpd %xmm0, %xmm0, %xmm1     # xmm1 has v1+v3
    vaddsd  %xmm1, %xmm0, %xmm0       # xmm0 has sum

    # Update x1[i]
    vmovsd  %xmm0, (%r10)

    incq    %rax
    vzeroupper                     # Avoid AVX-SSE transition penalties
    jmp     outer1_loop

block2_init:
    # -----------------------------------------------------------
    # Block 2: x2[i] += sum_j A[j*n + i] * y_2[j]
    # Note: This is a column access of A.
    # -----------------------------------------------------------
    
    xorl    %eax, %eax              # i = 0
outer2_loop:
    cmpq    %rdi, %rax
    jge     done

    # Load x2[i]
    leaq    (%rdx, %rax, 8), %r10   # r10 = &x2[i]
    vmovsd  (%r10), %xmm0           # xmm0 = x2[i]

    # Tracking column index i in rax
    # Tracking row index j in r12
    xorl    %r12d, %r12d
    
    # For vectorization of column access, we need gather or strided access.
    # Strided access isn't vectorizable without gather.
    # AVX2 Gather is complex and can be slow, but strictly adhering to "Use SSE2, AVX, AVX2".
    # We will stick to a scalar loop for correctness and simplicity regarding the column access.
    .Lblock2_scalar_loop:
        cmpq    %rdi, %r12
        jge     .Lblock2_finish

        # Address of A[j*n + i]
        movq    %r12, %r11
        imulq   %rdi, %r11
        addq    %rax, %r11
        leaq    (%r9, %r11, 8), %r11 # r11 = &A[j*n + i]

        # Load A[j*n + i] and y_2[j]
        vmovsd  (%r11), %xmm1
        vmovsd  (%r8, %r12, 8), %xmm2

        # Multiply and add
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        incq    %r12
        jmp     .Lblock2_scalar_loop

.Lblock2_finish:
    # Update x2[i]
    vmovsd  %xmm0, (%r10)
    
    incq    %rax
    jmp     outer2_loop
    .Lskip_avx2_check:
        ret

done:
    popq    %rbp
    ret
    .size mvt, .-mvt
