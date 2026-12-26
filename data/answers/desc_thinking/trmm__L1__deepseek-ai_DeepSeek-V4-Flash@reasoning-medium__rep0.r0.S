/* trmm: B = alpha * (B + A^T * B?) -- actually per spec
   for each row i increasing:
     B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
   A is unit lower triangular (diagonal ignored, only k>i entries used)
   System V AMD64 calling convention, AVX2, GNU assember AT&T syntax */

.globl trmm
.type trmm, @function

.text

trmm:
    /* Save callee-saved registers we use */
    pushq   %rbx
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

    /* rbx = n - 4 (used for vector loop condition) */
    leaq    -4(%r14), %rbx

    /* outer loop over rows i = 0 .. m-1 */
    xorq    %r9, %r9            /* i = 0 */
.Li_loop:
    cmpq    %r13, %r9
    jge     .Ldone

    /* inner loop over columns, processed in blocks of 4 */
    xorq    %r10, %r10          /* j = 0 */
.Lj_loop:
    cmpq    %rbx, %r10
    jg      .Lscalar_tail       /* if j > n-4, handle remainder */

    /* ---------- vector block for j, j+1, j+2, j+3 ---------- */
    vxorpd  %ymm1, %ymm1, %ymm1 /* accumulator = 0 */

    /* k = i+1 */
    movq    %r9, %r11
    incq    %r11
    cmpq    %r13, %r11
    jge     .Lk_done_vector     /* no k loop if i == m-1 */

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

.Lk_loop:
    vbroadcastsd (%rcx), %ymm0          /* A[k][i] → all lanes */
    vmovupd (%rsi), %ymm3               /* B[k][j..j+3] */
    vfmadd231pd %ymm0, %ymm3, %ymm1     /* acc += A[k][i] * B[k][j..] */

    /* move to next k: pA += m*8, pB += n*8 */
    movq    %r13, %rax
    shlq    $3, %rax
    addq    %rax, %rcx
    movq    %r14, %rax
    shlq    $3, %rax
    addq    %rax, %rsi
    incq    %r11
    cmpq    %r13, %r11
    jl      .Lk_loop

.Lk_done_vector:
    /* load original B[i][j..j+3] */
    movq    %r9, %rax
    imulq   %r14, %rax
    addq    %r10, %rax
    leaq    (%r15,%rax,8), %rcx
    vmovupd (%rcx), %ymm3
    vaddpd  %ymm1, %ymm3, %ymm3         /* B[i][j] + acc */
    vbroadcastsd %xmm2, %ymm0           /* alpha broadcast */
    vmulpd  %ymm0, %ymm3, %ymm3         /* alpha * (...) */
    vmovupd %ymm3, (%rcx)               /* store result */

    addq    $4, %r10
    jmp     .Lj_loop

    /* ---------- scalar tail for remaining columns ---------- */
.Lscalar_tail:
    cmpq    %r14, %r10
    jge     .Lnext_i

    /* scalar j */
    vxorpd  %xmm1, %xmm1, %xmm1         /* sum = 0 */
    movq    %r9, %r11
    incq    %r11                        /* k = i+1 */
    cmpq    %r13, %r11
    jge     .Lscalar_done_sum

    /* pA = A + (k*m + i)*8 */
    movq    %r11, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    leaq    (%r12,%rax,8), %rbx

    /* pB = B + (k*n + j)*8 */
    movq    %r11, %rdx
    imulq   %r14, %rdx
    addq    %r10, %rdx
    leaq    (%r15,%rdx,8), %rsi

.Lscalar_k_loop:
    movsd   (%rbx), %xmm0               /* A[k][i] */
    movsd   (%rsi), %xmm3               /* B[k][j] */
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm1                /* sum += A[k][i]*B[k][j] */

    /* move to next k */
    movq    %r13, %rax
    shlq    $3, %rax
    addq    %rax, %rbx
    movq    %r14, %rax
    shlq    $3, %rax
    addq    %rax, %rsi
    incq    %r11
    cmpq    %r13, %r11
    jl      .Lscalar_k_loop

.Lscalar_done_sum:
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
    jmp     .Lscalar_tail

.Lnext_i:
    incq    %r9
    jmp     .Li_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
