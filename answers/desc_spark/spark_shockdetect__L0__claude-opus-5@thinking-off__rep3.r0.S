    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function

/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   rdi = n, rsi = q (cell -1 base), xmm0 = tiny, rdx = shock
 * Cell offsets: 0 DENS, 8 VELX, 16 VELY, 24 VELZ, 32 PRES, 40 GAMC, 48 RHOE
 * Cell stride = 56 bytes.
 */
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    vmovsd  .LC_half(%rip), %xmm1
    vmovsd  .LC_tenth(%rip), %xmm2

    /* prime window: cell -1 at rsi+0, cell 0 at rsi+56 */
    vmovsd  32(%rsi), %xmm3
    vmovsd  40(%rsi), %xmm9
    vmulsd  %xmm3, %xmm9, %xmm9
    vmovsd  0(%rsi), %xmm10
    vmaxsd  %xmm0, %xmm10, %xmm10
    vdivsd  %xmm10, %xmm9, %xmm9
    vsqrtsd %xmm9, %xmm9, %xmm6

    vmovsd  88(%rsi), %xmm4
    vmovsd  96(%rsi), %xmm9
    vmulsd  %xmm4, %xmm9, %xmm9
    vmovsd  56(%rsi), %xmm10
    vmaxsd  %xmm0, %xmm10, %xmm10
    vdivsd  %xmm10, %xmm9, %xmm9
    vsqrtsd %xmm9, %xmm9, %xmm7

    movq    %rdi, %rcx

    .p2align 4
.Lloop:
    /* cell i+1 : base = rsi + 112 */
    vmovsd  144(%rsi), %xmm5
    vmovsd  152(%rsi), %xmm9
    vmulsd  %xmm5, %xmm9, %xmm9
    vmovsd  112(%rsi), %xmm10
    vmaxsd  %xmm0, %xmm10, %xmm10
    vdivsd  %xmm10, %xmm9, %xmm9
    vsqrtsd %xmm9, %xmm9, %xmm8

    /* minima over the 3-cell window */
    vminsd  %xmm3, %xmm4, %xmm11
    vminsd  %xmm11, %xmm5, %xmm11
    vminsd  %xmm6, %xmm7, %xmm12
    vminsd  %xmm12, %xmm8, %xmm12

    /* gradp = |0.5*(pres[i+1] - pres[i-1])| */
    vsubsd  %xmm3, %xmm5, %xmm9
    vmulsd  %xmm1, %xmm9, %xmm9
    vandpd  .LC_absmask(%rip), %xmm9, %xmm9

    /* divv = 0.5*(velx[i+1] - velx[i-1]) */
    vmovsd  120(%rsi), %xmm10
    vsubsd  8(%rsi), %xmm10, %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10

    /* gradp >= 0.5*minp */
    vmulsd  %xmm1, %xmm11, %xmm11
    vcmpnltsd %xmm11, %xmm9, %xmm9

    /* -(0.1*minc) >= divv */
    vmulsd  %xmm2, %xmm12, %xmm12
    vxorpd  .LC_signmask(%rip), %xmm12, %xmm12
    vcmpnltsd %xmm10, %xmm12, %xmm12

    vandpd  %xmm12, %xmm9, %xmm9
    vmovq   %xmm9, %rax
    andl    $1, %eax
    movq    %rax, (%rdx)

    /* slide window */
    vmovapd %xmm4, %xmm3
    vmovapd %xmm5, %xmm4
    vmovapd %xmm7, %xmm6
    vmovapd %xmm8, %xmm7

    addq    $56, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Lloop

.Ldone:
    ret

    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .p2align 4
.LC_absmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LC_signmask:
    .quad   0x8000000000000000
    .quad   0x8000000000000000
    .p2align 3
.LC_half:
    .double 0.5
.LC_tenth:
    .double 0.1

    .section .note.GNU-stack,"",@progbits
