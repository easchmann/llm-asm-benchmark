/* call-id: 902774
 *
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * q: 7 doubles per cell, cells -1..n.  Cell j base = q + 56*(j+1).
 *   +0 rho, +8 u, +16 v, +24 w, +32 p, +40 gamma, +48 eint
 *
 * c[j] = sqrt(gamma[j]*p[j]/max(rho[j],tiny))
 * shock[i] = (|0.5*(p[i+1]-p[i-1])| >= 0.5*min(p[i-1],p[i],p[i+1]))
 *         && (-(0.1*min(c[i-1],c[i],c[i+1])) >= 0.5*(u[i+1]-u[i-1]))
 *
 * Rolling 3-cell window: every sound speed is computed exactly once.
 */

        .text

/* p -> \pout, c -> \cout, u -> \uout for the cell at \base.
   Scratch: xmm10, xmm11.  xmm0 = tiny. */
        .macro  CELL base, pout, cout, uout
        vmovsd          (\base), %xmm10
        vmaxsd          %xmm0, %xmm10, %xmm10
        vmovsd          32(\base), \pout
        vmovsd          40(\base), %xmm11
        vmulsd          \pout, %xmm11, %xmm11
        vdivsd          %xmm10, %xmm11, %xmm11
        vsqrtsd         %xmm11, %xmm11, \cout
        vmovsd          8(\base), \uout
        .endm

        .globl  spark_shockdetect
        .type   spark_shockdetect,@function
        .align  16
spark_shockdetect:
        testq           %rdi, %rdi
        jle             .Lret

        vmovsd          .Lhalf(%rip), %xmm12            /* 0.5      */
        vmovsd          .Lpt1(%rip), %xmm13             /* 0.1      */
        vmovapd         .Labsmask(%rip), %xmm15         /* abs mask */

        movq            %rsi, %rax                      /* cell -1 */
        CELL            %rax, %xmm1, %xmm4, %xmm7       /* i-1 slot */
        addq            $56, %rax
        CELL            %rax, %xmm2, %xmm5, %xmm8       /* i   slot */
        addq            $56, %rax                       /* cell 1  */

        xorl            %ecx, %ecx                      /* i = 0 */

        .align  16
.Lloop:
        CELL            %rax, %xmm3, %xmm6, %xmm9       /* i+1 slot */

        /* 0.5*pmin */
        vminsd          %xmm2, %xmm1, %xmm10
        vminsd          %xmm3, %xmm10, %xmm10
        vmulsd          %xmm12, %xmm10, %xmm10

        /* grad = |0.5*(p[i+1]-p[i-1])| */
        vsubsd          %xmm1, %xmm3, %xmm14
        vmulsd          %xmm12, %xmm14, %xmm14
        vandpd          %xmm15, %xmm14, %xmm14

        /* grad >= 0.5*pmin ? */
        xorl            %r8d, %r8d
        vcomisd         %xmm10, %xmm14
        setae           %r8b

        /* 0.1*cmin */
        vminsd          %xmm5, %xmm4, %xmm11
        vminsd          %xmm6, %xmm11, %xmm11
        vmulsd          %xmm13, %xmm11, %xmm11

        /* -(0.1*cmin) >= div   <=>   0.1*cmin <= 0.5*(u[i-1]-u[i+1]) */
        vsubsd          %xmm9, %xmm7, %xmm10
        vmulsd          %xmm12, %xmm10, %xmm10
        xorl            %r9d, %r9d
        vcomisd         %xmm11, %xmm10
        setae           %r9b

        andl            %r9d, %r8d
        movq            %r8, (%rdx,%rcx,8)              /* shock[i] = 0 or 1 */

        /* slide the window: (i-1) <- (i), (i) <- (i+1) */
        vmovapd         %xmm2, %xmm1
        vmovapd         %xmm3, %xmm2
        vmovapd         %xmm5, %xmm4
        vmovapd         %xmm6, %xmm5
        vmovapd         %xmm8, %xmm7
        vmovapd         %xmm9, %xmm8

        addq            $56, %rax
        addq            $1, %rcx
        cmpq            %rdi, %rcx
        jl              .Lloop

.Lret:
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section        .rodata
        .align  16
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align  8
.Lhalf: .double 0.5
.Lpt1:  .double 0.1

        .section        .note.GNU-stack,"",@progbits
