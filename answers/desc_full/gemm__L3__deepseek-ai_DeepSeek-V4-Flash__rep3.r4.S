    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta, 
#           double *C, const double *A, const double *B)
#
# Arguments:
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
#   rcx = C, r8 = A, r9 = B

gemm:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp

    # Store alpha in xmm14, beta in xmm15
    vmovapd %xmm0, %xmm14
    vmovapd %xmm1, %xmm15

    # i = 0
    xorl    %r12d, %r12d
.Li_loop:
    cmpq    %rdi, %r12
    jge     .Ldone

    # j = 0
    xorl    %r13d, %r13d
.Lj_loop:
    cmpq    %rsi, %r13
    jge     .Li_next

    # Compute &C[i][j] = C + (i*nj + j)*8
    movq    %r12, %rax
    imulq   %rsi, %rax
    addq    %r13, %rax
    shlq    $3, %rax
    leaq    (%rcx, %rax), %r10     # r10 = &C[i][j]

    # Load C[i][j] and scale by beta
    vmovsd  (%r10), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0    # beta * C[i][j]
    vmovq   %xmm0, %xmm13           # save in xmm13 (corrected from vmovsd)

    # &A[i][0] = A + i*nk*8
    movq    %r12, %rax
    imulq   %rdx, %rax
    shlq    $3, %rax
    leaq    (%r8, %rax), %r14       # r14 = &A[i][0]

    # &B[0][j] = B + j*8 (stride for B is nj*8)
    shlq    $3, %r13
    leaq    (%r9, %r13), %r15       # r15 = &B[0][j]
    shrq    $3, %r13                # restore j

    # k = 0, acc = 0.0
    xorl    %r11d, %r11d
    vxorpd  %xmm1, %xmm1, %xmm1

.Lk_loop:
    cmpq    %rdx, %r11
    jge     .Lk_done

    # Load A[i][k]
    vmovsd  (%r14), %xmm2

    # Compute &B[k][j] = r15 + k*nj*8
    movq    %r11, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    leaq    (%r15, %rax), %rbx      # rbx = &B[k][j]

    vmovsd  (%rbx), %xmm3

    vmulsd  %xmm2, %xmm3, %xmm2     # a_ik * b_kj
    vaddsd  %xmm2, %xmm1, %xmm1     # acc += a_ik * b_kj

    addq    $8, %r14                # next A element
    incq    %r11
    jmp     .Lk_loop

.Lk_done:
    # acc = alpha * acc
    vmulsd  %xmm14, %xmm1, %xmm1
    # C = beta*C + alpha*acc
    vaddsd  %xmm13, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10)

    incq    %r13
    jmp     .Lj_loop

.Li_next:
    incq    %r12
    jmp     .Li_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
