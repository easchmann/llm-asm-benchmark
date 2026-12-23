/* mvt.S - x86-64 AVX2 implementation of the mvt kernel */
.code64
.text
.globl mvt
.type mvt, @function

mvt:
    /* Arguments (System V AMD64 ABI):
       %rdi = n
       %rsi = x1
       %rdx = x2
       %rcx = y_1
       %r8  = y_2
       %r9  = A (row-major, n x n)
       All registers are caller-saved. */

    movq    %rdi, %rax                /* %rax = n */
    andq    $-4, %rax                 /* %rax = n & -4  (vector loop limit) */
    xorq    %r10, %r10                /* %r10 = i = 0 */

.row_loop:
    cmpq    %rdi, %r10                /* if i >= n, done */
    jge     .done

    vxorpd  %ymm2, %ymm2, %ymm2       /* clear accumulator for x1[i] */

    /* Broadcast y_2[i] into %ymm3 */
    movsd   (%r8, %r10, 8), %xmm3     /* load y_2[i] (legacy SSE2 avoids vmovsd issue) */
    vbroadcastsd %xmm3, %ymm3         /* %ymm3 = [y_2[i], y_2[i], y_2[i], y_2[i]] */

    xorq    %r11, %r11                /* %r11 = j = 0 */

.vec_loop:
    cmpq    %rax, %r11                /* if j >= vector_limit, exit vector loop */
    jge     .reduce_vec

    /* Load A[i][j..j+3] */
    vmovupd (%r9, %r11, 8), %ymm4
    /* Load y_1[j..j+3] */
    vmovupd (%rcx, %r11, 8), %ymm5

    /* x1 accumulation: %ymm2 += A * y_1 */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm2

    /* x2 update: x2[j..j+3] += A * y_2[i] */
    vmulpd  %ymm4, %ymm3, %ymm4       /* %ymm4 = A * y_2[i] */
    vmovupd (%rdx, %r11, 8), %ymm5    /* load x2 segment */
    vaddpd  %ymm5, %ymm4, %ymm5
    vmovupd %ymm5, (%rdx, %r11, 8)    /* store back */

    addq    $4, %r11                  /* j += 4 */
    jmp     .vec_loop

.reduce_vec:
    /* Horizontal sum of %ymm2 (4 doubles) into %xmm0 */
    movapd  %xmm2, %xmm1              /* low 128 bits (legacy) */
    vextractf128 $1, %ymm2, %xmm2     /* high 128 bits */
    vaddpd  %xmm1, %xmm2, %xmm1       /* pairwise add */
    vhaddpd %xmm1, %xmm1, %xmm1       /* sum the two lanes */
    movsd   %xmm1, %xmm0              /* %xmm0 = scalar sum (legacy) */

.scalar_loop:
    cmpq    %rdi, %r11                /* if j >= n, exit scalar loop */
    jge     .store_x1

    /* Scalar iteration for column j = %r11 */
    movsd   (%r9, %r11, 8), %xmm4     /* A[i][j] */

    /* x1 accumulation */
    mulsd   (%rcx, %r11, 8), %xmm4    /* A[i][j] * y_1[j] */
    addsd   %xmm4, %xmm0              /* add to scalar accumulator */

    /* x2 update */
    movsd   (%r9, %r11, 8), %xmm4     /* reload A[i][j] */
    mulsd   %xmm3, %xmm4              /* A[i][j] * y_2[i] (low 64 bits of %xmm3) */
    addsd   (%rdx, %r11, 8), %xmm4    /* add to x2[j] */
    movsd   %xmm4, (%rdx, %r11, 8)    /* store back */

    incq    %r11                      /* j++ */
    jmp     .scalar_loop

.store_x1:
    /* Add accumulated sum to x1[i] */
    addsd   (%rsi, %r10, 8), %xmm0
    movsd   %xmm0, (%rsi, %r10, 8)

    /* Advance to next row: %r9 += 8*n */
    leaq    (%r9, %rdi, 8), %r9
    incq    %r10                      /* i++ */
    jmp     .row_loop

.done:
    vzeroupper
    ret

.size mvt, .-mvt
