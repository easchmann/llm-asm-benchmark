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
    testq   %r15, %r15
    jle     .Ldone1

.Lloop1:
    movq    %rax, %r11
    imulq   %r15, %r11          # r11 = i*n
    vxorpd  %ymm0, %ymm0, %ymm0 # sum = 0
    xorl    %ecx, %ecx          # j = 0

.Linner1:
    # Load A[i*n+j]  (8 doubles)
    leaq    (%r10,%r11,8), %rdx
    vmovupd (%rdx,%rcx,8), %ymm1
    # Load y_1[j]
    vmovupd (%r14,%rcx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $8, %rcx
    cmpq    %r15, %rcx
    jl      .Linner1

    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rax,8)   # add to x1[i]

    incq    %rax
    cmpq    %r15, %rax
    jl      .Lloop1
.Ldone1:

    # ---- Second loop: x2[i] += sum_j A[j*n+i] * y_2[j] ----
    xorl    %eax, %eax          # i = 0
    testq   %r15, %r15
    jle     .Ldone2

.Lloop2:
    vxorpd  %ymm0, %ymm0, %ymm0 # sum = 0
    xorl    %ecx, %ecx          # j = 0

.Linner2:
    # Load A[j*n+i] — column access requires stride n
    movq    %rcx, %rdx
    imulq   %r15, %rdx          # j*n
    addq    %rax, %rdx          # j*n+i
    vmovupd (%r10,%rdx,8), %ymm1     # Load 8 doubles from column (but stride)
    # y_2[j]
    vmovupd (%rbx,%rcx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $8, %rcx
    cmpq    %r15, %rcx
    jl      .Linner2

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)   # add to x2[i]

    incq    %rax
    cmpq    %r15, %rax
    jl      .Lloop2
.Ldone2:

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size mvt, .-mvt
