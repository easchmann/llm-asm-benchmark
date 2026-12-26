# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8  = y_2
# r9  = A

.globl mvt
.text
.p2align 4
mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # Save args into stable registers
    movq    %rdi, %rbp      # n
    movq    %rsi, %r12      # x1
    movq    %rdx, %r13      # x2
    movq    %rcx, %r14      # y_1
    movq    %r8,  %r15      # y_2
    movq    %r9,  %rbx      # A

    # ---------- First loop: x1[i] += sum_j A[i*n+j] * y_1[j] ----------
    xorq    %r10, %r10      # i = 0
.Lrow_loop1:
    cmpq    %rbp, %r10
    jge     .Lrow_loop1_done

    movq    %r10, %rax
    imulq   %rbp, %rax      # i*n
    leaq    (%rbx,%rax,8), %r8   # A + i*n*8 = row pointer
    movq    %r14, %r9            # y_1 pointer

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx      # j = 0

    movq    %rbp, %rdx
    andq    $-4, %rdx       # n rounded down to multiple of 4

.Linner1_vec:
    cmpq    %rdx, %rcx
    jge     .Linner1_tail

    vmovupd (%r8,%rcx,8), %ymm1
    vmovupd (%r9,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     .Linner1_vec

.Linner1_tail:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0, %xmm0

.Linner1_scalar:
    cmpq    %rbp, %rcx
    jge     .Linner1_done

    vmovsd  (%r8,%rcx,8), %xmm1
    vmovsd  (%r9,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rcx
    jmp     .Linner1_scalar

.Linner1_done:
    vmovsd  (%r12,%r10,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%r10,8)

    incq    %r10
    jmp     .Lrow_loop1

.Lrow_loop1_done:

    # ---------- Second loop: x2[i] += sum_j A[j*n+i] * y_2[j] ----------
    # Column access is strided; accumulate per-i using scalar strided load,
    # but to use vectors we process 4 i's at a time (unit stride in i),
    # loading A[j*n + i..i+3] contiguous for fixed j.

    xorq    %r10, %r10      # i = 0
    movq    %rbp, %rdx
    andq    $-4, %rdx       # n rounded down to multiple of 4 (for i loop)

.Lcol_loop2_vec:
    cmpq    %rdx, %r10
    jge     .Lcol_loop2_tail

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx      # j = 0
.Lcol_inner2_vec:
    cmpq    %rbp, %rcx
    jge     .Lcol_inner2_vec_done

    movq    %rcx, %rax
    imulq   %rbp, %rax      # j*n
    addq    %r10, %rax      # j*n + i
    leaq    (%rbx,%rax,8), %r8

    vmovupd (%r8), %ymm1
    vmovsd  (%r15,%rcx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %rcx
    jmp     .Lcol_inner2_vec

.Lcol_inner2_vec_done:
    vmovupd (%r13,%r10,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%r10,8)

    addq    $4, %r10
    jmp     .Lcol_loop2_vec

.Lcol_loop2_tail:
    cmpq    %rbp, %r10
    jge     .Lcol_loop2_done

    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rcx, %rcx      # j = 0
.Lcol_inner2_scalar:
    cmpq    %rbp, %rcx
    jge     .Lcol_inner2_scalar_done

    movq    %rcx, %rax
    imulq   %rbp, %rax
    addq    %r10, %rax
    vmovsd  (%rbx,%rax,8), %xmm1
    vmovsd  (%r15,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rcx
    jmp     .Lcol_inner2_scalar

.Lcol_inner2_scalar_done:
    vmovsd  (%r13,%r10,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%r10,8)

    incq    %r10
    jmp     .Lcol_loop2_tail

.Lcol_loop2_done:

    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    ret
