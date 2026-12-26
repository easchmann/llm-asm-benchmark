/* trmm:
   B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
   A is m x m row-major, unit lower triangular (only A[k][i] for k > i)
   B is m x n row-major, input/output.
   AVX2, AT&T syntax, System V AMD64 calling convention.
*/

.globl trmm
.type trmm, @function

.text

trmm:
    /* Preserve callee-saved registers we will use */
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
       rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B */
    movq    %rdi, %r13          /* m */
    movq    %rsi, %r14          /* n */
    movq    %rdx, %r12          /* A */
    movq    %rcx, %r15          /* B */
    movapd  %xmm0, %xmm2        /* keep alpha in xmm2 */

    /* r8 = n - 4, for vector loop limit (4 doubles per iteration) */
    leaq    -4(%r14), %r8

    /* Outer loop over rows i = 0 .. m-1 */
    xorq    %r9, %r9            /* i = 0 */
.Li_loop:
    cmpq    %r13, %r9
    jge     .Ldone

    /* Inner loop over columns, first process blocks of 4 */
    xorq    %r10, %r10          /* j = 0 */
.Lj_vector:
    cmpq    %r8, %r10
    jg      .Lscalar_tail_loop  /* if j > n-4, handle remainder */

    /* ----- vector block for columns j, j+1, j+2, j+3 ----- */
    vxorpd  %ymm1, %ymm1, %ymm1 /* accumulator = 0 */

    /* k = i + 1 */
    movq    %r9, %r11
    incq    %r11
    cmpq    %r13, %r11
    jge     .Lvector_sum_done   /* no k loop if i == m-1 */

    /* pA = A + (k*m + i) * 8 */
    movq    %r11, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    leaq    (%r12,%rax,8), %rcx

    /* pB = B + (k*n + j) * 8 */
    movq    %r11, %rdx
    imulq   %r14, %rdx
    addq    %r10, %rdx
    leaq    (%r15,%rdx,8), %rsi

.Lk_vector:
    vbroadcastsd (%rcx), %ymm0         /* A[k][i] -> all lanes */
    vmovupd       (%rsi), %ymm3        /* B[k][j..j+3] */
    vmulpd        %ymm0, %ymm3, %ymm3
    vaddpd        %ymm3, %ymm1, %ymm1  /* acc += A[k][i] * B[k][j..] */

    /* move to next k: pA += m*8, pB += n*8 */
    movq    %r13, %rax
    shlq    $3, %rax
    addq    %rax, %rcx
    movq    %r14, %rax
    shlq    $3, %rax
    addq    %rax, %rsi

    incq    %r11
    cmpq    %r13, %r11
    jl      .Lk_vector

.Lvector_sum_done:
    /* load original B[i][j..j+3] */
    movq    %r9, %rax
    imulq   %r14, %rax
    addq    %r10, %rax
    leaq    (%r15,%rax,8), %rcx
    vmovupd (%rcx), %ymm3
    vaddpd  %ymm1, %ymm3, %ymm3          /* B[i][j..] + sum */
    vbroadcastsd %xmm2, %ymm0            /* alpha broadcast */
    vmulpd  %ymm0, %ymm3, %ymm3          /* alpha * (B + sum) */
    vmovupd %ymm3, (%rcx)

    addq    $4, %r10
    jmp     .Lj_vector

    /* ----- scalar remainder columns ----- */
.Lscalar_tail_loop:
    cmpq    %r14, %r10
    jge     .Lnext_i

.Lscalar_one:
    vxorpd  %xmm1, %xmm1, %xmm1          /* sum = 0 */

    /* k = i + 1 */
    movq    %r9, %r11
    incq    %r11
    cmpq    %r13, %r11
    jge     .Lscalar_sum_done

    /* pA = A + (k*m + i)*8 */
    movq    %r11, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    leaq    (%r12,%rax,8), %rcx

    /* pB = B + (k*n + j)*8 */
    movq    %r11, %rdx
    imulq   %r14, %rdx
    addq    %r10, %rdx
    leaq    (%r15,%rdx,8), %rsi

.Lk_scalar:
    movsd   (%rcx), %xmm0                /* A[k][i] */
    movsd   (%rsi), %xmm3                /* B[k][j] */
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm1                 /* sum += A[k][i] * B[k][j] */

    /* move to next k */
    movq    %r13, %rax
    shlq    $3, %rax
    addq    %rax, %rcx
    movq    %r14, %rax
    shlq    $3, %rax
    addq    %rax, %rsi

    incq    %r11
    cmpq    %r13, %r11
    jl      .Lk_scalar

.Lscalar_sum_done:
    /* B[i][j] = alpha * (B[i][j] + sum) */
    movq    %r9, %rax
    imulq   %r14, %rax
    addq    %r10, %rax
    leaq    (%r15,%rax,8), %rcx
    movsd   (%rcx), %xmm3
    addsd   %xmm1, %xmm3
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, (%rcx)

    incq    %r10
    jmp     .Lscalar_tail_loop

.Lnext_i:
    incq    %r9
    jmp     .Li_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size trmm, .-trmm
