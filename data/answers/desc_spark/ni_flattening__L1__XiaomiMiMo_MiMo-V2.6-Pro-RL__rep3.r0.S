/*
 * void ni_flattening(long n, const double *q, double *flat);
 *
 * Cell i (0 <= i < n) is stored at q[7*(i+2)+v] with
 *      v = 0 : density, 1 : x-velocity, 2 : y-velocity,
 *          3 : z-velocity, 4 : pressure, 5 : gamma, 6 : internal energy.
 *
 * For a given cell i, all needed values are located at fixed byte offsets
 * from B = &q[7*i + 4]  ( = address of p[i-2] ):
 *
 *     p[i-2] :   0 / 8      u[i]    :  88 / 8 = 11 doubles
 *     p[i-1] :  56 / 8      u[i+1]  : 144 / 8 = 18 doubles
 *     p[i]   : 112 / 8      gamma[i]: 120 / 8 = 15 doubles
 *     p[i+1] : 168 / 8
 *     p[i+2] : 224 / 8
 *
 * Main loop computes 4 cells per iteration using 256 bit vectors; the tail
 * handles the remaining 1..3 cells (and small n) with scalar SSE code.
 *
 * System V ABI: rdi = n, rsi = q, rdx = flat.
 */

        .section .rodata
        .p2align 5
.Lone:  .double 1.0
.Lc85:  .double 0.85
.Lc10:  .double 0.10
.Lc75:  .double 0.75
.Lc50:  .double 0.50
.Leps:  .double 1e-99
.Labs:  .quad   0x7fffffffffffffff

        .text
        .p2align 4
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        /* rdi = n, rsi = q, rdx = flat */

        /* constants (their low lanes are reused by the scalar tail) */
        vbroadcastsd  .Lone(%rip),  %ymm8       /* 1.0    */
        vbroadcastsd  .Lc85(%rip),  %ymm9       /* 0.85   */
        vbroadcastsd  .Lc10(%rip),  %ymm10      /* 0.10   */
        vbroadcastsd  .Lc75(%rip),  %ymm11      /* 0.75   */
        vbroadcastsd  .Lc50(%rip),  %ymm12      /* 0.50   */
        vbroadcastsd  .Leps(%rip),  %ymm13      /* 1e-99  */
        vbroadcastsd  .Labs(%rip),  %ymm14      /* abs mask */
        vxorpd        %ymm15, %ymm15, %ymm15    /* zero   */

        /* B = &q[4] : addresses p[i-2] of the current cell i */
        leaq          32(%rsi), %rsi

        movq          %rdi, %r8
        cmpq          $4, %r8
        jl            .Ltail

        .p2align 4
.Lvec:
        /*
         * ymm15 is scratch for assembling 4-lane vectors from 8 byte loads.
         *   ymm0 = p[i-2..i+1]   ymm1 = p[i-1..i+2]   ymm2 = p[i..i+3]
         *   ymm3 = p[i+1..i+4]   ymm4 = p[i+2..i+5]   ymm5 = u[i..i+3]
         *   ymm6 = u[i+1..i+4]   ymm7 = gamma[i..i+3]
         */
        vmovsd        0(%rsi),   %xmm0
        vmovhpd       56(%rsi),  %xmm0,   %xmm0
        vmovsd        112(%rsi), %xmm15
        vmovhpd       168(%rsi), %xmm15,  %xmm15
        vinsertf128   $1, %xmm15, %ymm0, %ymm0

        vmovsd        56(%rsi),  %xmm1
        vmovhpd       112(%rsi), %xmm1,   %xmm1
        vmovsd        168(%rsi), %xmm15
        vmovhpd       224(%rsi), %xmm15,  %xmm15
        vinsertf128   $1, %xmm15, %ymm1, %ymm1

        vmovsd        112(%rsi), %xmm2
        vmovhpd       168(%rsi), %xmm2,   %xmm2
        vmovsd        224(%rsi), %xmm15
        vmovhpd       280(%rsi), %xmm15,  %xmm15
        vinsertf128   $1, %xmm15, %ymm2, %ymm2

        vmovsd        168(%rsi), %xmm3
        vmovhpd       224(%rsi), %xmm3,   %xmm3
        vmovsd        280(%rsi), %xmm15
        vmovhpd       336(%rsi), %xmm15,  %xmm15
        vinsertf128   $1, %xmm15, %ymm3, %ymm3

        vmovsd        224(%rsi), %xmm4
        vmovhpd       280(%rsi), %xmm4,   %xmm4
        vmovsd        336(%rsi), %xmm15
        vmovhpd       392(%rsi), %xmm15,  %xmm15
        vinsertf128   $1, %xmm15, %ymm4, %ymm4

        vmovsd        88(%rsi),  %xmm5
        vmovhpd       144(%rsi), %xmm5,   %xmm5
        vmovsd        200(%rsi), %xmm15
        vmovhpd       256(%rsi), %xmm15,  %xmm15
        vinsertf128   $1, %xmm15, %ymm5, %ymm5

        vmovsd        144(%rsi), %xmm6
        vmovhpd       200(%rsi), %xmm6,   %xmm6
        vmovsd        256(%rsi), %xmm15
        vmovhpd       312(%rsi), %xmm15,  %xmm15
        vinsertf128   $1, %xmm15, %ymm6, %ymm6

        vmovsd        120(%rsi), %xmm7
        vmovhpd       176(%rsi), %xmm7,   %xmm7
        vmovsd        232(%rsi), %xmm15
        vmovhpd       288(%rsi), %xmm15,  %xmm15
        vinsertf128   $1, %xmm15, %ymm7, %ymm7

        vxorpd        %ymm15, %ymm15, %ymm15        /* zero again */

        /* d1 = |p[i+1] - p[i-1]|            -> ymm3 */
        vsubpd        %ymm1, %ymm3, %ymm3
        vandpd        %ymm14, %ymm3, %ymm3

        /* d2 = |p[i+2] - p[i-2]|            -> ymm4 */
        vsubpd        %ymm0, %ymm4, %ymm4
        vandpd        %ymm14, %ymm4, %ymm4

        /* b = d1 / max(d2, 1e-99)           -> ymm1 */
        vmaxpd        %ymm13, %ymm4, %ymm4
        vdivpd        %ymm4, %ymm3, %ymm1

        /* z = d1 / (gamma * p)              -> ymm7 */
        vmulpd        %ymm2, %ymm7, %ymm2
        vdivpd        %ymm2, %ymm3, %ymm7

        /* a = max(0, min(1, (0.85 - b)/0.10)) -> ymm1 */
        vsubpd        %ymm1, %ymm9, %ymm1
        vdivpd        %ymm10, %ymm1, %ymm1
        vminpd        %ymm8, %ymm1, %ymm1
        vmaxpd        %ymm15, %ymm1, %ymm1

        /* h = max(0, min(1, (0.75 - z)/0.50)) -> ymm7 */
        vsubpd        %ymm7, %ymm11, %ymm7
        vdivpd        %ymm12, %ymm7, %ymm7
        vminpd        %ymm8, %ymm7, %ymm7
        vmaxpd        %ymm15, %ymm7, %ymm7

        /* g = max(a, h)                     -> ymm1 */
        vmaxpd        %ymm7, %ymm1, %ymm1

        /* mask = (u[i+1] < u[i])  (GT_OS, false for NaN) */
        vcmppd        $14, %ymm6, %ymm5, %ymm3

        /* f = cond ? g : 1.0 ; flat = min(1, f) */
        vblendvpd     %ymm3, %ymm1, %ymm8, %ymm2
        vminpd        %ymm8, %ymm2, %ymm2
        vmovupd       %ymm2, (%rdx)

        addq          $224, %rsi            /* + 4 cells * 7 doubles */
        addq          $32, %rdx
        subq          $4, %r8
        cmpq          $4, %r8
        jge           .Lvec

.Ltail:
        testq         %r8, %r8
        jle           .Ldone

        .p2align 4
.Lsc:
        /* single cell version of the same computation */
        vmovsd        0(%rsi),   %xmm0      /* p[i-2]  */
        vmovsd        56(%rsi),  %xmm1      /* p[i-1]  */
        vmovsd        112(%rsi), %xmm2      /* p[i]    */
        vmovsd        168(%rsi), %xmm3      /* p[i+1]  */
        vmovsd        224(%rsi), %xmm4      /* p[i+2]  */
        vmovsd        88(%rsi),  %xmm5      /* u[i]    */
        vmovsd        144(%rsi), %xmm6      /* u[i+1]  */
        vmovsd        120(%rsi), %xmm7      /* gamma[i]*/
        vxorpd        %xmm15, %xmm15, %xmm15

        vsubsd        %xmm1, %xmm3, %xmm3
        vandpd        %xmm14, %xmm3, %xmm3          /* d1 */
        vsubsd        %xmm0, %xmm4, %xmm4
        vandpd        %xmm14, %xmm4, %xmm4          /* d2 */

        vmaxsd        %xmm13, %xmm4, %xmm4
        vdivsd        %xmm4, %xmm3, %xmm1           /* b  */

        vmulsd        %xmm2, %xmm7, %xmm7
        vdivsd        %xmm7, %xmm3, %xmm7           /* z  */

        vsubsd        %xmm1, %xmm9, %xmm1           /* 0.85 - b */
        vdivsd        %xmm10, %xmm1, %xmm1          /* / 0.10   */
        vminsd        %xmm8, %xmm1, %xmm1
        vmaxsd        %xmm15, %xmm1, %xmm1          /* a */

        vsubsd        %xmm7, %xmm11, %xmm7          /* 0.75 - z */
        vdivsd        %xmm12, %xmm7, %xmm7          /* / 0.50   */
        vminsd        %xmm8, %xmm7, %xmm7
        vmaxsd        %xmm15, %xmm7, %xmm7          /* h */

        vmaxsd        %xmm7, %xmm1, %xmm1           /* g = max(a, h) */

        vcmpsd        $14, %xmm6, %xmm5, %xmm3      /* u[i+1] < u[i] ? */
        vblendvpd     %xmm3, %xmm1, %xmm8, %xmm2    /* f */
        vminsd        %xmm8, %xmm2, %xmm2           /* min(1, f) */
        vmovsd        %xmm2, (%rdx)

        addq          $56, %rsi
        addq          $8, %rdx
        decq          %r8
        jnz           .Lsc

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening
