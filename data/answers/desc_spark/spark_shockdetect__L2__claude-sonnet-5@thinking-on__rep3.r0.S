/* spark_shockdetect: shock detector for n cells, SysV x86-64, SSE2 */

        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function

/* CALC basereg, baseoff, pdest, udest, cdest
 * Loads u,p from cell at baseoff(basereg), computes sound speed c
 * into cdest using rho (offset 0), p (offset 32), gamma (offset 40).
 * Uses xmm12, xmm15 as scratch, xmm14 must already hold 'tiny'.
 */
.macro CALC basereg, baseoff, pdest, udest, cdest
        movsd   \baseoff+8(\basereg), \udest
        movsd   \baseoff+32(\basereg), \pdest
        movsd   \baseoff(\basereg), %xmm15
        movsd   \baseoff+40(\basereg), %xmm12
        maxsd   %xmm14, %xmm15
        mulsd   \pdest, %xmm12
        divsd   %xmm15, %xmm12
        sqrtsd  %xmm12, \cdest
.endm

        .section .rodata
        .align 8
.Lhalf_const:
        .double 0.5
.Lnegpt1_const:
        .double -0.1
.Labsmask_const:
        .quad   0x7fffffffffffffff

        .text
spark_shockdetect:
        /* rdi = n, rsi = q, xmm0 = tiny, rdx = shock */

        movapd  %xmm0, %xmm14           /* xmm14 = tiny (kept for whole fn) */

        movsd   .Lhalf_const(%rip), %xmm11
        movsd   .Lnegpt1_const(%rip), %xmm10
        movsd   .Labsmask_const(%rip), %xmm13

        /* prime window: cell -1 -> (p_im1,u_im1,c_im1) = xmm0,xmm1,xmm2 */
        CALC    %rsi, 0, %xmm0, %xmm1, %xmm2
        /* cell 0 -> (p_i,u_i,c_i) = xmm3,xmm4,xmm5 */
        CALC    %rsi, 56, %xmm3, %xmm4, %xmm5

        lea     112(%rsi), %r8          /* r8 -> cell 1 (i+1 for i=0) */
        xor     %rcx, %rcx              /* i = 0 */

.Lloop_start:
        /* cell i+1 -> (p_ip1,u_ip1,c_ip1) = xmm6,xmm7,xmm8 */
        CALC    %r8, 0, %xmm6, %xmm7, %xmm8

        /* pmin = min(p_im1,p_i,p_ip1) -> xmm12 */
        movapd  %xmm0, %xmm12
        minsd   %xmm3, %xmm12
        minsd   %xmm6, %xmm12

        /* cmin = min(c_im1,c_i,c_ip1) -> xmm15 */
        movapd  %xmm2, %xmm15
        minsd   %xmm5, %xmm15
        minsd   %xmm8, %xmm15

        /* G = |0.5*(p_ip1 - p_im1)| -> xmm9 */
        movapd  %xmm6, %xmm9
        subsd   %xmm0, %xmm9
        mulsd   %xmm11, %xmm9
        andpd   %xmm13, %xmm9

        /* thresholdG = pmin * 0.5 -> xmm12 */
        mulsd   %xmm11, %xmm12

        /* cond1 = (G >= thresholdG) */
        comisd  %xmm12, %xmm9
        setae   %r9b

        /* D = 0.5*(u_ip1 - u_im1) -> xmm12 */
        movapd  %xmm7, %xmm12
        subsd   %xmm1, %xmm12
        mulsd   %xmm11, %xmm12

        /* thresholdD = cmin * (-0.1) -> xmm15 */
        mulsd   %xmm10, %xmm15

        /* cond2 = (D <= thresholdD) */
        comisd  %xmm15, %xmm12
        setbe   %r10b

        /* result = cond1 & cond2 */
        andb    %r9b, %r10b
        movzbl  %r10b, %eax
        movq    %rax, (%rdx)

        add     $8, %rdx                /* advance shock pointer */

        /* shift window: (im1<-i, i<-ip1) */
        movapd  %xmm3, %xmm0
        movapd  %xmm6, %xmm3
        movapd  %xmm4, %xmm1
        movapd  %xmm7, %xmm4
        movapd  %xmm5, %xmm2
        movapd  %xmm8, %xmm5

        add     $56, %r8                /* advance to next ip1 cell */
        inc     %rcx
        cmp     %rdi, %rcx
        jl      .Lloop_start

        ret

        .size   spark_shockdetect, . - spark_shockdetect
