.globl atax
.type atax, @function
atax:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Assign arguments to callee-saved registers
    movq    %rdi, %rbx        # m
    movq    %rsi, %r12        # n
    movq    %rdx, %r13        # A
    movq    %rcx, %r14        # x
    movq    %r8,  %r15        # y
    movq    %r9,  %rbp        # tmp

    ################################################################
    # Loop 1: tmp = A * x
    # tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
    ################################################################
    xorq    %rax, %rax                # i = 0
    movq    %r12, %r10                # n
    andq    $-4, %r10                 # r10 = n & ~3 (vector limit)
.Lloop1_outer:
    cmpq    %rbx, %rax
    jge     .Lloop1_done

    # Compute row pointer: row_ptr = A + i * n * 8
    movq    %rax, %r11
    imulq   %r12, %r11                # r11 = i * n
    salq    $3, %r11                  # r11 = i * n * 8
    addq    %r13, %r11                # r11 = &A[i][0]

    vxorpd  %ymm0, %ymm0, %ymm0       # accumulator = 0
    xorq    %rcx, %rcx                # j = 0
.Lloop1_inner_vec:
    cmpq    %r10, %rcx
    jge     .Lloop1_inner_scalar

    # Load 4 doubles from x
    vmovupd (%r14,%rcx,8), %ymm1
    # Load 4 doubles from A row
    vmovupd (%r11,%rcx,8), %ymm2
    # accumulator += x * A_row
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $4, %rcx
    jmp     .Lloop1_inner_vec
.Lloop1_inner_scalar:
    cmpq    %r12, %rcx
    jge     .Lloop1_inner_done

    # Scalar remainder
    movsd   (%r14,%rcx,8), %xmm1
    mulsd   (%r11,%rcx,8), %xmm1
    addsd   %xmm1, %xmm0              # add to low 64 bits of accumulator
    incq    %rcx
    jmp     .Lloop1_inner_scalar
.Lloop1_inner_done:

    # Horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0
    # Store low 64 bits to tmp[i]
    vmovsd       %xmm0, (%rbp,%rax,8)

    incq    %rax
    jmp     .Lloop1_outer
.Lloop1_done:

    ################################################################
    # Zero y vector (output)
    ################################################################
    xorq    %rax, %rax
    movq    %r12, %rcx
    andq    $-4, %rcx               # rcx = n & ~3
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzero_y_vec:
    cmpq    %rcx, %rax
    jge     .Lzero_y_scalar
    vmovupd %ymm0, (%r15,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_y_vec
.Lzero_y_scalar:
    cmpq    %r12, %rax
    jge     .Lzero_y_done
    movq    $0, (%r15,%rax,8)
    incq    %rax
    jmp     .Lzero_y_scalar
.Lzero_y_done:

    ################################################################
    # Loop 2: y = A^T * tmp  (outer product: y += tmp[i] * A[i])
    ################################################################
    # row_stride = n * 8
    movq    %r12, %r11
    salq    $3, %r11                # r11 = row_stride in bytes
    movq    %r13, %r10              # row_ptr = A
    movq    %r12, %r9
    andq    $-4, %r9                # r9 = n & ~3 (vector limit)
    xorq    %rax, %rax              # i = 0
.Lloop2_outer:
    cmpq    %rbx, %rax
    jge     .Lloop2_done

    # Broadcast tmp[i] to ymm0
    vbroadcastsd (%rbp,%rax,8), %ymm0

    xorq    %rcx, %rcx              # j = 0
.Lloop2_inner_vec:
    cmpq    %r9, %rcx
    jge     .Lloop2_inner_scalar

    # Load A[i][j:j+4]
    vmovupd (%r10,%rcx,8), %ymm1
    # Load y[j:j+4]
    vmovupd (%r15,%rcx,8), %ymm2
    # y += tmp[i] * A_row
    vfmadd231pd %ymm0, %ymm1, %ymm2
    # Store y
    vmovupd %ymm2, (%r15,%rcx,8)

    addq    $4, %rcx
    jmp     .Lloop2_inner_vec
.Lloop2_inner_scalar:
    cmpq    %r12, %rcx
    jge     .Lloop2_inner_done

    # Scalar remainder
    movsd   (%r10,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r15,%rcx,8), %xmm1
    movsd   %xmm1, (%r15,%rcx,8)

    incq    %rcx
    jmp     .Lloop2_inner_scalar
.Lloop2_inner_done:

    # Next row
    addq    %r11, %r10              # row_ptr += row_stride
    incq    %rax
    jmp     .Lloop2_outer
.Lloop2_done:

    ################################################################
    # Restore registers and return
    ################################################################
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size atax, .-atax
