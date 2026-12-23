.text
.globl gemm

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V x86-64 calling convention:
#   rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta
#   rcx=C, r8=A, r9=B

gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = ni
    movq    %rsi, %r13          # r13 = nj
    movq    %rdx, %r14          # r14 = nk
    movq    %rcx, %r10          # r10 = C base
    movq    %r8,  %r11          # r11 = A base
    movq    %r9,  %rbx          # rbx = B base

    # r15 = B row stride in bytes = nj * 8
    movq    %r13, %r15
    salq    $3, %r15

    # Broadcast scalars to YMM
    vbroadcastsd %xmm0, %ymm3    # ymm3 = alpha
    vbroadcastsd %xmm1, %ymm4    # ymm4 = beta

    xorq    %rax, %rax           # i = 0
.Louter:
    # Compute A row start: A + i * nk * 8
    movq    %r14, %r8
    imulq   %rax, %r8            # r8 = i * nk
    salq    $3, %r8              # r8 = i * nk * 8
    addq    %r11, %rdx           # rdx = A_row_start

    # Compute C row start: C + i * nj * 8
    movq    %r13, %r8
    imulq   %rax, %r8            # r8 = i * nj
    salq    $3, %r8              # r8 = i * nj * 8
    addq    %r10, %rbp           # rbp = C_row_start

    xorq    %rcx, %rcx           # j = 0
.Lmid:
    # Check if we can do 2-wide: (j + 2) <= nj
    movq    %rcx, %r8
    addq    $2, %r8
    cmpq    %r13, %r8
    ja      .Lmid_odd

    # --- 2-column dot product ---
    vxorpd  %ymm0, %ymm0, %ymm0  # acc = 0
    movq    %rdx, %r8            # r8 = A pointer (starts at A_row_start)

    # r9 = B + j * 8 (pointer to B[0][j])
    movq    %rcx, %r9
    salq    $3, %r9
    addq    %rbx, %r9

    # r10 = nk / 2 (number of 2-element chunks)
    movq    %r14, %r10
    shrq    $1, %r10

.Linner2:
    # Load B[k][j] and B[k][j+1]
    vmovupd  (%r9), %ymm2

    # A[k] * B[k][j..j+1]
    vmovsd   (%r8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmulpd   %ymm2, %ymm1, %ymm1
    vaddpd   %ymm1, %ymm0, %ymm0

    # A[k+1] * B[k+1][j..j+1]
    vmovsd   8(%r8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd  %r15(%r9), %ymm2
    vmulpd   %ymm2, %ymm1, %ymm1
    vaddpd   %ymm1, %ymm0, %ymm0

    addq     $16, %r8
    addq     %r15, %r9
    decq     %r10
    jne      .Linner2

    # Odd-k remainder
    testq    $1, %r14
    je       .Linner2_done

    vmovsd   (%r8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd  (%r9), %ymm2
    vmulpd   %ymm2, %ymm1, %ymm1
    vaddpd   %ymm1, %ymm0, %ymm0

.Linner2_done:
    # C[i][j..j+1] = alpha*acc + beta*C[i][j..j+1]
    movq     %rcx, %r8
    salq     $3, %r8
    addq     %rbp, %r8            # r8 = &C[i][j]

    vmovupd  (%r8), %ymm2
    vmulpd   %ymm3, %ymm0, %ymm0
    vmulpd   %ymm4, %ymm2, %ymm2
    vaddpd   %ymm2, %ymm0, %ymm0
    vmovupd  %ymm0, (%r8)

    addq     $2, %rcx
    jmp      .Lmid

.Lmid_odd:
    # Check if j < nj
    cmpq     %r13, %rcx
    je       .Lnext_i

    # --- Scalar dot product for last column ---
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rdx, %r8            # r8 = A pointer

    # r9 = B + j * 8
    movq    %rcx, %r9
    salq    $3, %r9
    addq    %rbx, %r9

    movq    %r14, %r10           # r10 = nk

.Linner1:
    vmovsd   (%r8), %xmm1
    vmovsd   (%r9), %xmm2
    vmulsd   %xmm2, %xmm1, %xmm2
    vaddsd   %xmm2, %xmm0, %xmm0
    addq     $8, %r8
    addq     %r15, %r9
    decq     %r10
    jne      .Linner1

    # C[i][j] = alpha*acc + beta*C[i][j]
    movq     %rcx, %r8
    salq     $3, %r8
    addq     %rbp, %r8            # r8 = &C[i][j]

    vmovsd   (%r8), %xmm2
    vmulsd   %xmm3, %xmm0, %xmm0
    vmulsd   %xmm4, %xmm2, %xmm2
    vaddsd   %xmm2, %xmm0, %xmm0
    vmovsd   %xmm0, (%r8)

.Lnext_i:
    incq     %rax
    cmpq     %r12, %rax
    jb       .Louter

    vzeroupper
    popq     %r15
    popq     %r14
    popq     %r13
    popq     %r12
    popq     %r11
    popq     %r10
    popq     %rbp
    popq     %rbx
    ret
