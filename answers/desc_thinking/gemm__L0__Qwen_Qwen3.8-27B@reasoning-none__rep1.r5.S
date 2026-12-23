    .globl gemm
    .text
    .p2align 4
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, r8=C, r9=A, [rsp+8]=B

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $16, %rsp
    andq    $-32, %rsp

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Load B from stack (it's the 8th argument, at [rsp+8] before push, now after pushes)
    # At function entry after push rbp; mov rsp,rbp:
    # [rbp] = saved rbp
    # [rbp+8] = return address
    # [rbp+16] = B (8th argument)
    movq    16(%rbp), %r15    # B pointer
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %r8,  %rbx        # C pointer
    movq    %r9,  %r11        # A pointer
    # alpha in xmm0, beta in xmm1

    # i = 0
    movq    $0, %rax

.Li:
    cmpq    %rax, %r12
    jge     .Ldone_i

    # C_row = C + i*nj
    imulq   %r13, %rax, %rcx  # rcx = i * nj
    leaq    (%rbx, %rcx, 8), %rcx  # C_row

    # Scale C[i][0..nj-1] by beta
    # Process 4 doubles at a time
    movq    %r13, %rdx
    shrq    $2, %rdx          # nj/4
    movq    %rcx, %rsi        # pointer to C_row
    movq    %rdx, %r8         # loop counter for 4-double chunks

    # Broadcast beta to YMM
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
    # rsi already points to the right place after processing full chunks
    movq    %r13, %r10
    andq    $3, %r10          # remainder count

.Lbsl:
    testq   %r10, %r10
    jz      .Lbsd
    vmulsd  (%rsi), %xmm1, %xmm0
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %r10
    jmp     .Lbsl
.Lbsd:

    # Now do the main computation: for k in 0..nk-1
    # A_row = A + i*nk
    movq    %rax, %rcx
    imulq   %r14, %rcx
    leaq    (%r11, %rcx, 8), %rcx  # A_row pointer

    # C_row again
    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    (%rbx, %rcx, 8), %rcx  # C_row pointer

    # Broadcast alpha to YMM
    vbroadcastsd %xmm0, %ymm3

    # k = 0
    movq    $0, %r8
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
    leaq    (%r15, %rsi, 8), %rsi  # B_row pointer

    # Process C_row and B_row in chunks of 4
    # C_row is at rcx, B_row is at rsi
    # Save pointers for the main loop
    movq    %rcx, %r9         # C_ptr
    movq    %rsi, %r10        # B_ptr

    # Number of full 4-double chunks
    movq    %r13, %r11
    shrq    $2, %r11          # nj/4

.Lkvl:
    testq   %r11, %r11
    jz      .Lkvd
    vmovupd (%r9), %ymm0      # C[j..j+3]
    vmovupd (%r10), %ymm2     # B[k][j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm2  # temp * B
    vaddpd  %ymm2, %ymm0, %ymm0  # C += temp*B
    vmovupd %ymm0, (%r9)
    addq    $32, %r9
    addq    $32, %r10
    decq    %r11
    jmp     .Lkvl

.Lkvd:
    # Handle remaining 1-3 doubles
    movq    %r13, %r11
    andq    $3, %r11          # remainder count
    # r9 and r10 already point to the start of remainder

.Lksl:
    testq   %r11, %r11
    jz      .Lksd
    vmovsd  (%r9), %xmm0          # C[j]
    vmulsd  (%r10), %xmm1, %xmm2  # B[k][j] * temp
    vaddsd  %xmm2, %xmm0, %xmm0   # C[j] += B[k][j]*temp
    vmovsd  %xmm0, (%r9)
    addq    $8, %r9
    addq    $8, %r10
    decq    %r11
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
    movq    %rbp, %rsp
    popq    %rbp
    ret

    .size gemm, .-gemm
