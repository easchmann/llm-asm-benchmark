    .text
    .globl mvt

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = x1
    movq    %rdx, %r14        # r14 = x2
    movq    %rcx, %rbx        # rbx = y_1
    movq    %r8,  %rsi        # rsi = y_2
    movq    %r9,  %r15        # r15 = A

    xorl    %ecx, %ecx        # rcx = i (row index)

.Louter_loop:
    cmpq    %r12, %rcx        # if i >= n, done
    jge     .Ldone

    # Initialize accumulators to zero
    vxorpd  %xmm0, %xmm0, %xmm0   # accumulator for x1
    vxorpd  %xmm2, %xmm2, %xmm2   # accumulator for x2

    # Compute row_start = A + i * n * 8
    movq    %r15, %r8
    movq    %r12, %rax
    imulq   %rcx, %rax
    shlq    $3, %rax
    addq    %rax, %r8           # r8 = &A[i*n + 0]

    # Compute col_start = A + i*8  (i.e., A[0*n + i])
    movq    %r15, %r9
    movq    %rcx, %rax
    shlq    $3, %rax
    addq    %rax, %r9           # r9 = &A[0*n + i]

    # p_y1 = y_1
    movq    %rbx, %r10
    # p_y2 = y_2
    movq    %rsi, %r11

    xorl    %edx, %edx          # j = 0

.Linner_scalar:
    cmpq    %r12, %rdx
    jge     .Linner_done

    # Scalar row dot product: x1_acc += A[i*n+j] * y_1[j]
    vmovsd  (%r8), %xmm5
    vmovsd  (%r10), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm0, %xmm0

    # Scalar column dot product: x2_acc += A[j*n+i] * y_2[j]
    vmovsd  (%r9), %xmm5
    vmovsd  (%r11), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2

    # Advance pointers
    addq    $8, %r8             # next A row element
    movq    %r12, %rax
    shlq    $3, %rax            # n*8
    addq    %rax, %r9           # next A column element (j increases by 1)
    addq    $8, %r10            # next y_1
    addq    $8, %r11            # next y_2
    incq    %rdx
    jmp     .Linner_scalar

.Linner_done:
    # Store results: x1[i] += accumulator, x2[i] += accumulator
    leaq    (%r13,%rcx,8), %rax
    vaddsd  (%rax), %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    leaq    (%r14,%rcx,8), %rax
    vaddsd  (%rax), %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)

    incq    %rcx                # i++
    jmp     .Louter_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
