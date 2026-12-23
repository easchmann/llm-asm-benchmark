    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# rdi = ni, rsi = nj, rdx = nk
# xmm0 = alpha, xmm1 = beta
# rcx = C, r8 = A, r9 = B

gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Store alpha and beta in xmm8, xmm9 (volatile but okay)
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # r10 = ni, r11 = nj
    mov     %rdi, %r10
    mov     %rsi, %r11

    xor     %r12, %r12   # i = 0

.Li_loop:
    cmp     %r10, %r12
    jge     .Ldone

    xor     %r13, %r13   # j = 0

.Lj_loop:
    cmp     %r11, %r13
    jge     .Lnext_i

    # Compute offset C[i][j] = i*nj + j
    mov     %r12, %rax
    imul    %r11, %rax
    add     %r13, %rax
    lea     (%rcx,%rax,8), %r14   # r14 = &C[i][j]

    # Initialize sum = 0 (scalar double in xmm0)
    vxorpd  %xmm0, %xmm0, %xmm0

    xor     %r15, %r15            # k = 0

.Lk_loop:
    cmp     %rdx, %r15
    jge     .Lend_k

    # load A[i][k]
    mov     %r12, %rax
    imul    %rdx, %rax
    add     %r15, %rax
    vmovsd  (%r8,%rax,8), %xmm1

    # load B[k][j]
    mov     %r15, %rax
    imul    %r11, %rax
    add     %r13, %rax
    vmovsd  (%r9,%rax,8), %xmm2

    # sum += A[i][k] * B[k][j]
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    inc     %r15
    jmp     .Lk_loop

.Lend_k:
    # multiply sum by alpha
    vmulsd  %xmm8, %xmm0, %xmm0

    # load C[i][j], scale by beta, add
    vmovsd  (%r14), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0

    # store back
    vmovsd  %xmm0, (%r14)

    inc     %r13
    jmp     .Lj_loop

.Lnext_i:
    inc     %r12
    jmp     .Li_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
.size gemm, .-gemm
