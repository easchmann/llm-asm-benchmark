    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta
# rdx = C, rcx = A (after first two args, System V uses rdx, rcx)

syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load constants
    vbroadcastsd %xmm0, %ymm_alpha      # ymm_alpha = {alpha, alpha, alpha, alpha}
    vbroadcastsd %xmm1, %ymm_beta       # ymm_beta  = {beta, beta, beta, beta}

    xorq    %r15, %r15                  # i = 0
.Lrow_loop:
    cmpq    %rdi, %r15
    jge     .Lend

    # r12 = i * n   (stride for C row)
    movq    %r15, %r12
    imulq   %rdi, %r12
    leaq    (%rdx,%r12,8), %r13         # r13 = &C[i][0]

    # r14 = i * m   (stride for A row)
    movq    %r15, %r14
    imulq   %rsi, %r14
    leaq    (%rcx,%r14,8), %r14         # r14 = &A[i][0]

    xorq    %rbx, %rbx                  # j = 0
.Lcol_loop:
    cmpq    %r15, %rbx
    jg      .Lnext_row                  # only j <= i

    # r10 = j * m   (stride for A row j)
    movq    %rbx, %r10
    imulq   %rsi, %r10
    leaq    (%rcx,%r10,8), %r10         # r10 = &A[j][0]

    # compute dot = sum_{k=0}^{m-1} A[i][k] * A[j][k]
    vxorpd  %ymm2, %ymm2, %ymm2        # acc = 0.0
    xorq    %r11, %r11                  # k = 0

.Ldot_loop:
    cmpq    %rsi, %r11
    jge     .Ldot_done

    # mask for full vector? We'll do scalar remainder anyway (simple version)
    vmovupd (%r14,%r11,8), %ymm3       # load A[i][k..k+3]
    vmovupd (%r10,%r11,8), %ymm4       # load A[j][k..k+3]
    vmulpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %r11
    jmp     .Ldot_loop

.Ldot_done:
    # sum the 4 lanes
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vshufpd $1, %xmm2, %xmm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vmovsd  %xmm2, %xmm3                # low 64-bit = sum

    # dot = sum
    # now compute C[i][j] = beta * C[i][j] + alpha * dot
    movq    %rbx, %rax
    imulq   %rdi, %rax
    leaq    (%rdx,%rax,8), %rax         # &C[i][j]? Wait, compute index i*n + j
    # Actually we have r13 = &C[i][0]; so offset j
    movsd   (%r13,%rbx,8), %xmm4
    vmulsd  %ymm_beta, %xmm4, %xmm4    # beta * C[i][j]  (using scalar part)
    vmulsd  %ymm_alpha, %xmm3, %xmm3   # alpha * dot
    vaddsd  %xmm3, %xmm4, %xmm4
    movsd   %xmm4, (%r13,%rbx,8)

    incq    %rbx
    jmp     .Lcol_loop

.Lnext_row:
    incq    %r15
    jmp     .Lrow_loop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
    .align 32
.Lalpha_ymm:
    .double 0.0
.Lbeta_ymm:
    .double 0.0
