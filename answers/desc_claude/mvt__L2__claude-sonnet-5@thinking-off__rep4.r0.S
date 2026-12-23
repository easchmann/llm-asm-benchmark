# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8  = y_2
# r9  = A
#
# x1[i] += sum_j A[i*n+j] * y_1[j]      (row-wise dot product)
# x2[j] += sum_i A[i*n+j] * y_2[i]      (column accumulation)

.text
.globl mvt
.type mvt,@function

mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %rbp      # n
    movq    %rsi, %r12      # x1
    movq    %rdx, %r13      # x2
    movq    %rcx, %r14      # y_1
    movq    %r8,  %r15      # y_2
    movq    %r9,  %rbx      # A

    # --- Part 1: x1 = x1 + A * y_1 ---
    xorq    %r8, %r8        # i = 0
.Lrow_loop:
    cmpq    %rbp, %r8
    jge     .Lpart1_done

    movq    %r8, %rax
    imulq   %rbp, %rax
    leaq    (%rbx,%rax,8), %r9   # pointer to A[i*n]

    xorq    %rcx, %rcx       # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0  # accumulator vector

    movq    %rbp, %rdx
    andq    $-4, %rdx        # n rounded down to multiple of 4

.Lrow_vec_loop:
    cmpq    %rdx, %rcx
    jge     .Lrow_vec_done
    vmovupd (%r9,%rcx,8), %ymm1
    vmovupd (%r14,%rcx,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %rcx
    jmp     .Lrow_vec_loop

.Lrow_vec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm3, %xmm3   # keep sum in xmm3 lower
    vmovapd %xmm0, %xmm3

.Lrow_scalar_loop:
    cmpq    %rbp, %rcx
    jge     .Lrow_scalar_done
    vmovsd  (%r9,%rcx,8), %xmm1
    vmovsd  (%r14,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    incq    %rcx
    jmp     .Lrow_scalar_loop

.Lrow_scalar_done:
    vmovsd  (%r12,%r8,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r12,%r8,8)

    incq    %r8
    jmp     .Lrow_loop

.Lpart1_done:

    # --- Part 2: x2 = x2 + A^T * y_2 ---
    # x2[j] += sum_i A[i*n+j] * y_2[i]
    # Process column-wise: for each i, for each j: x2[j] += A[i*n+j]*y_2[i]
    xorq    %r8, %r8        # i = 0
.Lcol_i_loop:
    cmpq    %rbp, %r8
    jge     .Lpart2_done

    movq    %r8, %rax
    imulq   %rbp, %rax
    leaq    (%rbx,%rax,8), %r9   # pointer to A[i*n]

    vmovsd  (%r15,%r8,8), %xmm0   # y_2[i]
    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   # broadcast y_2[i] into ymm0

    xorq    %rcx, %rcx       # j = 0
    movq    %rbp, %rdx
    andq    $-4, %rdx

.Lcol_j_vec_loop:
    cmpq    %rdx, %rcx
    jge     .Lcol_j_vec_done
    vmovupd (%r9,%rcx,8), %ymm1
    vmovupd (%r13,%rcx,8), %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%r13,%rcx,8)
    addq    $4, %rcx
    jmp     .Lcol_j_vec_loop

.Lcol_j_vec_done:
    vmovsd  (%r15,%r8,8), %xmm3   # scalar y_2[i] for remainder

.Lcol_j_scalar_loop:
    cmpq    %rbp, %rcx
    jge     .Lcol_j_scalar_done
    vmovsd  (%r9,%rcx,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%r13,%rcx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rcx,8)
    incq    %rcx
    jmp     .Lcol_j_scalar_loop

.Lcol_j_scalar_done:
    incq    %r8
    jmp     .Lcol_i_loop

.Lpart2_done:

    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    vzeroupper
    ret

.size mvt, .-mvt
