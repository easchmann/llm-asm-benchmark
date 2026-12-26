.section .text
.globl mvt
.type mvt, @function
mvt:
    /* rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A */
    mov     rax, rdi                /* rax = n */
    and     rax, -4                 /* rax = n & -4 (vector loop bound) */
    xor     r10, r10                /* r10 = row index i = 0 */

.Louter:
    cmp     r10, rdi                /* if (i >= n) exit */
    jge     .Lend

    vxorpd  ymm2, ymm2, ymm2        /* ymm2 = 0 (dot product accumulator) */
    vbroadcastsd ymm3, QWORD PTR [r8 + r10*8]  /* ymm3 = y_2[i] broadcast */

    xor     r11, r11                /* r11 = column index j = 0 */

.Lvec_loop:
    cmp     r11, rax                /* if (j >= n&-4) break */
    jge     .Lscalar_prep

    /* Load A[i][j..j+3] */
    vmovupd ymm4, YMMWORD PTR [r9 + r11*8]
    /* Load y_1[j..j+3] */
    vmovupd ymm5, YMMWORD PTR [rcx + r11*8]

    /* ymm2 += A * y_1 */
    vmulpd  ymm4, ymm4, ymm5
    vaddpd  ymm2, ymm2, ymm4

    /* x2[j..j+3] += A * y_2[i] */
    vmovupd ymm4, YMMWORD PTR [r9 + r11*8]   /* reload A */
    vmulpd  ymm4, ymm4, ymm3                 /* A * y_2[i] */
    vaddpd  ymm4, ymm4, YMMWORD PTR [rdx + r11*8] /* + x2 */
    vmovupd YMMWORD PTR [rdx + r11*8], ymm4  /* store x2 */

    add     r11, 4
    jmp     .Lvec_loop

.Lscalar_prep:
    /* Reduce ymm2 (4 lanes) to scalar in xmm2 */
    vextractf128 xmm4, ymm2, 1
    vaddpd  xmm2, xmm2, xmm4
    vhaddpd xmm2, xmm2, xmm2        /* xmm2[0] = sum of 4 products */

    /* Extract scalar y_2[i] from ymm3 for scalar loop */
    vextractf128 xmm3, ymm3, 0      /* xmm3 = y_2[i] */

.Lscalar_loop:
    cmp     r11, rdi                /* if (j >= n) break */
    jge     .Lrow_done

    /* sum += A[i][j] * y_1[j] */
    vmovsd  xmm4, QWORD PTR [r9 + r11*8]
    vmovsd  xmm5, QWORD PTR [rcx + r11*8]
    vmulsd  xmm4, xmm4, xmm5
    vaddsd  xmm2, xmm2, xmm4

    /* x2[j] += A[i][j] * y_2[i] */
    vmovsd  xmm4, QWORD PTR [r9 + r11*8]
    vmulsd  xmm4, xmm4, xmm3
    vaddsd  xmm4, xmm4, QWORD PTR [rdx + r11*8]
    vmovsd  QWORD PTR [rdx + r11*8], xmm4

    add     r11, 1
    jmp     .Lscalar_loop

.Lrow_done:
    /* x1[i] += sum */
    vaddsd  xmm2, xmm2, QWORD PTR [rsi + r10*8]
    vmovsd  QWORD PTR [rsi + r10*8], xmm2

    /* Advance to next row: r9 += n * 8 */
    lea     r9, [r9 + rdi*8]
    inc     r10
    jmp     .Louter

.Lend:
    vzeroupper
    ret

.size mvt, .-mvt
