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

    # Precompute B row stride (bytes)
    movq    %r13, %rsi
    salq    $3, %rsi             # rsi = nj * 8
    movq    %rsi, %rdx
    salq    $1, %rdx             # rdx = 2 * nj * 8

    # Broadcast scalars to YMM
    vbroadcastsd %xmm0, %ymm3    # ymm3 = [alpha, alpha]
    vbroadcastsd %xmm1, %ymm4    # ymm4 = [beta,  beta]

    xorq    %rax, %rax           # i = 0
.Louter:
    # r15 = &A[i*nk]
    movq    %r14, %r8
    imulq   %rax, %r8
    leaq    (%r11, %r8, 8), %r15

    # rbp = &C[i*nj]
    movq    %r13, %r8
    imulq   %rax, %r8
    leaq    (%r10, %r8, 8), %rbp

    # j-loop
    xorq    %rcx, %rcx           # j = 0
.Lmid:
    leaq    (%rcx, $2), %r8
    cmpq    %r13, %r8            # compare (j+2) with nj
    ja      .Lmid_odd            # if (j+2) > nj, not enough for 2-wide

    # --- 2-column dot product ---
    vxorpd  %ymm0, %ymm0, %ymm0  # acc = 0
    movq    %r15, %r8            # r8 = &A[i][0]
    leaq    (%rbx, %rcx, 8), %r9 # r9 = &B[0][j]
    movq    %r14, %r10
    shrq    $1, %r10             # r10 = nk/2

.Linner2:
    vmovsd       (%r8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd      (%r9), %ymm2
    vmulpd       %ymm2, %ymm1, %ymm2
    vaddpd       %ymm2, %ymm0, %ymm0

    vmovsd       8(%r8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd      (%r9, %rsi), %ymm2
    vmulpd       %ymm2, %ymm1, %ymm2
    vaddpd       %ymm2, %ymm0, %ymm0

    addq       $16, %r8
    addq       %rdx, %r9
    decq       %r10
    jne        .Linner2

    # Odd-k remainder
    testl    $1, %r14
    je       .Linner2_done

    vmovsd       (%r8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd      (%r9), %ymm2
    vmulpd       %ymm2, %ymm1, %ymm2
    vaddpd       %ymm2, %ymm0, %ymm0

.Linner2_done:
    # C[i][j..j+1] = alpha*acc + beta*C[i][j..j+1]
    vmovupd    (%rbp, %rcx, 8), %ymm2
    vmulpd     %ymm3, %ymm0, %ymm0
    vmulpd     %ymm4, %ymm2, %ymm2
    vaddpd     %ymm2, %ymm0, %ymm0
    vmovupd    %ymm0, (%rbp, %rcx, 8)

    addq       $2, %rcx
    jmp        .Lmid

.Lmid_odd:
    cmpq    %r13, %rcx
    je      .Lnext_i

    # --- Scalar dot product for last column ---
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r15, %r8            # r8 = &A[i][0]
    leaq    (%rbx, %rcx, 8), %r9 # r9 = &B[0][j]
    movq    %r14, %r10           # r10 = nk

.Linner1:
    vmovsd   (%r8), %xmm1
    vmovsd   (%r9), %xmm2
    vmulsd   %xmm2, %xmm1, %xmm2
    vaddsd   %xmm2, %xmm0, %xmm0
    addq     $8, %r8
    addq     %rsi, %r9
    decq     %r10
    jne      .Linner1

    # C[i][j] = alpha*acc + beta*C[i][j]
    vmovsd   (%rbp, %rcx, 8), %xmm2
    vmulsd   %xmm3, %xmm0, %xmm0
    vmulsd   %xmm4, %xmm2, %xmm2
    vaddsd   %xmm2, %xmm0, %xmm0
    vmovsd   %xmm0, (%rbp, %rcx, 8)

.Lnext_i:
    incq     %rax
    cmpq     %r12, %rax
    jb       .Louter

    vzeroupper
    popq     %r15
    popq     %r14
    popq     %r13
    popq     %r12
    popq     %rbp
    popq     %rbx
    ret
