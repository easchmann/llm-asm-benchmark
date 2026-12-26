/*
 * void ni_flattening(long n, const double *q, double *flat);
 *
 * q[] holds, for every cell i = -2 .. n+1, the 7 doubles
 *     DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE   (indices 0..6)
 * stored consecutively, i.e. Q(i, v) == q[7 * (i + 2) + v].
 * flat[i] is produced for i = 0 .. n-1.
 *
 * System V AMD64:  n -> %rdi,  q -> %rsi,  flat -> %rdx.
 * SSE2 only, no calls, no stack frame.
 *
 * Walking pointer r8 points at q[7*i] for the current cell i, so the
 * byte displacements of the needed quantities are constant:
 *
 *   Q(i-2,PRES) =  32    Q(i-1,PRES) =  88    Q(i  ,PRES) = 144
 *   Q(i+1,PRES) = 200    Q(i+2,PRES) = 256    Q(i  ,GAMC) = 152
 *   Q(i  ,VELX) = 120    Q(i+1,VELX) = 176
 */

        .section .rodata
        .align 16
.LC_abs:                        /* mask that clears the sign bit of a double */
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .LC_1e99:       .double 1e-99
        .LC_085:        .double 0.85
        .LC_010:        .double 0.10
        .LC_075:        .double 0.75
        .LC_050:        .double 0.50
        .LC_one:        .double 1.0
        .LC_zero:       .double 0.0

        .text
        .p2align 4
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        testq   %rdi, %rdi
        jle     .Lret                   /* n <= 0 -> nothing to do          */

        movq    %rsi, %r8               /* r8 = &q[7*i]  (i = 0)            */
        movq    %rdi, %rcx              /* rcx = remaining iterations       */
        movapd  .LC_abs(%rip), %xmm15   /* xmm15 = |x| mask                 */

.Lloop:
        # dp = Q(i+1,PRES) - Q(i-1,PRES)
        movsd   200(%r8), %xmm0
        subsd    88(%r8), %xmm0
        # dp2 = Q(i+2,PRES) - Q(i-2,PRES)
        movsd   256(%r8), %xmm1
        subsd    32(%r8), %xmm1

        andpd   %xmm15, %xmm0           # dp  = |dp|
        andpd   %xmm15, %xmm1           # dp2 = |dp2|

        # z = dp / (Q(i,GAMC) * Q(i,PRES))
        movsd   152(%r8), %xmm3
        mulsd   144(%r8), %xmm3
        movapd  %xmm0, %xmm2            # save |dp| for b
        divsd   %xmm3, %xmm0            # xmm0 = z

        # b = dp / (dp2 > 1e-99 ? dp2 : 1e-99)
        maxsd   .LC_1e99(%rip), %xmm1   # exact same select as the C code
        divsd   %xmm1, %xmm2            # xmm2 = b

        # a = clamp((0.85 - b) / 0.10, 0.0, 1.0)
        movsd   .LC_085(%rip), %xmm4
        subsd   %xmm2, %xmm4
        divsd   .LC_010(%rip), %xmm4    # a = (0.85 - b)/0.10
        minsd   .LC_one(%rip), %xmm4    # a = (a < 1.0) ? a : 1.0
        maxsd   .LC_zero(%rip), %xmm4   # a = (a > 0.0) ? a : 0.0

        # f = 1.0; if (Q(i+1,VELX) < Q(i,VELX)) f = max(a, fz)
        movsd   .LC_one(%rip), %xmm6
        movsd   176(%r8), %xmm5
        ucomisd 120(%r8), %xmm5         # Q(i+1,VELX) ? Q(i,VELX)
        jp      .Lstore                 # unordered  -> condition false
        jae     .Lstore                 # not below  -> condition false

        movsd   .LC_075(%rip), %xmm5
        subsd   %xmm0, %xmm5
        divsd   .LC_050(%rip), %xmm5    # fz = (0.75 - z)/0.50
        minsd   .LC_one(%rip), %xmm5
        maxsd   .LC_zero(%rip), %xmm5   # fz in [0, 1]
        maxsd   %xmm4, %xmm5            # f = (a > fz) ? a : fz
        movapd  %xmm5, %xmm6

.Lstore:
        minsd   .LC_one(%rip), %xmm6    # flat[i] = (f < 1.0) ? f : 1.0
        movsd   %xmm6, (%rdx)

        prefetcht0 336(%r8)             # look a few cells ahead (never faults)

        addq    $56, %r8                # next cell in q
        addq    $8, %rdx                # next slot in flat
        decq    %rcx
        jnz     .Lloop

.Lret:
        ret

        .size   ni_flattening, .-ni_flattening

        .section .note.GNU-stack,"",@progbits
