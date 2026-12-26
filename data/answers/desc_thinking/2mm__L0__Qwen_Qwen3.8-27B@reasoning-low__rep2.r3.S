.code64
.globl mm2
.type mm2, @function

.text
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $96, %rsp

    /*
     * System V x86-64 calling convention:
     *   rdi=ni, rsi=nj, rdx=nk, rcx=nl
     *   xmm0=alpha, xmm1=beta
     *   r8=tmp, r9=A
     *   16(%rbp)=B, 24(%rbp)=C, 32(%rbp)=D
     *
     * Local variables:
     *   -8(%rbp)  = A
     *   -16(%rbp) = B
     *   -24(%rbp) = C
     *   -32(%rbp) = D
     *   -40(%rbp) = ni
     *   -48(%rbp) = nj
     *   -56(%rbp) = nk
     *   -64(%rbp) = nl
     *   -72(%rbp) = tmp
     *   -80(%rbp) = alpha
     *   -88(%rbp) = beta
     */

    movq    %rdi, -40(%rbp)
    movq    %rsi, -48(%rbp)
    movq    %rdx, -56(%rbp)
    movq    %rcx, -64(%rbp)
    movq    %r8,  -72(%rbp)
    movq    %r9,  -8(%rbp)
    movq    16(%rbp), -16(%rbp)
    movq    24(%rbp), -24(%rbp)
    movq    32(%rbp), -32(%rbp)
    movsd   %xmm0, -80(%rbp)
    movsd   %xmm1, -88(%rbp)

    /* ========== PART 1: tmp = alpha * (A * B) ========== */
    /* tmp[i*nj+j] = alpha * sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j] */

    xorl    %edi, %edi
.Lp1_i:
    movq    -40(%rbp), %rax
    cmpq    %rax, %rdi
    jge     .Lp1_done

    /* r8 = &A[i][0] = A + i*nk*8 */
    movq    %rdi, %rax
    movq    -56(%rbp), %rcx
    imulq   %rcx, %rax
    shlq    $3, %rax
    movq    -8(%rbp), %rcx
    addq    %rax, %rcx
    movq    %rcx, %r8

    xorl    %ecx, %ecx
.Lp1_j:
    movq    -48(%rbp), %rax
    cmpq    %rax, %rcx
    jge     .Lp1_i_next

    /* r9 = pA = &A[i][k], stride 8 */
    movq    %r8, %r9
    /* r11 = pB = &B[0][j], r10 = B_col_stride = nj*8 */
    movq    -16(%rbp), %r10
    movq    %rcx, %r11
    shlq    $3, %r11
    addq    %r10, %r11
    movq    -48(%rbp), %r10
    shlq    $3, %r10

    xorpd   %xmm0, %xmm0

    movq    -56(%rbp), %rdx
.Lp1_k:
    testq   %rdx, %rdx
    jz      .Lp1_k_done
    movsd   (%r9), %xmm1
    mulsd   (%r11), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r9
    addq    %r10, %r11
    decq    %rdx
    jmp     .Lp1_k
.Lp1_k_done:

    mulsd   -80(%rbp), %xmm0

    /* Store: tmp[i*nj+j] = acc */
    movq    -72(%rbp), %r9
    movq    -48(%rbp), %r10
    movq    %rdi, %rax
    imulq   %r10, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    addq    %r9, %rax
    movsd   %xmm0, (%rax)

    incq    %rcx
    jmp     .Lp1_j
.Lp1_i_next:
    incq    %rdi
    jmp     .Lp1_i
.Lp1_done:

    /* ========== PART 2: D = beta*D + tmp * C ========== */
    /* D[i*nl+j] = beta*D[i*nl+j] + sum_{k=0}^{nj-1} tmp[i*nj+k] * C[k*nl+j] */

    xorl    %edi, %edi
.Lp2_i:
    movq    -40(%rbp), %rax
    cmpq    %rax, %rdi
    jge     .Lp2_done

    /* r8 = &tmp[i][0] = tmp + i*nj*8 */
    movq    %rdi, %rax
    movq    -48(%rbp), %rcx
    imulq   %rcx, %rax
    shlq    $3, %rax
    movq    -72(%rbp), %rcx
    addq    %rax, %rcx
    movq    %rcx, %r8

    /* r9 = &D[i][0] = D + i*nl*8 */
    movq    %rdi, %rax
    movq    -64(%rbp), %rcx
    imulq   %rcx, %rax
    shlq    $3, %rax
    movq    -32(%rbp), %rcx
    addq    %rax, %rcx
    movq    %rcx, %r9

    /* r12 = nl*8 (C column stride) */
    movq    -64(%rbp), %r12
    shlq    $3, %r12

    xorl    %ecx, %ecx
.Lp2_j:
    movq    -64(%rbp), %rax
    cmpq    %rax, %rcx
    jge     .Lp2_i_next

    /* r10 = &D[i][j] = pD + j*8 */
    movq    %r9, %r10
    movq    %rcx, %rax
    shlq    $3, %rax
    addq    %rax, %r10

    /* acc = beta * D[i][j] */
    movsd   (%r10), %xmm0
    mulsd   -88(%rbp), %xmm0

    /* rsi = pTmp = &tmp[i][0], stride 8 */
    movq    %r8, %rsi

    /* rdx = &C[0][j] = C + j*8 */
    movq    -24(%rbp), %rdx
    movq    %rcx, %rax
    shlq    $3, %rax
    addq    %rax, %rdx

    /* k loop: nj iterations */
    movq    -48(%rbp), %r13
.Lp2_k:
    testq   %r13, %r13
    jz      .Lp2_k_done
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    %r12, %rdx
    decq    %r13
    jmp     .Lp2_k
.Lp2_k_done:

    movsd   %xmm0, (%r10)

    incq    %rcx
    jmp     .Lp2_j
.Lp2_i_next:
    incq    %rdi
    jmp     .Lp2_i
.Lp2_done:

    leave
    ret

.size mm2, .-mm2
