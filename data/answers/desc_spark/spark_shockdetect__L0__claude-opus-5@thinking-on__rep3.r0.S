/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * Cell layout: 7 doubles per cell, cell j based at q + 56*(j+1)
 *   0:DENS 1:VELX 2:VELY 3:VELZ 4:PRES 5:GAMC 6:RHOE
 */

        .text

/* Load PRES, sound speed and VELX of the cell based at \ptr.
 * Clobbers %xmm15 as scratch. */
        .macro  CELL ptr, pr, cr, vr
        vmovsd          32(\ptr), \pr           /* pres              */
        vmovsd          40(\ptr), \cr           /* gamc              */
        vmulsd          \pr, \cr, \cr           /* gamc*pres         */
        vmovsd          (\ptr), %xmm15          /* dens              */
        vmaxsd          %xmm0, %xmm15, %xmm15   /* dens>tiny?dens:tiny */
        vdivsd          %xmm15, \cr, \cr
        vsqrtsd         \cr, \cr, \cr           /* sound speed       */
        vmovsd          8(\ptr), \vr            /* velx              */
        .endm

        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
spark_shockdetect:
        testq           %rdi, %rdi
        jle             .Ldone

        vmovsd          .Lhalf(%rip), %xmm14

        /* prev = cell -1  (xmm1=p, xmm2=c, xmm3=vx) */
        movq            %rsi, %rcx
        CELL            %rcx, %xmm1, %xmm2, %xmm3

        /* cur  = cell  0  (xmm4=p, xmm5=c, xmm13=vx) */
        addq            $56, %rcx
        CELL            %rcx, %xmm4, %xmm5, %xmm13

        /* r8 -> cell i+1, starting at cell 1 */
        leaq            112(%rsi), %r8

        .p2align 4
.Lloop:
        /* next = cell i+1 (xmm6=p, xmm7=c, xmm8=vx) */
        CELL            %r8, %xmm6, %xmm7, %xmm8

        /* minp = min(p[i-1], p[i], p[i+1]) */
        vminsd          %xmm1, %xmm4, %xmm9
        vminsd          %xmm6, %xmm9, %xmm9
        /* minc = min(c[i-1], c[i], c[i+1]) */
        vminsd          %xmm2, %xmm5, %xmm10
        vminsd          %xmm7, %xmm10, %xmm10

        /* divv = 0.5*(vx[i+1] - vx[i-1]) */
        vsubsd          %xmm3, %xmm8, %xmm11
        vmulsd          %xmm14, %xmm11, %xmm11

        /* gradp = |0.5*(p[i+1] - p[i-1])| */
        vsubsd          %xmm1, %xmm6, %xmm12
        vmulsd          %xmm14, %xmm12, %xmm12
        vandpd          .Labsmask(%rip), %xmm12, %xmm12

        vmulsd          %xmm14, %xmm9, %xmm9            /* 0.5*minp      */
        vmulsd          .Lnegtenth(%rip), %xmm10, %xmm10/* -(0.1*minc)   */

        /* shock[i] = (gradp >= 0.5*minp) & (-(0.1*minc) >= divv) */
        xorl            %eax, %eax
        xorl            %ecx, %ecx
        vcomisd         %xmm9, %xmm12
        setae           %al
        vcomisd         %xmm11, %xmm10
        setae           %cl
        andl            %ecx, %eax
        movq            %rax, (%rdx)
        addq            $8, %rdx

        /* slide the window: prev <- cur, cur <- next */
        vmovapd         %xmm4, %xmm1
        vmovapd         %xmm5, %xmm2
        vmovapd         %xmm13, %xmm3
        vmovapd         %xmm6, %xmm4
        vmovapd         %xmm7, %xmm5
        vmovapd         %xmm8, %xmm13

        addq            $56, %r8
        decq            %rdi
        jne             .Lloop

.Ldone:
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .p2align 4
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.Lhalf:
        .double 0.5
.Lnegtenth:
        .double -0.1

        .section .note.GNU-stack,"",@progbits
