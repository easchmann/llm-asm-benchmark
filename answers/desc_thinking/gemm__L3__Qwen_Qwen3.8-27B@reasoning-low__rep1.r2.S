.text
.globl gemm

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V x86-64 calling convention:
#   rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, r9=C, [rsp+8]=A, [rsp+16]=B

gemm:
    # Load A and B from stack (before any pushes)
    movq    8(%rsp), %r10       # A
    movq    16(%rsp), %r11      # B

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk

    # Precompute strides
    movq    %r13, %rsi
    salq    $3, %rsi                # rsi = nj * 8
    leaq    (%rsi, %rsi), %rdi     # rdi = nj * 16

    # Broadcast alpha and beta to YMM
    vbroadcastsd %xmm0, %ymm3      # ymm3 = [alpha, alpha]
    vbroadcastsd %xmm1, %ymm4      # ymm4 = [beta, beta]

    xorq    %rax, %rax             # i = 0
.Louter:
    # Compute A row pointer: r15 = &A[i][0]
    movq    %r14, %rdx
    imulq   %rax, %rdx
    leaq    (%r10, %rdx, 8), %r15

    # Compute C row pointer: r10 = &C[i][0]
    movq    %r13, %rdx
    imulq   %rax, %rdx
    leaq    (%r9, %rdx, 8), %r10

    # 2-wide j loop: condition is rbx < nj-1
    xorq    %rbx, %rbx
    movq    %r13, %rdx
    decq    %rdx                   # rdx = nj - 1
.Lmid:
    cmpq    %rdx, %rbx
    jae     .Lmid_done

    # --- Compute dot product for 2 columns (j, j+1) ---
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator = 0
    movq    %r15, %r8             # A running pointer
    leaq    (%r11, %rbx, 8), %rdx # B running pointer = &B[0][j]

    # 2x unrolled inner k-loop
    movq    %r14, %rcx
    shrq    $1, %rcx              # rcx = nk / 2
.Linner2:
    # k-th element: B[k][j] at (%rdx), B[k][j+1] at 8(%rdx)
    vmovsd       (%r8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd      (%rdx), %ymm2
    vmulpd       %ymm2, %ymm1, %ymm2
    vaddpd       %ymm2, %ymm0, %ymm0
    # (k+1)-th element
    vmovsd       8(%r8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd      8(%rdx), %ymm2
    vmulpd       %ymm2, %ymm1, %ymm2
    vaddpd       %ymm2, %ymm0, %ymm0

    addq       $16, %r8
    addq       %rdi, %rdx
    decq       %rcx
    jne        .Linner2

    # Handle odd nk remainder (one extra k iteration)
    leaq       (%r15, %r14, 8), %rcx   # end of A row
    cmpq       %r8, %rcx
    je         .Linner_done

    vmovsd       (%r8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd      (%rdx), %ymm2
    vmulpd       %ymm2, %ymm1, %ymm2
    vaddpd       %ymm2, %ymm0, %ymm0
.Linner_done:

    # C[i][j]   = alpha * acc_lo + beta * C[i][j]
    # C[i][j+1] = alpha * acc_hi + beta * C[i][j+1]
    vmovupd    (%r10, %rbx, 8), %ymm2
    vmulpd     %ymm3, %ymm0, %ymm0
    vmulpd     %ymm4, %ymm2, %ymm2
    vaddpd     %ymm2, %ymm0, %ymm0
    vmovupd    %ymm0, (%r10, %rbx, 8)

    addq       $2, %rbx
    jmp        .Lmid
.Lmid_done:

    # --- Handle odd nj: one remaining column ---
    cmpq       %r13, %rbx
    je         .Lnext_i

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r15, %r8
    leaq    (%r11, %rbx, 8), %rdx
    movq    %r14, %rcx
.Linner1:
    vmovsd   (%r8), %xmm1
    vmovsd   (%rdx), %xmm2
    vmulsd   %xmm2, %xmm1, %xmm2
    vaddsd   %xmm2, %xmm0, %xmm0
    addq     $8, %r8
    addq     %rsi, %rdx
    decq     %rcx
    jne      .Linner1

    vmovsd   (%r10, %rbx, 8), %xmm2
    vmulsd   %xmm3, %xmm0, %xmm0
    vmulsd   %xmm4, %xmm2, %xmm2
    vaddsd   %xmm2, %xmm0, %xmm0
    vmovsd   %xmm0, (%r10, %rbx, 8)

.Lnext_i:
    incq     %rax
    cmpq     %r12, %rax
    jb       .Louter

    # Epilogue
    vzeroupper
    popq     %r15
    popq     %r14
    popq     %r13
    popq     %r12
    popq     %rbx
    ret
