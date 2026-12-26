.section .text
.globl mvt
.type mvt, @function
mvt:
    /* rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A */
    movq    %rdi, %rax                /* rax = n */
    andq    $-4, %rax                 /* rax = n & -4 (vector loop bound) */
    xorq    %r10, %r10                /* r10 = row index i = 0 */

.Louter:
    cmpq    %rdi, %r10                /* if (i >= n) exit */
    jge     .Lend

    vxorpd  %ymm2, %ymm2, %ymm2       /* ymm2 = 0 (dot product accumulator) */
    vbroadcastsd 8(%r8, %r10, 8), %ymm3  /* ymm3 = y_2[i] broadcast */

    xorq    %r11, %r11                /* r11 = column index j = 0 */

.Lvec_loop:
    cmpq    %rax, %r11                /* if (j >= n&-4) break */
    jge     .Lscalar_prep

    /* Load A[i][j..j+3] */
    vmovupd 8(%r9, %r11, 8), %ymm4
    /* Load y_1[j..j+3] */
    vmovupd 8(%rcx, %r11, 8), %ymm5

    /* ymm2 += A * y_1 */
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    /* x2[j..j+3] += A * y_2[i] */
    vmovupd 8(%r9, %r11, 8), %ymm4    /* reload A */
    vmulpd  %ymm3, %ymm4, %ymm4       /* A * y_2[i] */
    vaddpd  8(%rdx, %r11, 8), %ymm4, %ymm4 /* + x2 */
    vmovupd %ymm4, 8(%rdx, %r11, 8)   /* store x2 */

    addq    $4, %r11
    jmp     .Lvec_loop

.Lscalar_prep:
    /* Reduce ymm2 (4 lanes) to scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2       /* xmm2[0] = sum of 4 products */

    /* Extract scalar y_2[i] from ymm3 for scalar loop */
    vextractf128 $0, %ymm3, %xmm3     /* xmm3 = y_2[i] */

.Lscalar_loop:
    cmpq    %rdi, %r11                /* if (j >= n) break */
    jge     .Lrow_done

    /* sum += A[i][j] * y_1[j] */
    vmovsd  8(%r9, %r11, 8), %xmm4
    vmovsd  8(%rcx, %r11, 8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    /* x2[j] += A[i][j] * y_2[i] */
    vmovsd  8(%r9, %r11, 8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  8(%rdx, %r11, 8), %xmm4, %xmm4
    vmovsd  %xmm4, 8(%rdx, %r11, 8)

    addq    $1, %r11
    jmp     .Lscalar_loop

.Lrow_done:
    /* x1[i] += sum */
    vaddsd  8(%rsi, %r10, 8), %xmm2, %xmm2
    vmovsd  %xmm2, 8(%rsi, %r10, 8)

    /* Advance to next row: r9 += n * 8 */
    leaq    8(%r9, %rdi, 8), %r9
    incq    %r10
    jmp     .Louter

.Lend:
    vzeroupper
    ret

.size mvt, .-mvt
