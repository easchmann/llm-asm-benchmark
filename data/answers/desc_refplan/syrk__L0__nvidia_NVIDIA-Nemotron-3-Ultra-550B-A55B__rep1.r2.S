/* void syrk(long n, long m, double alpha, double beta, double *C, const double *A) */
.globl syrk
.type syrk,@function
syrk:
    pushq   %rbx                    /* save callee-saved rbx */

    /* rbx = m & -4  (largest multiple of 4 <= m) */
    movq    %rsi, %rbx
    andq    $-4, %rbx

    /* r9 = C (current row), r8 = A row i, rdx = i = 0 */
    movq    %rdx, %r9
    movq    %rcx, %r8
    xorq    %rdx, %rdx              /* i = 0 */

    /* xmm0 = alpha, xmm1 = beta already */

.outer_loop:
    cmpq    %rdi, %rdx              /* i < n ? */
    jge     .outer_done

    /* inner loop over j = 0 .. i */
    movq    %rcx, %r10              /* r10 = A row j (starts at A) */
    xorq    %r11, %r11              /* j = 0 */

.inner_loop:
    cmpq    %rdx, %r11              /* j <= i ? */
    jg      .inner_done

    /* dot product of row i (r8) and row j (r10) */
    vxorpd  %ymm2, %ymm2, %ymm2     /* vector accumulator = 0 */
    xorq    %rax, %rax              /* k = 0 */

.vector_loop:
    cmpq    %rbx, %rax              /* k < rbx ? */
    jge     .vector_done

    vmovupd (%r8,%rax,8), %ymm3     /* load 4 doubles from A[i][k] */
    vmovupd (%r10,%rax,8), %ymm4    /* load 4 doubles from A[j][k] */
    vmulpd  %ymm3, %ymm4, %ymm4     /* multiply */
    vaddpd  %ymm4, %ymm2, %ymm2     /* accumulate */
    addq    $4, %rax
    jmp     .vector_loop

.vector_done:
    /* reduce ymm2 to scalar in xmm5 */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3      /* swap the two doubles in xmm2 */
    vaddsd  %xmm3, %xmm2, %xmm2
    movsd   %xmm2, %xmm5            /* xmm5 = vector part sum */

    /* scalar tail k = rbx .. m-1 */
    movq    %rbx, %rax
.scalar_loop:
    cmpq    %rsi, %rax              /* k < m ? */
    jge     .scalar_done

    movsd   (%r8,%rax,8), %xmm3
    movsd   (%r10,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    incq    %rax
    jmp     .scalar_loop

.scalar_done:
    /* C[i][j] = beta * C[i][j] + alpha * dot */
    movsd   (%r9,%r11,8), %xmm3     /* load C[i][j] */
    vmulsd  %xmm1, %xmm3, %xmm3     /* beta * C[i][j] */
    vmulsd  %xmm0, %xmm5, %xmm4     /* alpha * dot */
    vaddsd  %xmm4, %xmm3, %xmm3
    movsd   %xmm3, (%r9,%r11,8)     /* store */

    /* next j */
    incq    %r11
    leaq    (%r10,%rsi,8), %r10     /* r10 += 8*m */
    jmp     .inner_loop

.inner_done:
    /* next i */
    incq    %rdx
    leaq    (%r8,%rsi,8), %r8       /* r8 += 8*m */
    leaq    (%r9,%rdi,8), %r9       /* r9 += 8*n */
    jmp     .outer_loop

.outer_done:
    popq    %rbx
    vzeroupper
    ret
