/* spark_weno :  WENO5 face reconstruction, x86-64 (System V ABI, AVX)
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp);
 *
 * Registers on entry:
 *   %rdi = n, %rsi = q, %rdx = flat, %rcx = qm, %r8 = qp,
 *   %xmm0 = smalldens, %xmm1 = smallpres.
 *
 * Four neighbouring variables are processed together in a ymm register.
 * Every cell is handled in two overlapping windows: variables 0..3 and
 * variables 3..6.  Both windows always read and write exactly 4 in bounds
 * doubles, and variable 3 is written twice with identical bits, so no
 * masked load/store is required.
 *
 * Unaligned vector moves are used throughout; no external calls; AVX only.
 */

    .text

/* One window (4 consecutive variables) for one cell.
   \QB : pointer to the first record of the 5 wide stencil (q window)
   \QM : qm window base
   \QP : qp window base
   \FM : address of the floor mask for this window
*/
    .macro WENOBODY QB, QM, QP, FM

    /* s0..s4 : the five stencilled values of the four variables */
    vmovupd   0(\QB), %ymm0
    vmovupd  56(\QB), %ymm1
    vmovupd 112(\QB), %ymm2
    vmovupd 168(\QB), %ymm3
    vmovupd 224(\QB), %ymm4

    /* b1 = 13/12 (s0-2 s1+s2)^2 + 1/4 (s0-4 s1+3 s2)^2 */
    vaddpd %ymm1, %ymm1, %ymm5
    vaddpd %ymm0, %ymm2, %ymm6
    vsubpd %ymm5, %ymm6, %ymm6
    vsubpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm7, %ymm7, %ymm7
    vaddpd %ymm6, %ymm7, %ymm7
    vmulpd %ymm6, %ymm6, %ymm6
    vmulpd %ymm7, %ymm7, %ymm7
    vmulpd K1312(%rip), %ymm6, %ymm8
    vmulpd K025(%rip), %ymm7, %ymm7
    vaddpd %ymm7, %ymm8, %ymm8

    /* b2 = 13/12 (s1-2 s2+s3)^2 + 1/4 (s1-s3)^2 */
    vaddpd %ymm2, %ymm2, %ymm5
    vaddpd %ymm1, %ymm3, %ymm6
    vsubpd %ymm5, %ymm6, %ymm6
    vsubpd %ymm3, %ymm1, %ymm7
    vmulpd %ymm6, %ymm6, %ymm6
    vmulpd %ymm7, %ymm7, %ymm7
    vmulpd K1312(%rip), %ymm6, %ymm9
    vmulpd K025(%rip), %ymm7, %ymm7
    vaddpd %ymm7, %ymm9, %ymm9

    /* b3 = 13/12 (s2-2 s3+s4)^2 + 1/4 (3 s2-4 s3+s4)^2 */
    vaddpd %ymm3, %ymm3, %ymm5
    vaddpd %ymm2, %ymm4, %ymm6
    vsubpd %ymm5, %ymm6, %ymm6
    vsubpd %ymm3, %ymm2, %ymm7
    vaddpd %ymm7, %ymm7, %ymm7
    vaddpd %ymm6, %ymm7, %ymm7
    vmulpd %ymm6, %ymm6, %ymm6
    vmulpd %ymm7, %ymm7, %ymm7
    vmulpd K1312(%rip), %ymm6, %ymm10
    vmulpd K025(%rip), %ymm7, %ymm7
    vaddpd %ymm7, %ymm10, %ymm10

    /* tau = |b1 - b3| */
    vsubpd %ymm10, %ymm8, %ymm11
    vandpd KABS(%rip), %ymm11, %ymm11

    /* c_k = 1 + tau / (b_k + 1e-36) */
    vaddpd KTINY(%rip), %ymm8, %ymm5
    vaddpd KTINY(%rip), %ymm9, %ymm6
    vaddpd KTINY(%rip), %ymm10, %ymm7
    vdivpd %ymm5, %ymm11, %ymm8
    vdivpd %ymm6, %ymm11, %ymm9
    vdivpd %ymm7, %ymm11, %ymm10
    vaddpd KONE(%rip), %ymm8, %ymm8
    vaddpd KONE(%rip), %ymm9, %ymm9
    vaddpd KONE(%rip), %ymm10, %ymm10

    /* unnormalised weight sums */
    vmulpd K01(%rip), %ymm8, %ymm13
    vmulpd K06(%rip), %ymm9, %ymm5
    vaddpd %ymm5, %ymm13, %ymm13
    vmulpd K03(%rip), %ymm10, %ymm5
    vaddpd %ymm5, %ymm13, %ymm13

    vmulpd K03(%rip), %ymm8, %ymm5
    vmulpd K06(%rip), %ymm9, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmulpd K01(%rip), %ymm10, %ymm6
    vaddpd %ymm6, %ymm5, %ymm11

    /* right face numerator: d = 0.1 0.6 0.3 */
    vmulpd K2(%rip), %ymm0, %ymm5
    vmulpd K7(%rip), %ymm1, %ymm6
    vsubpd %ymm6, %ymm5, %ymm5
    vmulpd K11(%rip), %ymm2, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmulpd K01(%rip), %ymm8, %ymm6
    vmulpd %ymm5, %ymm6, %ymm14

    vmulpd K5(%rip), %ymm2, %ymm5
    vsubpd %ymm1, %ymm5, %ymm5
    vmulpd K2(%rip), %ymm3, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmulpd K06(%rip), %ymm9, %ymm6
    vmulpd %ymm5, %ymm6, %ymm6
    vaddpd %ymm6, %ymm14, %ymm14

    vmulpd K2(%rip), %ymm2, %ymm5
    vmulpd K5(%rip), %ymm3, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vsubpd %ymm4, %ymm5, %ymm5
    vmulpd K03(%rip), %ymm10, %ymm6
    vmulpd %ymm5, %ymm6, %ymm6
    vaddpd %ymm6, %ymm14, %ymm14

    vmulpd KSIXTH(%rip), %ymm14, %ymm14
    vdivpd %ymm13, %ymm14, %ymm14

    /* left face numerator: d = 0.3 0.6 0.1 */
    vmulpd K5(%rip), %ymm1, %ymm5
    vsubpd %ymm0, %ymm5, %ymm5
    vmulpd K2(%rip), %ymm2, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmulpd K03(%rip), %ymm8, %ymm6
    vmulpd %ymm5, %ymm6, %ymm15

    vmulpd K2(%rip), %ymm1, %ymm5
    vmulpd K5(%rip), %ymm2, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vsubpd %ymm3, %ymm5, %ymm5
    vmulpd K06(%rip), %ymm9, %ymm6
    vmulpd %ymm5, %ymm6, %ymm6
    vaddpd %ymm6, %ymm15, %ymm15

    vmulpd K11(%rip), %ymm2, %ymm5
    vmulpd K7(%rip), %ymm3, %ymm6
    vsubpd %ymm6, %ymm5, %ymm5
    vmulpd K2(%rip), %ymm4, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmulpd K01(%rip), %ymm10, %ymm6
    vmulpd %ymm5, %ymm6, %ymm6
    vaddpd %ymm6, %ymm15, %ymm15

    vmulpd KSIXTH(%rip), %ymm15, %ymm15
    vdivpd %ymm11, %ymm15, %ymm15

    /* blend with the cell value using flatness */
    vmulpd %ymm12, %ymm14, %ymm14
    vmulpd %ymm12, %ymm15, %ymm15
    vsubpd %ymm12, KONE(%rip), %ymm5
    vmulpd %ymm5, %ymm2, %ymm6
    vaddpd %ymm6, %ymm14, %ymm14
    vaddpd %ymm6, %ymm15, %ymm15

    /* fall back to the cell value if not monotone */
    vsubpd %ymm2, %ymm14, %ymm5
    vsubpd %ymm15, %ymm2, %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vcmppd $2, KZERO(%rip), %ymm5, %ymm7
    vblendvpd %ymm7, %ymm2, %ymm14, %ymm14
    vblendvpd %ymm7, %ymm2, %ymm15, %ymm15

    /* floor */
    vmaxpd \FM, %ymm14, %ymm14
    vmaxpd \FM, %ymm15, %ymm15

    /* store: ymm14 = right face (qp), ymm15 = left face (qm) */
    vmovupd %ymm14, 0(\QP)
    vmovupd %ymm15, 0(\QM)

    .endm

    .p2align 4
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    testq %rdi, %rdi
    jle .Lexit

    subq $64, %rsp

    /* build the two lane masks used for the floors
       mask A = (smalldens, -inf, -inf, -inf)   for variables 0..3
       mask B = (-inf, smallpres, -inf, -inf)   for variables 3..6 */
    vmovdqu KMINF(%rip), %ymm11
    vmovdqu %ymm11, (%rsp)
    vmovdqu %ymm11, 32(%rsp)
    vmovsd %xmm0, (%rsp)
    vmovsd %xmm1, 40(%rsp)

.Lloop:
    vbroadcastsd (%rdx), %ymm12

    /* window variables 0 .. 3 */
    WENOBODY %rsi, %rcx, %r8, 0(%rsp)

    addq $24, %rsi
    addq $24, %rcx
    addq $24, %r8

    /* window variables 3 .. 6 */
    WENOBODY %rsi, %rcx, %r8, 32(%rsp)

    addq $32, %rsi
    addq $32, %rcx
    addq $32, %r8
    addq $8, %rdx

    decq %rdi
    jnz .Lloop

    addq $64, %rsp

.Lexit:
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .p2align 5
K2:     .double 2.0, 2.0, 2.0, 2.0
K5:     .double 5.0, 5.0, 5.0, 5.0
K7:     .double 7.0, 7.0, 7.0, 7.0
K11:    .double 11.0, 11.0, 11.0, 11.0
K01:    .double 0.1, 0.1, 0.1, 0.1
K03:    .double 0.3, 0.3, 0.3, 0.3
K06:    .double 0.6, 0.6, 0.6, 0.6
K1312:  .double 1.0833333333333333, 1.0833333333333333
        .double 1.0833333333333333, 1.0833333333333333
K025:   .double 0.25, 0.25, 0.25, 0.25
KTINY:  .double 1.0e-36, 1.0e-36, 1.0e-36, 1.0e-36
KONE:   .double 1.0, 1.0, 1.0, 1.0
KSIXTH: .double 0.16666666666666666, 0.16666666666666666
        .double 0.16666666666666666, 0.16666666666666666
KZERO:  .double 0.0, 0.0, 0.0, 0.0
KABS:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff
KMINF:  .quad 0xfff0000000000000, 0xfff0000000000000
        .quad 0xfff0000000000000, 0xfff0000000000000

    .section .note.GNU-stack,"",@progbits
