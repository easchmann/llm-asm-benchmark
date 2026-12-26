    .globl gemm
    .text
    .p2align 4
    .type gemm, @function

gemm:
    # Args: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, r8=C, r9=A, [rsp+8]=B
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $64, %rsp
    andq    $-32, %rsp

    # Save callee-saved registers
    pushq   %rax
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # r15 = B (from stack)
    movq    16(%rbp), %r15    # B pointer
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %r8,  %rbx        # C pointer
    movq    %r9,  %r11        # A pointer
    # alpha in xmm0, beta in xmm1

    movq    $0, %rax          # i = 0

.Li:
    cmpq    %rax, %r12
    jge     .Ldone_i

    # C_row = C + i*nj
    imulq   %r13, %rax, %rcx  # rcx = i * nj
    leaq    (%rbx, %rcx), %rcx  # C_row

    # C[j] *= beta for all j
    # Process 4 doubles at a time using YMM registers
    movq    %r13, %rdx
    shrq    $2, %rdx          # nj/4
    movq    %rcx, %rsi        # pointer to C_row
    movq    %rdx, %r8         # loop counter for 4-double chunks

    # Broadcast beta to YMM
    vmovsd  0, %xmm2          # placeholder, we'll use proper broadcast
    # Actually, let's just use the beta value in xmm1
    vbroadcastsd %xmm1, %ymm2

.Lbvl:
    testq   %r8, %r8
    jz      .Lbvd
    vmovupd (%rsi), %ymm0     # Load C[j..j+3]
    vmulpd  %ymm2, %ymm0, %ymm0  # C[j..j+3] *= beta
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    decq    %r8
    jmp     .Lbvl

.Lbvd:
    # Handle remaining 1-3 doubles
    movq    %r13, %rcx
    andq    $3, %rcx
    movq    %r13, %r10
    shrq    $2, %r10
    imulq   $32, %r10
    leaq    (%rcx, %r10), %rsi  # C_row + (nj/4)*32
.Lbsl:
    testq   %rcx, %rcx
    jz      .Lbsd
    vmulsd  (%rsi), %xmm1, %xmm0
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jmp     .Lbsl
.Lbsd:

    # Now do the main computation
    # A_row = A + i*nk
    movq    %rax, %rcx
    imulq   %r14, %rcx
    leaq    (%r11, %rcx), %rcx  # A_row

    # C_row again
    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    (%rbx, %rcx), %rcx  # C_row

    # Broadcast alpha to YMM
    vbroadcastsd %xmm0, %ymm3

    movq    $0, %r8           # k = 0
.Lk:
    cmpq    %r8, %r14
    jge     .Lend_k

    # Load A[i][k]
    movq    %r8, %rsi
    imulq   $8, %rsi
    movsd   (%rcx, %rsi), %xmm1  # A_row + k*8

    # temp = alpha * A[i][k], broadcast to YMM
    vmulsd  %xmm0, %xmm1, %xmm1
    vbroadcastsd %xmm1, %ymm1

    # B_row = B + k*nj
    movq    %r8, %rsi
    imulq   %r13, %rsi
    leaq    (%r15, %rsi), %rsi  # B_row

    # For each j in chunks of 4
    movq    %r13, %rdi
    shrq    $2, %rdi          # nj/4
    movq    %rcx, %r9         # C_row
    movq    %rdi, %r10

.Lkvl:
    testq   %r10, %r10
    jz      .Lkvd
    vmovupd (%r9), %ymm0      # C[j..j+3]
    vmovupd (%rsi), %ymm2     # B[k][j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm2  # temp * B
    vaddpd  %ymm2, %ymm0, %ymm0  # C += temp*B
    vmovupd %ymm0, (%r9)
    addq    $32, %r9
    addq    $32, %rsi
    decq    %r10
    jmp     .Lkvl

.Lkvd:
    # Handle remaining 1-3 doubles
    movq    %r13, %r10
    andq    $3, %r10
    movq    %r13, %r11
    shrq    $2, %r11
    imulq   $32, %r11
    leaq    (%r9, %r11), %r9     # C_row + (nj/4)*32
    movq    %r13, %r11
    shrq    $2, %r11
    imulq   $32, %r11
    leaq    (%rsi, %r11), %rsi   # B_row + (nj/4)*32
.Lksl:
    testq   %r10, %r10
    jz      .Lksd
    vmovsd  (%r9), %xmm0          # C[j]
    vmulsd  (%rsi), %xmm1, %xmm2  # B[k][j] * temp
    vaddsd  %xmm2, %xmm0, %xmm0   # C[j] += B[k][j]*temp
    vmovsd  %xmm0, (%r9)
    addq    $8, %r9
    addq    $8, %rsi
    decq    %r10
    jmp     .Lksl
.Lksd:

    incq    %r8
    jmp     .Lk
.Lend_k:

    incq    %rax
    jmp     .Li
.Ldone_i:

    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rax
    movq    %rbp, %rsp
    popq    %rbp
    ret

    .size gemm, .-gemm
