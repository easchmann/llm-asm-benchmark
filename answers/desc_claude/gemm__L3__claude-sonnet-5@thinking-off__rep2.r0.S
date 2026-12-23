/* gemm.S
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * C = alpha * A*B + beta * C
 *
 * SysV AMD64 calling convention:
 *   rdi = ni
 *   rsi = nj
 *   rdx = nk
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rcx = C
 *   r8  = A
 *   r9  = B
 */

    .text
    .globl gemm
    .type gemm, @function

gemm:
    /* Save callee-saved registers we will use */
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    /* Keep ni, nj, nk, C, A, B in stable registers */
    movq    %rdi, %r12      /* ni */
    movq    %rsi, %r13      /* nj */
    movq    %rdx, %r14      /* nk */
    movq    %rcx, %r15      /* C  */
    movq    %r8,  %rbp      /* A  */
    /* r9 = B, keep as is */

    /* Broadcast alpha (xmm0) and beta (xmm1) into ymm registers */
    vbroadcastsd %xmm0, %ymm2   /* ymm2 = alpha broadcast */
    vbroadcastsd %xmm1, %ymm3   /* ymm3 = beta broadcast */
    vmovsd  %xmm0, %xmm8, %xmm8 /* dummy, not used; keep scalar alpha */
    movq    %r9, %rbx           /* B pointer saved in rbx */

    /* scalar copies for tail processing */
    vmovapd %xmm0, %xmm14   /* scalar alpha */
    vmovapd %xmm1, %xmm15   /* scalar beta */

    /* nj8 = nj - (nj mod 8), compute number of 4-wide (ymm) chunks and remainder */
    /* We'll iterate i from 0 to ni-1 */
    xorq    %r10, %r10      /* i = 0 */

.i_loop:
    cmpq    %r12, %r10
    jge     .done

    /* row pointers:
       A_row = A + i*nk
       C_row = C + i*nj
    */
    movq    %r10, %rax
    imulq   %r14, %rax      /* i*nk */
    leaq    (%rbp,%rax,8), %r8   /* r8 = A_row pointer */

    movq    %r10, %rax
    imulq   %r13, %rax      /* i*nj */
    leaq    (%r15,%rax,8), %r9   /* r9 = C_row pointer */

    /* j loop */
    xorq    %r11, %r11      /* j = 0 */

    /* compute nj - (nj mod 4) for vectorized part */
    movq    %r13, %rdx
    andq    $-4, %rdx        /* rdx = nj rounded down to multiple of 4 */

.j_loop_vec:
    cmpq    %rdx, %r11
    jge     .j_loop_scalar_start

    /* accumulator ymm4 = 0 */
    vxorpd  %ymm4, %ymm4, %ymm4

    xorq    %rcx, %rcx       /* k = 0 */
.k_loop_vec:
    cmpq    %r14, %rcx
    jge     .k_loop_vec_done

    /* a_val = A_row[k], broadcast */
    vbroadcastsd (%r8,%rcx,8), %ymm5

    /* B_row = B + k*nj + j ; load 4 doubles */
    movq    %rcx, %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    leaq    (%rbx,%rax,8), %rsi
    vmovupd (%rsi), %ymm6

    vfmadd231pd %ymm6, %ymm5, %ymm4   /* ymm4 += ymm5 * ymm6 */

    incq    %rcx
    jmp     .k_loop_vec

.k_loop_vec_done:
    /* ymm4 now holds dot products for 4 columns: sum_k A[i,k]*B[k,j..j+3] */
    /* multiply by alpha */
    vmulpd  %ymm2, %ymm4, %ymm4

    /* load C[i, j..j+3], multiply by beta, add */
    vmovupd (%r9,%r11,8), %ymm7
    vmulpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4

    vmovupd %ymm4, (%r9,%r11,8)

    addq    $4, %r11
    jmp     .j_loop_vec

.j_loop_scalar_start:
    /* scalar tail for remaining j */
.j_loop_scalar:
    cmpq    %r13, %r11
    jge     .i_next

    vxorpd  %xmm4, %xmm4, %xmm4   /* scalar accumulator */

    xorq    %rcx, %rcx
.k_loop_scalar:
    cmpq    %r14, %rcx
    jge     .k_loop_scalar_done

    vmovsd  (%r8,%rcx,8), %xmm5    /* A[i,k] */

    movq    %rcx, %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    vmovsd  (%rbx,%rax,8), %xmm6   /* B[k,j] */

    vfmadd231sd %xmm6, %xmm5, %xmm4

    incq    %rcx
    jmp     .k_loop_scalar

.k_loop_scalar_done:
    vmulsd  %xmm14, %xmm4, %xmm4   /* * alpha */

    vmovsd  (%r9,%r11,8), %xmm7
    vmulsd  %xmm15, %xmm7, %xmm7   /* C * beta */
    vaddsd  %xmm7, %xmm4, %xmm4

    vmovsd  %xmm4, (%r9,%r11,8)

    incq    %r11
    jmp     .j_loop_scalar

.i_next:
    incq    %r10
    jmp     .i_loop

.done:
    vzeroupper

    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size gemm, .-gemm
