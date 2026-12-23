        .text
        .globl  spark_riemann
        .type   spark_riemann, @function

.macro CHK x
        vcmpltsd -8(%rsp), \x, %xmm11
        vcmpltsd \x, %xmm15, %xmm12
        vandpd  %xmm12, %xmm11, %xmm11
        vorpd   %xmm11, %xmm13, %xmm13
.endm

.macro CALCE ptr, rho, u, E
        vmulsd  \u, \u, %xmm11
        vmovsd  16(\ptr), %xmm12
        vmulsd  %xmm12, %xmm12, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        vmovsd  24(\ptr), %xmm12
        vmulsd  %xmm12, %xmm12, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        vmulsd  .Lhalf(%rip), \rho, %xmm12
        vmulsd  %xmm11, %xmm12, %xmm12
        vaddsd  48(\ptr), %xmm12, \E
.endm

.macro STOREF ptr, rho, u, p, E
        vmulsd  \u, \rho, %xmm11
        vmovsd  %xmm11, 0(%r9)
        vmulsd  \u, %xmm11, %xmm12
        vaddsd  \p, %xmm12, %xmm12
        vmovsd  %xmm12, 8(%r9)
        vmulsd  16(\ptr), %xmm11, %xmm12
        vmovsd  %xmm12, 16(%r9)
        vmulsd  24(\ptr), %xmm11, %xmm12
        vmovsd  %xmm12, 24(%r9)
        vaddsd  \p, \E, %xmm12
        vmulsd  \u, %xmm12, %xmm12
        vmovsd  %xmm12, 32(%r9)
.endm

/* xmm13=FL xmm14=FR xmm15=UL xmm0=UR */
.macro HCOMB off
        vmulsd  %xmm10, %xmm13, %xmm13
        vmulsd  %xmm9, %xmm14, %xmm14
        vsubsd  %xmm14, %xmm13, %xmm13
        vsubsd  %xmm15, %xmm0, %xmm0
        vmulsd  %xmm11, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm13, %xmm13
        vdivsd  %xmm12, %xmm13, %xmm13
        vmovsd  %xmm13, \off(%r9)
.endm

.macro HCOMP_V off
        vmulsd  %xmm2, %xmm1, %xmm13
        vmulsd  \off(%r10), %xmm13, %xmm13
        vmovsd  \off(%r10), %xmm15
        vmulsd  %xmm1, %xmm15, %xmm15
        vmulsd  %xmm6, %xmm5, %xmm14
        vmulsd  \off(%r11), %xmm14, %xmm14
        vmovsd  \off(%r11), %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        HCOMB   \off
.endm

.macro HLLCV off, ptr, rho, u, S, X
        vmovsd  \off(\ptr), %xmm15
        vmulsd  \rho, %xmm15, %xmm15
        vmulsd  %xmm11, %xmm15, \X
        vdivsd  %xmm12, \X, \X
        vsubsd  %xmm15, \X, \X
        vmulsd  \S, \X, \X
        vmulsd  \u, \rho, %xmm15
        vmulsd  \off(\ptr), %xmm15, %xmm15
        vaddsd  \X, %xmm15, %xmm15
        vmovsd  %xmm15, \off(%r9)
.endm

/* qs=xmm13 ps=xmm14 */
.macro HLLCK ptr, rho, u, p, E, S, X
        vsubsd  %xmm13, \S, %xmm12          /* d */
        vsubsd  \u, \S, %xmm11              /* S-u */
        vmulsd  %xmm11, \rho, %xmm0
        vdivsd  %xmm12, %xmm0, %xmm0        /* Us0 */
        vsubsd  \rho, %xmm0, \X
        vmulsd  \S, \X, \X
        vmulsd  \u, \rho, %xmm15
        vaddsd  \X, %xmm15, \X
        vmovsd  \X, 0(%r9)
        vmulsd  %xmm13, %xmm0, \X           /* Us1 */
        vsubsd  %xmm15, \X, \X
        vmulsd  \S, \X, \X
        vmulsd  \u, %xmm15, %xmm15
        vaddsd  \p, %xmm15, %xmm15
        vaddsd  \X, %xmm15, %xmm15
        vmovsd  %xmm15, 8(%r9)
        HLLCV   16, \ptr, \rho, \u, \S, \X
        HLLCV   24, \ptr, \rho, \u, \S, \X
        vmulsd  %xmm11, \E, \X
        vdivsd  %xmm12, \X, \X
        vmulsd  %xmm13, %xmm14, %xmm15
        vmulsd  \u, \p, %xmm0
        vsubsd  %xmm0, %xmm15, %xmm15
        vdivsd  %xmm12, %xmm15, %xmm15
        vaddsd  %xmm15, \X, \X
        vsubsd  \E, \X, \X
        vmulsd  \S, \X, \X
        vaddsd  \p, \E, %xmm15
        vmulsd  \u, %xmm15, %xmm15
        vaddsd  \X, %xmm15, %xmm15
        vmovsd  %xmm15, 32(%r9)
.endm

spark_riemann:
        vmovsd  %xmm0, -8(%rsp)
        mov     %rdx, %r10
        lea     56(%rsi), %r11
        lea     1(%rdi), %rdi
.Lloop:
        vmovsd  0(%r10), %xmm1
        vmovsd  8(%r10), %xmm2
        vmovsd  32(%r10), %xmm3
        vmovsd  0(%r11), %xmm5
        vmovsd  8(%r11), %xmm6
        vmovsd  32(%r11), %xmm7
        vxorpd  %xmm15, %xmm15, %xmm15
        vxorpd  %xmm13, %xmm13, %xmm13
        CHK     %xmm1
        CHK     %xmm3
        CHK     %xmm5
        CHK     %xmm7
        vmovmskpd %xmm13, %eax
        test    $1, %eax
        jz      .Lnotiny
        vxorpd  %xmm15, %xmm15, %xmm15
        vmovsd  %xmm15, 0(%r9)
        vmovsd  %xmm15, 8(%r9)
        vmovsd  %xmm15, 16(%r9)
        vmovsd  %xmm15, 24(%r9)
        vmovsd  %xmm15, 32(%r9)
        jmp     .Lnext
.Lnotiny:
        vmovsd  40(%r10), %xmm11
        vmulsd  %xmm3, %xmm11, %xmm11
        vdivsd  %xmm1, %xmm11, %xmm11
        vsqrtsd %xmm11, %xmm11, %xmm11
        vmovsd  40(%r11), %xmm12
        vmulsd  %xmm7, %xmm12, %xmm12
        vdivsd  %xmm5, %xmm12, %xmm12
        vsqrtsd %xmm12, %xmm12, %xmm12
        vsubsd  %xmm11, %xmm2, %xmm13
        vsubsd  %xmm12, %xmm6, %xmm14
        vminsd  %xmm14, %xmm13, %xmm9
        vaddsd  %xmm11, %xmm2, %xmm13
        vaddsd  %xmm12, %xmm6, %xmm14
        vmaxsd  %xmm14, %xmm13, %xmm10
        CALCE   %r10, %xmm1, %xmm2, %xmm4
        CALCE   %r11, %xmm5, %xmm6, %xmm8
        vxorpd  %xmm15, %xmm15, %xmm15
        test    %r8, %r8
        jz      .Lhllc
        mov     (%rcx), %rax
        or      8(%rcx), %rax
        jz      .Lhllc
        /* HLLE */
        vucomisd %xmm15, %xmm9
        ja      .LfluxL
        vucomisd %xmm15, %xmm10
        jb      .LfluxR
        vmulsd  %xmm9, %xmm10, %xmm11
        vsubsd  %xmm9, %xmm10, %xmm12
        /* mass */
        vmulsd  %xmm2, %xmm1, %xmm13
        vmulsd  %xmm6, %xmm5, %xmm14
        vmovapd %xmm1, %xmm15
        vmovapd %xmm5, %xmm0
        HCOMB   0
        /* xmom */
        vmulsd  %xmm2, %xmm1, %xmm15
        vmulsd  %xmm2, %xmm15, %xmm13
        vaddsd  %xmm3, %xmm13, %xmm13
        vmulsd  %xmm6, %xmm5, %xmm0
        vmulsd  %xmm6, %xmm0, %xmm14
        vaddsd  %xmm7, %xmm14, %xmm14
        HCOMB   8
        HCOMP_V 16
        HCOMP_V 24
        /* energy */
        vaddsd  %xmm3, %xmm4, %xmm13
        vmulsd  %xmm2, %xmm13, %xmm13
        vmovapd %xmm4, %xmm15
        vaddsd  %xmm7, %xmm8, %xmm14
        vmulsd  %xmm6, %xmm14, %xmm14
        vmovapd %xmm8, %xmm0
        HCOMB   32
        jmp     .Lnext
.Lhllc:
        vucomisd %xmm15, %xmm9
        jae     .LfluxL
        vsubsd  %xmm6, %xmm10, %xmm13       /* SR-uR */
        vsubsd  %xmm2, %xmm9, %xmm14        /* SL-uL */
        vmulsd  %xmm14, %xmm1, %xmm11       /* aL */
        vmulsd  %xmm13, %xmm5, %xmm12       /* aR */
        vmulsd  %xmm6, %xmm5, %xmm15
        vmulsd  %xmm13, %xmm15, %xmm15
        vmulsd  %xmm2, %xmm1, %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0
        vsubsd  %xmm0, %xmm15, %xmm15
        vaddsd  %xmm3, %xmm15, %xmm15
        vsubsd  %xmm7, %xmm15, %xmm15
        vsubsd  %xmm11, %xmm12, %xmm13
        vdivsd  %xmm13, %xmm15, %xmm13      /* qs */
        vsubsd  %xmm2, %xmm13, %xmm14
        vmulsd  %xmm11, %xmm14, %xmm14
        vaddsd  %xmm3, %xmm14, %xmm14       /* ps */
        vxorpd  %xmm15, %xmm15, %xmm15
        vucomisd %xmm15, %xmm13
        jae     .LuseL
        vucomisd %xmm15, %xmm10
        jae     .LuseR
        jmp     .LfluxR
.LuseL:
        HLLCK   %r10, %xmm1, %xmm2, %xmm3, %xmm4, %xmm9, %xmm10
        jmp     .Lnext
.LuseR:
        HLLCK   %r11, %xmm5, %xmm6, %xmm7, %xmm8, %xmm10, %xmm9
        jmp     .Lnext
.LfluxL:
        STOREF  %r10, %xmm1, %xmm2, %xmm3, %xmm4
        jmp     .Lnext
.LfluxR:
        STOREF  %r11, %xmm5, %xmm6, %xmm7, %xmm8
.Lnext:
        add     $56, %r10
        add     $56, %r11
        add     $8, %rcx
        add     $40, %r9
        dec     %rdi
        jnz     .Lloop
        ret
        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .align 8
.Lhalf: .double 0.5
        .section .note.GNU-stack,"",@progbits
