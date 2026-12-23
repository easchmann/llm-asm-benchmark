    .text
    .globl mvt
    .type mvt, @function

mvt:
    # Arguments:
    #   rdi = n
    #   rsi = x1
    #   rdx = x2
    #   rcx = y_1
    #   r8  = y_2
    #   r9  = A

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp

    movq    %rdi, %r15          # r15 = n
    movq    %rsi, %r12          # r12 = x1
    movq    %rdx, %r13          # r13 = x2
    movq    %rcx, %r14          # r14 = y_1
    movq    %r8,  %rbx          # rbx = y_2
    movq    %r9,  %r10          # r10 = A

    # ---- First loop: x1[i] += sum_j A[i*n+j] * y_1[j] ----
    xorl    %eax, %eax          # i = 0

.Lloop1:
    cmpq    %r15, %rax
    jge     .Ldone1
    
    movq    %rax, %r11
    imulq   %r15, %r11          # r11 = i*n
    vxorpd  %ymm0, %ymm0, %ymm0 # sum = 0
    xorl    %ecx, %ecx          # j = 0

.Linner1:
    # Vectorized part: process 4 doubles at a time with AVX
    leaq    (%r10,%r11,8), %rdx
    addq    %rcx, %rdx          # &A[i*n+j]
    
    # Check if enough elements for vector processing
    movq    %r15, %rsi
    subq    %rcx, %rsi          # remaining
    cmpq    $4, %rsi
    jl      .Lscalar1
    
    # Load 4 doubles from A and y_1
    vmovupd (%rdx), %ymm1
    vmovupd (%r14,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    
    addq    $4, %rcx
    jmp     .Linner1

.Lscalar1:
    # Handle remaining elements
    cmpq    %r15, %rcx
    jge     .Lsum1
    movq    (%rdx), %xmm1      # Load scalar A[i*n+j]
    movq    (%r14,%rcx,8), %xmm2  # Load scalar y_1[j]
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rcx
    jmp     .Lscalar1

.Lsum1:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    # Add to existing x1[i]
    vmovsd  (%r12,%rax,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%r12,%rax,8)

    incq    %rax
    jmp     .Lloop1
.Ldone1:

    # ---- Second loop: x2[i] += sum_j A[j*n+i] * y_2[j] ----
    xorl    %eax, %eax          # i = 0

.Lloop2:
    cmpq    %r15, %rax
    jge     .Ldone2
    
    vxorpd  %ymm0, %ymm0, %ymm0 # sum = 0
    xorl    %ecx, %ecx          # j = 0

.Linner2:
    # Process 4 elements at a time
    movq    %rcx, %rdx
    imulq   %r15, %rdx          # j*n
    addq    %rax, %rdx          # j*n+i
    
    # Check if enough elements for vector processing
    movq    %r15, %rsi
    subq    %rcx, %rsi          # remaining
    cmpq    $4, %rsi
    jl      .Lscalar2
    
    # Load 4 values from column (stride = n)
    vmovupd (%r10,%rdx,8), %ymm1
    vmovupd (%rbx,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    
    addq    $4, %rcx
    jmp     .Linner2

.Lscalar2:
    cmpq    %r15, %rcx
    jge     .Lsum2
    movq    %rcx, %rdx
    imulq   %r15, %rdx
    addq    %rax, %rdx
    movsd   (%r10,%rdx,8), %xmm1
    movsd   (%rbx,%rcx,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rcx
    jmp     .Lscalar2

.Lsum2:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    # Add to existing x2[i]
    vmovsd  (%r13,%rax,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)

    incq    %rax
    jmp     .Lloop2
.Ldone2:

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size mvt, .-mvt
