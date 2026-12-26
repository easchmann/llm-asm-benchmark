# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8  = y_2
# r9  = A

.globl mvt
.type mvt, @function

mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    # Save args we need across both loops
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15      # n
    movq    %rsi, %r14      # x1
    movq    %rdx, %r13      # x2
    movq    %rcx, %r12      # y_1
    movq    %r8,  %rbp      # y_2
    movq    %r9,  %rbx      # A

    # ---------- First loop: x1[i] += sum_j A[i*n+j] * y_1[j] ----------
    xorq    %r8, %r8        # i = 0
.Lloop1_i:
    cmpq    %r15, %r8
    jge     .Lloop1_done

    movq    %r8, %rax
    imulq   %r15, %rax      # i*n
    leaq    (%rbx,%rax,8), %r9   # pointer to A[i*n]
    movq    %r12, %r10           # y_1 pointer

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx           # j = 0
    movq    %r15, %rdx
    andq    $-4, %rdx            # n rounded down to multiple of 4

.Lloop1_j_vec:
    cmpq    %rdx, %rcx
    jge     .Lloop1_j_scalar_init

    vmovupd (%r9,%rcx,8), %ymm1
    vmovupd (%r10,%rcx,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %rcx
    jmp     .Lloop1_j_vec

.Lloop1_j_scalar_init:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0, %xmm3   # running scalar sum in xmm3

.Lloop1_j_scalar:
    cmpq    %r15, %rcx
    jge     .Lloop1_j_end

    vmovsd  (%r9,%rcx,8), %xmm1
    vmovsd  (%r10,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    incq    %rcx
    jmp     .Lloop1_j_scalar

.Lloop1_j_end:
    vmovsd  (%r14,%r8,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%r8,8)

    incq    %r8
    jmp     .Lloop1_i

.Lloop1_done:

    # ---------- Second loop: x2[i] += sum_j A[j*n+i] * y_2[j] ----------
    # This loop has a column-major access pattern on A, so we compute it
    # column-wise accumulation: for each j, for each i: x2[i] += A[j*n+i]*y_2[j]
    # This gives contiguous memory access to A row (j*n+i for varying i),
    # matching cache-friendly pattern, and is mathematically equivalent since
    # we just add contributions in a different order.

    # First, zero a temporary accumulation isn't needed since x2 already
    # holds initial values; we add contributions in-place.

    xorq    %rcx, %rcx            # j = 0
.Lloop2_j:
    cmpq    %r15, %rcx
    jge     .Lloop2_done

    vmovsd  (%rbp,%rcx,8), %xmm5  # y_2[j]
    vmovddup %xmm5, %xmm5
    vinsertf128 $1, %xmm5, %ymm5, %ymm5   # broadcast y_2[j] into ymm5

    movq    %rcx, %rax
    imulq   %r15, %rax            # j*n
    leaq    (%rbx,%rax,8), %r9    # pointer to A[j*n]

    xorq    %r8, %r8              # i = 0
    movq    %r15, %rdx
    andq    $-4, %rdx

.Lloop2_i_vec:
    cmpq    %rdx, %r8
    jge     .Lloop2_i_scalar

    vmovupd (%r9,%r8,8), %ymm1       # A[j*n+i..i+3]
    vmovupd (%r13,%r8,8), %ymm2      # x2[i..i+3]
    vfmadd231pd %ymm5, %ymm1, %ymm2
    vmovupd %ymm2, (%r13,%r8,8)
    addq    $4, %r8
    jmp     .Lloop2_i_vec

.Lloop2_i_scalar:
    cmpq    %r15, %r8
    jge     .Lloop2_i_end

    vmovsd  (%r9,%r8,8), %xmm1
    vmovsd  (%rbp,%rcx,8), %xmm2     # y_2[j] scalar
    vmulsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%r13,%r8,8), %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%r8,8)
    incq    %r8
    jmp     .Lloop2_i_scalar

.Lloop2_i_end:
    incq    %rcx
    jmp     .Lloop2_j

.Lloop2_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

.Ldone:
    vzeroupper
    ret

.size mvt, .-mvt
