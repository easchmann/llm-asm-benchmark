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
    movq    %rax, %rcx           # rcx = A
    imulq   %r15, %r10           # r10 = i*n (temporarily)
    leaq    (%rcx,%r10,8), %rcx  # rcx = A + i*n*8
    # But r10 was overwritten, restore i
    xorq    %r11, %r11           # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0  # sum = 0

.L1_inner:
    cmpq    %r15, %r11
    jge     .L1_row_done
    
    # Check if we can do 4 at a time
    movq    %r15, %rdi
    subq    %r11, %rdi           # remaining = n - j
    cmpq    $4, %rdi
    jl      .L1_scalar

    # Process 4 elements
    leaq    (%r14,%r11,8), %rdx   # &y_1[j]
    leaq    (%rcx,%r11,8), %rsi   # &A[i*n + j]
    vmovupd (%rdx), %ymm1
    vmovupd (%rsi), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %r11
    jmp     .L1_inner

.L1_scalar:
    # Scalar tail - use fresh registers
    movq    %r10, %r8            # Save i temporarily
    movq    %rcx, %r9            # Save row pointer
    movq    %r15, %rdi
    subq    %r11, %rdi           # remaining elements
    movq    %r11, %rsi
    imulq   %r15, %rsi           # j*n (but we need j for scalar)
    
.L1_scalar_loop:
    movq    %r11, %rsi
    imulq   %r15, %rsi           # j*n (but we need j for scalar)
    leaq    (%r9,%rsi,8), %rdx   # &A[i*n + j]
    leaq    (%r14,%r11,8), %rsi  # &y_1[j]
    movsd   (%rsi), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r11
    cmpq    %r15, %r11
    jl      .L1_scalar_loop
    jmp     .L1_row_done

.L1_row_done:
    # Add sum to x1[i]
    vzeroupper
    movq    %r10, %rsi
    imulq   %r15, %rsi           # i*n (but we only need i)
    # Actually we need i itself, not i*n
    movq    %r10, %rsi
    vmovsd  (%r12,%rsi,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%rsi,8)
    incq    %r10
    jmp     .L1_outer

.L1_done:

    # --- Second loop: x2[i] += sum_j A[j*n + i] * y_2[j] ---
    xorq    %r10, %r10           # i = 0
.L2_outer:
    cmpq    %r15, %r10
    jge     .L2_done
    vxorpd  %ymm0, %ymm0, %ymm0  # sum = 0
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
    leaq    (%rbx,%r11,8), %rdx   # &y_2[j]
    movq    %r11, %rsi
    imulq   %r15, %rsi            # j*n
    addq    %r10, %rsi            # j*n + i
    leaq    (%rax,%rsi,8), %rsi   # &A[j*n+i]
    vmovupd (%rdx), %ymm1
    vmovupd (%rsi), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %r11
    jmp     .L2_inner

.L2_scalar:
    # Scalar tail
    movq    %r11, %rsi
    imulq   %r15, %rsi            # j*n
    addq    %r10, %rsi            # j*n + i
    leaq    (%rax,%rsi,8), %rdi   # &A[j*n+i]
    movsd   (%rbx,%r11,8), %xmm1  # y_2[j]
    movsd   (%rdi), %xmm2
    mulsd   %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r11
    cmpq    %r15, %r11
    jl      .L2_scalar
    jmp     .L2_row_done

.L2_row_done:
    vzeroupper
    vmovsd  (%r13,%r10,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%r10,8)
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
