.text
.globl trmm
.type trmm, @function

trmm:
    pushq   %rbx
    pushq   %r12

    /* rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha */
    movq    %rdi, %r11      /* r11 will be used for i (row of B) */
    movq    %rsi, %r12      /* r12 = n */
    movq    %rdx, %rax      /* rax = A base */
    movq    %rcx, %r8       /* r8 = B base */

    /* broadcast alpha to ymm0 */
    movsd   %xmm0, %xmm1
    unpcklpd %xmm1, %xmm1
    movdqa  %xmm1, %xmm1
    /* broadcast xmm1 to ymm0 */
    vmovddup %xmm1, %ymm0

    /* r12 vector limit: n & -4 */
    andq    $-4, %r12       /* r12 = n & -4 (multiple of 4, or 0) */
    movq    %rsi, %rbx      /* rbx = n (for scalar tail count) */

    /*
     * i = 0
     * r11 = i
     */
    movq    $0, %r11

.Lrow_loop:
    /* i = r11, compare with m (rdi) */
    cmpq    %rdi, %r11
    jge     .Lrow_done

    /*
     * r8 points to B + 8*n*i
     * r8 = B + i*n*8
     * We update r8 at the end of each row iteration.
     */
    /* r8 is currently pointing to row i of B. Let's verify: initially r8 = B, and we advance after each row. */

    /*
     * k loop: k from i+1 to m-1
     * For each k:
     *   val = A[k][i] = A[k*m + i]
     *   B[i][j] += val * B[k][j] for all j
     */
    movq    %r11, %r13      /* r13 = i */
    leaq    1(%r13), %r13   /* r13 = i + 1 = k start */
    cmpq    %rdi, %r13
    jge     .Lk_loop_done

.Lk_loop:
    /* r13 = k */
    /* Compute address A + 8*(k*m + i) = A + 8*k*m + 8*i */
    /* rax = A base, rdi = m, r13 = k, r11 = i */
    /* offset = 8*(k*m + i) */
    movq    %r13, %r9       /* r9 = k */
    imulq   %rdi, %r9       /* r9 = k*m */
    addq    %r11, %r9       /* r9 = k*m + i */
    leaq    (%rax, %r9, 8), %r10   /* r10 = &A[k][i] */

    /* load A[k][i] into xmm, broadcast to ymm2 */
    movsd   (%r10), %xmm2
    unpcklpd %xmm2, %xmm2
    /* broadcast xmm2 to ymm2 */
    vinsertf128 $1, %xmm2, %xmm2, %ymm2

    /* Now for all j in [0, n): B[i][j] += ymm2 * B[k][j] */
    /* Vector part: j from 0 to r12 step 4 */
    /* r8 = &B[i][0], r10 = &A[k][i] but we need &B[k][0] */
    /* B[k][j] is at B + 8*(k*n + j) */
    /* &B[k][0] = B + 8*k*n = r8 - 8*i*n + 8*k*n = r8 + 8*(k-i)*n */
    /* r8 points to B[i][0]. B[k][0] = B[i][0] + 8*(k-i)*n */
    movq    %r13, %r14      /* r14 = k */
    subq    %r11, %r14      /* r14 = k - i */
    imulq   %rsi, %r14      /* r14 = (k-i)*n */
    leaq    (%r8, %r14, 8), %r15   /* r15 = &B[k][0] */

    /* Vector loop over j */
    movq    $0, %rcx        /* rcx = j */
    cmpq    %r12, %rcx
    jge     .Lvec_done

.Lvec_inner:
    /* Load B[k][j..j+3] */
    vmovupd (%r15, %rcx, 8), %ymm3
    /* Load B[i][j..j+3] */
    vmovupd (%r8, %rcx, 8), %ymm4
    /* ymm4 = ymm4 + ymm2 * ymm3 */
    vmulpd  %ymm3, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8, %rcx, 8)
    addq    $4, %rcx
    cmpq    %r12, %rcx
    jl      .Lvec_inner

.Lvec_done:
    /* Scalar tail: j from r12 to n-1 */
    movq    %r12, %rcx
    cmpq    %rbx, %rcx
    jge     .Lk_loop_done_inner

.Lscal_inner:
    movsd   (%r15, %rcx, 8), %xmm3
    movsd   (%r8, %rcx, 8), %xmm4
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%r8, %rcx, 8)
    addq    $1, %rcx
    cmpq    %rbx, %rcx
    jl      .Lscal_inner

.Lk_loop_done_inner:
    /* Next k */
    addq    $1, %r13
    cmpq    %rdi, %r13
    jl      .Lk_loop

.Lk_loop_done:
    /*
     * Scale row i by alpha
     * B[i][j] = alpha * B[i][j] for all j
     * r8 = &B[i][0]
     */
    /* Vector part */
    movq    $0, %rcx
    cmpq    %r12, %rcx
    jge     .Lscale_vec_done

.Lscale_vec:
    vmulpd  %ymm0, (%r8, %rcx, 8), %ymm4
    vmovupd %ymm4, (%r8, %rcx, 8)
    addq    $4, %rcx
    cmpq    %r12, %rcx
    jl      .Lscale_vec

.Lscale_vec_done:
    /* Scalar tail */
    movq    %r12, %rcx
    cmpq    %rbx, %rcx
    jge     .Lscale_done

.Lscale_scal:
    mulsd   %xmm0, (%r8, %rcx, 8)
    addq    $1, %rcx
    cmpq    %rbx, %rcx
    jl      .Lscale_scal

.Lscale_done:
    /* Next row */
    addq    %rsi, %r15      /* r15 = n (temporary) */
    leaq    (%r8, %r15, 8), %r8   /* r8 = &B[i+1][0] */
    addq    $1, %r11
    jmp     .Lrow_loop

.Lrow_done:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
