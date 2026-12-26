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
     *   r8=tmp, r9=A, r10=B, r11=C
     *   8(%rbp)=D (11th arg on stack)
     *
     * Stack locals:
     *   -8(%rbp)  = A
     *   -16(%rbp) = B
     *   -24(%rbp) = C
     *   -32(%rbp) = ni
     *   -40(%rbp) = nj
     *   -48(%rbp) = nk
     *   -56(%rbp) = nl
     *   -64(%rbp) = tmp
     *   -72(%rbp) = alpha
     *   -80(%rbp) = beta
     */

    movq    %r9, -8(%rbp)
    movq    %r10, -16(%rbp)
    movq    %r11, -24(%rbp)
    movq    %rdi, -32(%rbp)
    movq    %rsi, -40(%rbp)
    movq    %rdx, -48(%rbp)
    movq    %rcx, -56(%rbp)
    movq    %r8, -64(%rbp)
    movsd   %xmm0, -72(%rbp)
    movsd   %xmm1, -80(%rbp)

    /* ========== PART 1: tmp = alpha * (A * B) ========== */
    /* tmp[i*nj+j] = alpha * sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j] */

    xorl    %edi, %edi              /* i = 0 */
.Lp1_i:
    movq    -32(%rbp), %rax
    cmpq    %rax, %rdi              /* i < ni? */
    jge     .Lp1_done

    /* r8 = &A[i][0] = A + i*nk*8 */
    movq    -8(%rbp), %r8
    movq    -48(%rbp), %r9
    movq    %rdi, %rax
    imulq   %r9, %rax               /* rax = i*nk */
    shlq    $3, %rax
    addq    %r8, %rax
    movq    %rax, %r8

    xorl    %ecx, %ecx              /* j = 0 */
.Lp1_j:
    movq    -40(%rbp), %rax
    cmpq    %rax, %rcx              /* j < nj? */
    jge     .Lp1_i_next

    /* Setup pointers for k loop */
    movq    %r8, %r9                /* r9 = pA = &A[i][0], stride 8 */
    movq    -16(%rbp), %r10         /* r10 = B */
    movq    %rcx, %r11
    shlq    $3, %r11                /* r11 = j*8 */
    addq    %r10, %r11              /* r11 = pB = &B[0][j] */
    movq    -40(%rbp), %r10
    shlq    $3, %r10                /* r10 = B_col_stride = nj*8 */

    xorpd   %xmm0, %xmm0            /* acc = 0.0 */

    movq    -48(%rbp), %rdx         /* k loop: nk iterations */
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

    /* acc *= alpha */
    mulsd   -72(%rbp), %xmm0

    /* Store: tmp[i*nj+j] = acc */
    movq    -64(%rbp), %r9
    movq    -40(%rbp), %r10
    movq    %rdi, %rax
    imulq   %r10, %rax              /* rax = i*nj */
    addq    %rcx, %rax              /* rax = i*nj + j */
    shlq    $3, %rax
    addq    %r9, %rax               /* rax = &tmp[i*nj+j] */
    movsd   %xmm0, (%rax)

    incq    %rcx
    jmp     .Lp1_j
.Lp1_i_next:
    incq    %rdi
    jmp     .Lp1_i
.Lp1_done:

    /* ========== PART 2: D = beta*D + tmp * C ========== */
    /* D[i*nl+j] = beta*D[i*nl+j] + sum_{k=0}^{nj-1} tmp[i*nj+k] * C[k*nl+j] */

    xorl    %edi, %edi              /* i = 0 */
.Lp2_i:
    movq    -32(%rbp), %rax
    cmpq    %rax, %rdi              /* i < ni? */
    jge     .Lp2_done

    /* r8 = &tmp[i][0] = tmp + i*nj*8 */
    movq    -64(%rbp), %r8
    movq    -40(%rbp), %r9
    movq    %rdi, %rax
    imulq   %r9, %rax
    shlq    $3, %rax
    addq    %r8, %rax
    movq    %rax, %r8

    /* r9 = &D[i][0] = D + i*nl*8 */
    movq    8(%rbp), %r9
    movq    -56(%rbp), %rax
    movq    %rdi, %rcx
    imulq   %rax, %rcx              /* rcx = i*nl */
    shlq    $3, %rcx
    addq    %r9, %rcx
    movq    %rcx, %r9

    /* r12 = C_col_stride = nl*8 */
    movq    -56(%rbp), %r12
    shlq    $3, %r12

    xorl    %ecx, %ecx              /* j = 0 */
.Lp2_j:
    movq    -56(%rbp), %rax
    cmpq    %rax, %rcx              /* j < nl? */
    jge     .Lp2_i_next

    /* r10 = pD = &D[i][j] = D_row + j*8 */
    movq    %r9, %r10
    movq    %rcx, %rax
    shlq    $3, %rax
    addq    %r10, %rax
    movq    %rax, %r10

    /* acc = beta * D[i][j] */
    movsd   (%r10), %xmm0
    mulsd   -80(%rbp), %xmm0

    /* rsi = p_tmp = &tmp[i][0], stride 8 */
    movq    %r8, %rsi

    /* rdx = pC = &C[0][j] = C + j*8, stride r12 */
    movq    -24(%rbp), %rdx
    movq    %rcx, %rax
    shlq    $3, %rax
    addq    %rdx, %rax

    /* k loop: k = 0 to nj-1 */
    movq    -40(%rbp), %r13         /* r13 = nj (loop count) */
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

    /* D[i][j] = acc */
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
