# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8  = y_2
# r9  = A
#
# x1[i] += sum_j A[i*n+j] * y_1[j]
# x2[j] += sum_i A[i*n+j] * y_2[i]   (i.e. x2 += A^T * y_2)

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

    # ---------- Part 1: x1[i] += sum_j A[i*n+j] * y_1[j] ----------
    xorq    %r8, %r8        # i = 0
.Lrow_loop:
    cmpq    %rbp, %r8
    jge     .Lpart1_done

    movq    %r8, %rax
    imulq   %rbp, %rax
    leaq    (%rbx,%rax,8), %r9   # pointer to A[i*n]

    vxorpd  %ymm0, %ymm0, %ymm0  # accumulator vector
    xorq    %rcx, %rcx           # j = 0
    movq    %rbp, %rdx
    andq    $-4, %rdx            # n rounded down to multiple of 4

.Lcol_loop_vec:
    cmpq    %rdx, %rcx
    jge     .Lcol_loop_tail_prep

    vmovupd (%r9,%rcx,8), %ymm1
    vmovupd (%r14,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     .Lcol_loop_vec

.Lcol_loop_tail_prep:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0, %xmm0   # sum now in low double of xmm0

.Lcol_loop_scalar:
    cmpq    %rbp, %rcx
    jge     .Lrow_done

    vmovsd  (%r9,%rcx,8), %xmm1
    vmovsd  (%r14,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rcx
    jmp     .Lcol_loop_scalar

.Lrow_done:
    vmovsd  (%r12,%r8,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%r8,8)

    incq    %r8
    jmp     .Lrow_loop

.Lpart1_done:

    # ---------- Part 2: x2[j] += sum_i A[i*n+j] * y_2[i] ----------
    # For each row i, broadcast y_2[i], multiply with A[i*n .. i*n+n-1],
    # accumulate into x2[0..n-1].
    xorq    %r8, %r8        # i = 0
.Lrow2_loop:
    cmpq    %rbp, %r8
    jge     .Ldone_body

    movq    %r8, %rax
    imulq   %rbp, %rax
    leaq    (%rbx,%rax,8), %r9   # pointer to A[i*n]

    vmovsd  (%r15,%r8,8), %xmm3
    vbroadcastsd %xmm3, %ymm3    # broadcast y_2[i]

    xorq    %rcx, %rcx
    movq    %rbp, %rdx
    andq    $-4, %rdx

.Lcol2_loop_vec:
    cmpq    %rdx, %rcx
    jge     .Lcol2_loop_scalar_prep

    vmovupd (%r9,%rcx,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd (%r13,%rcx,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rcx,8)

    addq    $4, %rcx
    jmp     .Lcol2_loop_vec

.Lcol2_loop_scalar_prep:
.Lcol2_loop_scalar:
    cmpq    %rbp, %rcx
    jge     .Lrow2_done

    vmovsd  (%r9,%rcx,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%r13,%rcx,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rcx,8)

    incq    %rcx
    jmp     .Lcol2_loop_scalar

.Lrow2_done:
    incq    %r8
    jmp     .Lrow2_loop

.Ldone_body:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    ret

.size mvt, .-mvt
