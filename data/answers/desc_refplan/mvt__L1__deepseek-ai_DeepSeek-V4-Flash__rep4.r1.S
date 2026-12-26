/* mvt: 
   void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
   Computes:
     x1[i] += sum_j A[i][j] * y_1[j]
     x2[i] += sum_j A[j][i] * y_2[j]
*/

    .text
    .globl mvt
    .type mvt, @function

mvt:
    /* System V: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A */

    /* Compute vector count: n & -4 */
    movq    %rdi, %rax
    andq    $-4, %rax           /* rax = floor(n/4)*4 */

    /* Outer loop over rows i = 0..n-1 */
    xorl    %r10d, %r10d        /* i = 0 */
    /* r9 already holds A, keep as row pointer */

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    /* Clear accumulation register for x1 dot product */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* Broadcast y_2[i] into ymm3 */
    vbroadcastsd (%r8, %r10, 8), %ymm3

    /* Vector loop j = 0 .. rax-1 step 4 */
    xorl    %r11d, %r11d        /* j = 0 */
    cmpq    %rax, %r11
    jge     .Lscalar_start

.Lvector_loop:
    /* Load A[i][j..j+3] into ymm4 */
    vmovupd (%r9, %r11, 8), %ymm4

    /* ymm2 += A * y_1[j..j+3] */
    vmovupd (%rcx, %r11, 8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    /* x2[j..j+3] += A * y_2[i] (broadcast in ymm3) */
    vmulpd  %ymm3, %ymm4, %ymm5   /* A * bcast(y_2[i]) */
    vmovupd (%rdx, %r11, 8), %ymm4 /* load x2[j..j+3] */
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx, %r11, 8)

    addq    $4, %r11
    cmpq    %rax, %r11
    jl      .Lvector_loop

.Lscalar_start:
    /* Reduce ymm2 to scalar sum */
    vperm2f128 $1, %ymm2, %ymm2, %ymm4  /* high 128 -> low 128 */
    vaddpd  %ymm4, %ymm2, %ymm2         /* sum of both 128-bit halves */
    vhaddpd %ymm2, %ymm2, %ymm2         /* sum the two doubles in low 128 */
    /* Now ymm2[0] contains the total sum, extract to xmm2 */
    vextractf128 $0, %ymm2, %xmm2       /* get low 128 bits, xmm2[0] has sum */

.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lupdate_x1

    /* Scalar: sum += A[i][j] * y_1[j] ; x2[j] += A[i][j] * y_2[i] */
    movsd   (%r9, %r11, 8), %xmm4       /* a = A[i][j] */
    mulsd   (%rcx, %r11, 8), %xmm4      /* * y_1[j] */
    addsd   %xmm4, %xmm2                /* sum */

    movsd   (%r9, %r11, 8), %xmm4       /* reload a */
    mulsd   %xmm3, %xmm4                /* * y_2[i] (low 64 bits of ymm3) */
    movsd   (%rdx, %r11, 8), %xmm5      /* load x2[j] */
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%rdx, %r11, 8)

    incq    %r11
    jmp     .Lscalar_loop

.Lupdate_x1:
    /* x1[i] += sum */
    movsd   (%rsi, %r10, 8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%rsi, %r10, 8)

    /* Advance row pointer by n*8 */
    leaq    (%r9, %rdi, 8), %r9

    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size mvt, .-mvt
