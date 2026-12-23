/* call-id: 187383 */
        .text
        .globl  spark_flattening
        .type   spark_flattening,@function

/*
 * Computes, for each j, a value based on pressures/x-velocities around j,
 * using base register (operand \base is a full memory operand like
 * -24(%rax)) and stores the scalar double result into xmm register \dst.
 *
 * Scratch registers used: xmm12, xmm13, xmm14, xmm15 (clobbered).
 */
        .macro CALC pjm2, pjm1, pj, pjp1, pjp2, gj, vxjm1, vxjp1, dst
        movsd   \pjp1, %xmm13
        subsd   \pjm1, %xmm13           /* xmm13 = p[j+1] - p[j-1] */
        andpd   ABSMASK(%rip), %xmm13   /* xmm13 = d = |p[j+1]-p[j-1]| */

        movsd   \pjp2, %xmm14
        subsd   \pjm2, %xmm14
        andpd   ABSMASK(%rip), %xmm14   /* xmm14 = |p[j+2]-p[j-2]| */
        movsd   EPS(%rip), %xmm12
        maxsd   %xmm12, %xmm14          /* xmm14 = denom (clamped to >=eps) */

        movapd  %xmm13, %xmm12
        divsd   %xmm14, %xmm12          /* xmm12 = beta = d/denom */

        movsd   C085(%rip), %xmm15
        subsd   %xmm12, %xmm15          /* 0.85 - beta */
        movsd   C010(%rip), %xmm12
        divsd   %xmm12, %xmm15
        movsd   CZERO(%rip), %xmm12
        maxsd   %xmm12, %xmm15
        movsd   CONE(%rip), %xmm12
        minsd   %xmm12, %xmm15          /* xmm15 = val1, clamped [0,1] */

        movsd   \gj, %xmm12
        mulsd   \pj, %xmm12             /* gamma[j]*p[j] */
        divsd   %xmm12, %xmm13          /* xmm13 = z = d/(gamma[j]*p[j]) */

        movsd   C075(%rip), %xmm14
        subsd   %xmm13, %xmm14          /* 0.75 - z */
        movsd   C050(%rip), %xmm12
        divsd   %xmm12, %xmm14
        movsd   CONE(%rip), %xmm12
        minsd   %xmm12, %xmm14          /* xmm14 = val2, capped at 1 */

        maxsd   %xmm14, %xmm15          /* xmm15 = value_branch = max(val1,val2) */

        movsd   \vxjp1, %xmm12
        movsd   \vxjm1, %xmm13
        movapd  %xmm12, %xmm14
        cmpltsd %xmm13, %xmm14          /* xmm14 = (vx[j+1] < vx[j-1]) ? -1 : 0 */

        movapd  %xmm14, %xmm12
        andpd   %xmm15, %xmm14          /* mask & value_branch */
        movsd   CONE(%rip), %xmm13
        andnpd  %xmm13, %xmm12          /* (~mask) & 1.0 */
        orpd    %xmm12, %xmm14          /* select result */
        movapd  %xmm14, \dst
        .endm

spark_flattening:
        /* rdi = n, rsi = q, rdx = flat */
        movq    %rdi, %rcx
        leaq    168(%rsi), %rax         /* rax = &q[cell 0] = q + 7*3*8 */

.Lloop:
        testq   %rcx, %rcx
        jz      .Ldone

        /* V1: j = i-1 */
        CALC -136(%rax), -80(%rax), -24(%rax), 32(%rax), 88(%rax), \
             -16(%rax), -104(%rax), 8(%rax), %xmm9

        /* V2: j = i */
        CALC -80(%rax), -24(%rax), 32(%rax), 88(%rax), 144(%rax), \
             40(%rax), -48(%rax), 64(%rax), %xmm10

        /* V3: j = i+1 */
        CALC -24(%rax), 32(%rax), 88(%rax), 144(%rax), 200(%rax), \
             96(%rax), 8(%rax), 120(%rax), %xmm11

        minsd   %xmm10, %xmm9
        minsd   %xmm11, %xmm9
        movsd   %xmm9, (%rdx)

        addq    $56, %rax
        addq    $8, %rdx
        decq    %rcx
        jmp     .Lloop

.Ldone:
        ret

        .size   spark_flattening, . - spark_flattening

        .section .rodata
        .align 16
ABSMASK:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .align 8
EPS:    .double 1e-99
C085:   .double 0.85
C075:   .double 0.75
C010:   .double 0.10
C050:   .double 0.50
CZERO:  .double 0.0
CONE:   .double 1.0
