# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8  = y_2
# r9  = A
#
# x1[i] += sum_j A[i*n+j] * y_1[j]      (row dot product, row-major, contiguous)
# x2[i] += sum_j A[j*n+i] * y_2[j]      (column access, strided by n)

    .text
    .globl mvt
    .type mvt,@function
mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    # Save n (callee-saved registers used to hold values across loops)
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %rbp      # rbp = n
    movq    %rsi, %r12      # r12 = x1
    movq    %rdx, %r13      # r13 = x2
    movq    %rcx, %r14      # r14 = y_1
    movq    %r8,  %r15      # r15 = y_2
    movq    %r9,  %rbx      # rbx = A

    # ---- Part 1: x1 = x1 + A * y_1 ----
    xorq    %rdi, %rdi      # i = 0
.Lrow_loop:
    cmpq    %rbp, %rdi
    jge     .Lpart2

    movq    %rdi, %rax
    imulq   %rbp, %rax      # i*n
    leaq    (%rbx,%rax,8), %r9   # pointer to A[i*n + 0]
    movq    %r14, %r10      # pointer to y_1[0]

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx      # j = 0
    movq    %rbp, %r8
    andq    $-4, %r8        # n rounded down to multiple of 4

.Lrow_vec:
    cmpq    %r8, %rcx
    jge     .Lrow_tail_setup
    vmovupd (%r9,%rcx,8), %ymm1
    vmovupd (%r10,%rcx,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %rcx
    jmp     .Lrow_vec

.Lrow_tail_setup:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0[0] = sum
    vmovsd  %xmm0, %xmm0, %xmm3   # keep accumulator in xmm3

.Lrow_tail:
    cmpq    %rbp, %rcx
    jge     .Lrow_store
    vmovsd  (%r9,%rcx,8), %xmm1
    vmovsd  (%r10,%rcx,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm3
    incq    %rcx
    jmp     .Lrow_tail

.Lrow_store:
    vmovsd  (%r12,%rdi,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r12,%rdi,8)

    incq    %rdi
    jmp     .Lrow_loop

.Lpart2:
    # ---- Part 2: x2 = x2 + A^T * y_2 ----
    # x2[i] += sum_j A[j*n+i] * y_2[j]
    xorq    %rdi, %rdi      # i = 0
.Lcol_loop:
    cmpq    %rbp, %rdi
    jge     .Lend_body

    vxorpd  %xmm0, %xmm0, %xmm0   # scalar accumulator
    xorq    %rcx, %rcx      # j = 0

.Lcol_tail:
    cmpq    %rbp, %rcx
    jge     .Lcol_store
    movq    %rcx, %rax
    imulq   %rbp, %rax
    addq    %rdi, %rax           # j*n + i
    vmovsd  (%rbx,%rax,8), %xmm1
    vmovsd  (%r15,%rcx,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0
    incq    %rcx
    jmp     .Lcol_tail

.Lcol_store:
    vmovsd  (%r13,%rdi,8), %xmm4
    vaddsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rdi,8)

    incq    %rdi
    jmp     .Lcol_loop

.Lend_body:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    ret

    .size mvt,.-mvt
