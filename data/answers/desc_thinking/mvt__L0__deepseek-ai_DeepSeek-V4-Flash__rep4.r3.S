    .text
    .globl mvt
    .type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# SysV: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A

mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save arguments
    movq    %rdi, %r15           # n
    movq    %rsi, %r12           # x1
    movq    %rdx, %r13           # x2
    movq    %rcx, %r14           # y_1
    movq    %r8, %rbx            # y_2
    movq    %r9, %rax            # A

    # --- First loop: x1[i] += sum_j A[i*n+j] * y_1[j] ---
    xorq    %r10, %r10           # i = 0
.L1_outer:
    cmpq    %r15, %r10
    jge     .L1_done

    # Compute pointer to row i of A: A + i*n
    movq    %rax, %rcx
    movq    %r10, %rdx
    imulq   %r15, %rdx
    leaq    (%rcx,%rdx,8), %rcx  # rcx = &A[i*n]

    xorq    %r11, %r11           # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0  # vector sum = 0

.L1_inner:
    cmpq    %r15, %r11
    jge     .L1_row_done

    # Check if we can do 4 at a time
    movq    %r15, %rdi
    subq    %r11, %rdi           # remaining = n - j
    cmpq    $4, %rdi
    jl      .L1_scalar

    # Process 4 elements
    leaq    (%r14,%r11,8), %rsi   # &y_1[j]
    leaq    (%rcx,%r11,8), %rdx   # &A[i*n + j]
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %r11
    jmp     .L1_inner

.L1_scalar:
    # Scalar tail - use xmm3 for scalar accumulation
    vzeroupper
    vxorpd  %xmm3, %xmm3, %xmm3  # scalar sum = 0
.L1_scalar_loop:
    movsd   (%r14,%r11,8), %xmm1  # y_1[j]
    movsd   (%rcx,%r11,8), %xmm2  # A[i*n + j]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm3
    incq    %r11
    cmpq    %r15, %r11
    jl      .L1_scalar_loop
    # Combine vector and scalar sums
    vzeroupper
    vaddsd  %xmm3, %xmm0, %xmm0
    jmp     .L1_row_done

.L1_row_done:
    # Add sum to x1[i]
    vzeroupper
    movq    %r10, %rsi
    movsd   (%r12,%rsi,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r12,%rsi,8)
    incq    %r10
    jmp     .L1_outer

.L1_done:

    # --- Second loop: x2[i] += sum_j A[j*n + i] * y_2[j] ---
    xorq    %r10, %r10           # i = 0
.L2_outer:
    cmpq    %r15, %r10
    jge     .L2_done

    vxorpd  %ymm0, %ymm0, %ymm0  # vector sum = 0
    xorq    %r11, %r11           # j = 0

.L2_inner:
    cmpq    %r15, %r11
    jge     .L2_row_done

    # Check if we can do 4 at a time
    movq    %r15, %rdi
    subq    %r11, %rdi           # remaining = n - j
    cmpq    $4, %rdi
    jl      .L2_scalar

    # Process 4 elements: A[j*n+i] for j..j+3
    leaq    (%rbx,%r11,8), %rdi   # &y_2[j]
    movq    %r11, %rsi
    imulq   %r15, %rsi            # j*n
    addq    %r10, %rsi            # j*n + i
    leaq    (%rax,%rsi,8), %rsi   # &A[j*n+i]
    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %r11
    jmp     .L2_inner

.L2_scalar:
    # Scalar tail - use xmm3 for scalar accumulation
    vzeroupper
    vxorpd  %xmm3, %xmm3, %xmm3  # scalar sum = 0
.L2_scalar_loop:
    movq    %r11, %rsi
    imulq   %r15, %rsi            # j*n
    addq    %r10, %rsi            # j*n + i
    movsd   (%rbx,%r11,8), %xmm1  # y_2[j]
    movsd   (%rax,%rsi,8), %xmm2  # A[j*n+i]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm3
    incq    %r11
    cmpq    %r15, %r11
    jl      .L2_scalar_loop
    # Combine vector and scalar sums
    vzeroupper
    vaddsd  %xmm3, %xmm0, %xmm0
    jmp     .L2_row_done

.L2_row_done:
    vzeroupper
    movq    %r10, %rsi
    movsd   (%r13,%rsi,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r13,%rsi,8)
    incq    %r10
    jmp     .L2_outer

.L2_done:

    # restore registers and return
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mvt, .-mvt
