# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8  = y_2
# r9  = A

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

    movq    %rdi, %r15      # n
    movq    %rsi, %r14      # x1
    movq    %rdx, %r13      # x2
    movq    %rcx, %r12      # y_1
    movq    %r8,  %rbx      # y_2
    movq    %r9,  %r11      # A

    # ----- Part 1: x1[i] += sum_j A[i*n+j] * y_1[j] -----
    xorq    %r10, %r10      # i = 0
.Lrow_loop:
    cmpq    %r15, %r10
    jge     .Lpart2

    movq    %r10, %rax
    imulq   %r15, %rax      # i*n
    leaq    (%r11,%rax,8), %rsi   # A + i*n*8  -> row pointer

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx      # j = 0

    movq    %r15, %r8
    andq    $-4, %r8        # n rounded down to multiple of 4

.Lrow_vec:
    cmpq    %r8, %rcx
    jge     .Lrow_tail_setup

    vmovupd (%rsi,%rcx,8), %ymm1
    vmovupd (%r12,%rcx,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %rcx
    jmp     .Lrow_vec

.Lrow_tail_setup:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0, %xmm0

.Lrow_tail:
    cmpq    %r15, %rcx
    jge     .Lrow_store

    vmovsd  (%rsi,%rcx,8), %xmm1
    vmovsd  (%r12,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lrow_tail

.Lrow_store:
    vmovsd  (%r14,%r10,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%r14,%r10,8)

    incq    %r10
    jmp     .Lrow_loop

.Lpart2:
    # ----- Part 2: x2[i] += sum_j A[j*n+i] * y_2[j] -----
    xorq    %r10, %r10      # col index i
.Lcol_loop:
    cmpq    %r15, %r10
    jge     .Lfinish

    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rcx, %rcx      # j = 0

.Lcol_tail:
    cmpq    %r15, %rcx
    jge     .Lcol_store

    movq    %rcx, %rax
    imulq   %r15, %rax
    addq    %r10, %rax
    vmovsd  (%r11,%rax,8), %xmm1    # A[j*n+i]
    vmovsd  (%rbx,%rcx,8), %xmm2    # y_2[j]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lcol_tail

.Lcol_store:
    vmovsd  (%r13,%r10,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%r13,%r10,8)

    incq    %r10
    jmp     .Lcol_loop

.Lfinish:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    ret

.size mvt,.-mvt
