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
    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator for x1
    vxorpd  %xmm2, %xmm2, %xmm2   # scalar accumulator for x2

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

    # Inner loop - process 4 columns at a time if possible
.Linner_vec:
    leaq    4(%rdx), %rax
    cmpq    %rax, %r12          # if j+4 > n, exit
    jl      .Linner_scalar

    # Vectorized row dot product
    vmovupd (%r8), %ymm3        # 4 A[i*n + j..j+3]
    vmovupd (%r10), %ymm4       # 4 y_1[j..j+3]
    vfmadd231pd %ymm3, %ymm4, %ymm0   # ymm0 += A_row * y_1

    # Scalar column dot product for 4 elements
    # A[j*n + i], A[(j+1)*n + i], A[(j+2)*n + i], A[(j+3)*n + i]
    vmovsd  (%r9), %xmm5        # A[j*n + i]
    vmovsd  (%r11), %xmm6       # y_2[j]
    vmulsd  %xmm5, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2

    movq    %r12, %rax
    shlq    $3, %rax            # n*8
    addq    %rax, %r9           # r9 += n*8  (now points to A[(j+1)*n + i])
    addq    $8, %r11            # y_2[j+1]

    vmovsd  (%r9), %xmm5
    vmovsd  (%r11), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2

    addq    %rax, %r9
    addq    $8, %r11

    vmovsd  (%r9), %xmm5
    vmovsd  (%r11), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2

    addq    %rax, %r9
    addq    $8, %r11

    vmovsd  (%r9), %xmm5
    vmovsd  (%r11), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2

    addq    %rax, %r9           # advance r9 by 4*n*8 total
    addq    $8, %r11

    # Advance pointers for row part
    addq    $32, %r8            # 4 * 8 bytes
    addq    $32, %r10           # 4 * 8 bytes

    addq    $4, %rdx            # j += 4
    jmp     .Linner_vec

.Linner_scalar:
    cmpq    %r12, %rdx
    jge     .Linner_done

    # Scalar row dot product
    vmovsd  (%r8), %xmm5        # A[i*n + j]
    vmovsd  (%r10), %xmm6       # y_1[j]
    vmulsd  %xmm5, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm0, %xmm0

    # Scalar column dot product
    vmovsd  (%r9), %xmm5        # A[j*n + i]
    vmovsd  (%r11), %xmm6       # y_2[j]
    vmulsd  %xmm5, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2

    movq    %r12, %rax
    shlq    $3, %rax
    addq    %rax, %r9           # r9 += n*8
    addq    $8, %r8
    addq    $8, %r10
    addq    $8, %r11
    incq    %rdx
    jmp     .Linner_scalar

.Linner_done:
    # Reduce ymm0 to scalar (sum of 4 lanes)
    vextractf128 $1, %ymm0, %xmm1  # get high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # add low + high 128 bits
    vpermilpd $1, %xmm0, %xmm1      # swap doubles in low 128
    vaddsd  %xmm1, %xmm0, %xmm0     # add the two lanes

    # Store results: add to x1[i] and x2[i]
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
