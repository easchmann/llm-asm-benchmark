    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# B = alpha * A^T * B, A unit lower triangular (m x m, row-major), B m x n row-major.

trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

    vbroadcastsd %xmm0, %ymm15  # ymm15 = alpha (all 4 lanes)

    # nvec = (n / 4) * 4 ; nrem = n - nvec
    movq    %r13, %rbp
    andq    $-4, %rbp           # rbp = nvec
    movq    %r13, %rax
    subq    %rbp, %rax          # rax = nrem (0..3)
    movq    %rax, %rbx          # rbx = nrem saved

    # Outer loop over column blocks j = 0,4,8,... nvec
    xorq    %r8, %r8            # r8 = j (column base)

.Lblock_loop:
    cmpq    %rbp, %r8
    jge     .Ltail_cols

    # Inner loop over k = m-1 down to 0
    movq    %r12, %r9
    decq    %r9                 # r9 = k

.Lk_loop:
    # rdi = &B[k][j]
    movq    %r9, %rax
    imulq   %r13, %rax          # k * n
    addq    %r8, %rax           # k*n + j
    leaq    (%r15, %rax, 8), %rdi

    # load ymm0 = B[k][j..j+3]
    vmovupd (%rdi), %ymm0

    # ymm0 *= alpha
    vmulpd  %ymm15, %ymm0, %ymm0

    # loop i = k+1 .. m-1
    leaq    1(%r9), %r10        # r10 = i

.Li_loop:
    cmpq    %r12, %r10
    jge     .Li_done

    # rsi_tmp = i*m + k
    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    vmovsd  (%r14, %rax, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # rax = i*n + j
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    vmovupd (%r15, %rax, 8), %ymm2

    vfmadd231pd %ymm2, %ymm1, %ymm0     # ymm0 += ymm2 * ymm1

    incq    %r10
    jmp     .Li_loop

.Li_done:
    vmovupd %ymm0, (%rdi)

    decq    %r9
    jns     .Lk_loop

    addq    $4, %r8
    jmp     .Lblock_loop

# ----- tail: columns nvec..n-1 processed with scalar-ish SIMD width 1,
#       but we handle up to 3 remaining columns with scalar code.
.Ltail_cols:
    testq   %rbx, %rbx
    jz      .Ldone

    # j base = nvec (rbp)
    movq    %rbp, %r8

.Ltail_j:
    cmpq    %r13, %r8
    jge     .Ldone

    movq    %r12, %r9
    decq    %r9                 # k = m-1

.Lt_k:
    movq    %r9, %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    leaq    (%r15, %rax, 8), %rdi

    vmovsd  (%rdi), %xmm0
    vmulsd  %xmm0, %xmm15, %xmm0   # scalar alpha multiply (use low lane of ymm15)

    leaq    1(%r9), %r10

.Lt_i:
    cmpq    %r12, %r10
    jge     .Lt_idone

    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    vmovsd  (%r14, %rax, 8), %xmm1

    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    vmovsd  (%r15, %rax, 8), %xmm2

    vfmadd231sd %xmm2, %xmm1, %xmm0

    incq    %r10
    jmp     .Lt_i

.Lt_idone:
    vmovsd  %xmm0, (%rdi)

    decq    %r9
    jns     .Lt_k

    incq    %r8
    jmp     .Ltail_j

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size trmm, .-trmm
