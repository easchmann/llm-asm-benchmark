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

    # Save callee-saved regs we'll use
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

    # ---------- Phase 1: x1[i] += sum_j A[i*n+j]*y_1[j]  (row-major, fast) ----------
    xorq    %r10, %r10      # i = 0
.Lrow_loop:
    cmpq    %rbp, %r10
    jge     .Lcol_phase

    movq    %r10, %rax
    imulq   %rbp, %rax
    leaq    (%rbx,%rax,8), %r8    # r8 = &A[i*n]   (row pointer)

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r9, %r9        # j = 0

    movq    %rbp, %rcx
    andq    $-4, %rcx       # n rounded down to multiple of 4

.Lrow_vec:
    cmpq    %rcx, %r9
    jge     .Lrow_tail_setup
    vmovupd (%r8,%r9,8), %ymm1
    vmovupd (%r14,%r9,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %r9
    jmp     .Lrow_vec

.Lrow_tail_setup:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # xmm0 low = partial sum

.Lrow_tail:
    cmpq    %rbp, %r9
    jge     .Lrow_store
    vmovsd  (%r8,%r9,8), %xmm1
    vmovsd  (%r14,%r9,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Lrow_tail

.Lrow_store:
    vmovsd  (%r12,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%r10,8)

    incq    %r10
    jmp     .Lrow_loop

    # ---------- Phase 2: x2[i] += sum_j A[j*n+i]*y_2[j]  (column access) ----------
.Lcol_phase:
    # First, add current x2 unchanged -> we'll accumulate into temp buffer approach:
    # We iterate j (rows of A), broadcasting y_2[j], and do vectorized add into x2
    # across i. x2 is modified in place: x2[i] += A[j][i]*y_2[j] for each j.

    xorq    %r9, %r9        # j = 0
.Lcol_outer:
    cmpq    %rbp, %r9
    jge     .Ldone_pop

    movq    %r9, %rax
    imulq   %rbp, %rax
    leaq    (%rbx,%rax,8), %r8     # r8 = &A[j*n]  (row pointer, used as column source)

    vmovsd  (%r15,%r9,8), %xmm3    # y_2[j]
    vmovddup %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3   # broadcast y_2[j] into ymm3 (4 doubles)

    xorq    %r10, %r10      # i = 0
    movq    %rbp, %rcx
    andq    $-4, %rcx

.Lcol_vec:
    cmpq    %rcx, %r10
    jge     .Lcol_tail
    vmovupd (%r8,%r10,8), %ymm1      # A[j][i..i+3]
    vmovupd (%r13,%r10,8), %ymm2     # x2[i..i+3]
    vfmadd231pd %ymm3, %ymm1, %ymm2  # x2 += A*y2[j]
    vmovupd %ymm2, (%r13,%r10,8)
    addq    $4, %r10
    jmp     .Lcol_vec

.Lcol_tail:
    cmpq    %rbp, %r10
    jge     .Lcol_next
    vmovsd  (%r8,%r10,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%r13,%r10,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%r10,8)
    incq    %r10
    jmp     .Lcol_tail

.Lcol_next:
    incq    %r9
    jmp     .Lcol_outer

.Ldone_pop:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    vzeroupper
    ret
