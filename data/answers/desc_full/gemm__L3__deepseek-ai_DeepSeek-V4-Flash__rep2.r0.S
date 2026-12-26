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

    # Store alpha and beta in xmm8, xmm9 (non-volatile? No – need to save)
    # Actually xmm8-xmm15 are volatile, but we can use them since we don't call.
    vmovsd  %xmm0, %xmm8
    vmovsd  %xmm1, %xmm9

    # r10 = ni, r11 = nj
    mov     %rdi, %r10
    mov     %rsi, %r11

    # Quick zero-out registers used for strides.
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

    # Initialize sum = 0 (as vector length accumulators)
    vxorpd  %ymm0, %ymm0, %ymm0   # sum0
    xor     %r15, %r15            # k = 0

    # For each k, compute A[i][k] * B[k][j] and broadcast A value.
.Lk_loop:
    cmp     %rdx, %r15
    jge     .Lend_k

    # load A[i][k]
    mov     %r12, %rax
    imul    %rdx, %rax
    add     %r15, %rax
    vmovsd  (%r8,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # load B[k][j] (scalar) — we need many columns of B row k, j is scalar? Actually we need B[k][j] only.
    mov     %r15, %rax
    imul    %r11, %rax
    add     %r13, %rax
    vmovsd  (%r9,%rax,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    inc     %r15
    jmp     .Lk_loop

.Lend_k:
    # Now sum0 = gamma * sum (actually we have not multiplied by alpha yet)
    # We need to multiply sum by alpha and add beta*C[i][j].
    # Since the inner loop only computes one scalar sum, we can just take low 64-bit.

    vmovsd  %xmm0, %xmm1          # move sum from ymm0 -> xmm0 low lane (but careful we clobber xmm0? we'll use another reg)
    # Actually ymm0 contains sum in all lanes, we use lane0.
    # multiply by alpha
    vmovsd  %xmm8, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm0

    # load C[i][j] and scale by beta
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
