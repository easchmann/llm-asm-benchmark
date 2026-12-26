/* ni_faceflux: x86-64 SysV, GNU as AT&T syntax, AVX scalar code.
 * Not assembled or run here, so it has not been tested.
 * Cells are reconstructed once each, in a rolling loop over faces.
 * Frame layout (rbp-relative):
 *   0 tiny, 8 smalldens, 16 smallpres, 24 cvisc, 32 flatten factor, 40 hybrid
 *   48 L[7], 104 R[7], 160 P[7] (plus state of the current cell)
 *   216 FR[5], 256 FL[5], 296 FRs[5], 336 UL[5], 376 UR[5]
 *   416 SL, 424 SR, 432 q*, 464 WA[5], 504 WB[5]
 */
        .text
        .globl ni_faceflux
        .type ni_faceflux, @function

.macro STATE bs, uo, fo
        vmovsd  \bs+0(%rbp),%xmm0
        vmovsd  \bs+8(%rbp),%xmm1
        vmovsd  \bs+16(%rbp),%xmm2
        vmovsd  \bs+24(%rbp),%xmm3
        vmovsd  \bs+32(%rbp),%xmm4
        vmulsd  %xmm1,%xmm1,%xmm5
        vmulsd  %xmm2,%xmm2,%xmm6
        vaddsd  %xmm6,%xmm5,%xmm5
        vmulsd  %xmm3,%xmm3,%xmm6
        vaddsd  %xmm6,%xmm5,%xmm5
        vmulsd  K05(%rip),%xmm0,%xmm6
        vmulsd  %xmm5,%xmm6,%xmm6
        vaddsd  \bs+48(%rbp),%xmm6,%xmm6
        vmovsd  %xmm0,\uo+0(%rbp)
        vmulsd  %xmm1,%xmm0,%xmm7
        vmovsd  %xmm7,\uo+8(%rbp)
        vmulsd  %xmm2,%xmm0,%xmm8
        vmovsd  %xmm8,\uo+16(%rbp)
        vmulsd  %xmm3,%xmm0,%xmm9
        vmovsd  %xmm9,\uo+24(%rbp)
        vmovsd  %xmm6,\uo+32(%rbp)
        vmovsd  %xmm7,\fo+0(%rbp)
        vmulsd  %xmm1,%xmm7,%xmm10
        vaddsd  %xmm4,%xmm10,%xmm10
        vmovsd  %xmm10,\fo+8(%rbp)
        vmulsd  %xmm1,%xmm8,%xmm10
        vmovsd  %xmm10,\fo+16(%rbp)
        vmulsd  %xmm1,%xmm9,%xmm10
        vmovsd  %xmm10,\fo+24(%rbp)
        vaddsd  %xmm4,%xmm6,%xmm10
        vmulsd  %xmm1,%xmm10,%xmm10
        vmovsd  %xmm10,\fo+32(%rbp)
.endm

.macro STARFLUX bs, uo, fo, so
        vmovsd  \so(%rbp),%xmm0
        vmovsd  432(%rbp),%xmm1
        vmovsd  \bs+8(%rbp),%xmm2
        vsubsd  %xmm2,%xmm0,%xmm3
        vsubsd  %xmm1,%xmm0,%xmm4
        vmovsd  \bs+0(%rbp),%xmm5
        vmulsd  %xmm3,%xmm5,%xmm6
        vdivsd  %xmm4,%xmm6,%xmm6
        vmovsd  416(%rbp),%xmm7
        vsubsd  56(%rbp),%xmm7,%xmm7
        vmulsd  48(%rbp),%xmm7,%xmm7
        vsubsd  56(%rbp),%xmm1,%xmm8
        vmulsd  %xmm8,%xmm7,%xmm7
        vaddsd  80(%rbp),%xmm7,%xmm7
        vmovsd  \uo+32(%rbp),%xmm9
        vmulsd  %xmm3,%xmm9,%xmm9
        vmulsd  %xmm1,%xmm7,%xmm7
        vaddsd  %xmm7,%xmm9,%xmm9
        vmulsd  \bs+32(%rbp),%xmm2,%xmm10
        vsubsd  %xmm10,%xmm9,%xmm9
        vdivsd  %xmm4,%xmm9,%xmm9
        vsubsd  \uo+0(%rbp),%xmm6,%xmm10
        vmulsd  %xmm0,%xmm10,%xmm10
        vaddsd  \fo+0(%rbp),%xmm10,%xmm10
        vmovsd  %xmm10,216(%rbp)
        vmulsd  %xmm1,%xmm6,%xmm10
        vsubsd  \uo+8(%rbp),%xmm10,%xmm10
        vmulsd  %xmm0,%xmm10,%xmm10
        vaddsd  \fo+8(%rbp),%xmm10,%xmm10
        vmovsd  %xmm10,224(%rbp)
        vmulsd  \bs+16(%rbp),%xmm6,%xmm10
        vsubsd  \uo+16(%rbp),%xmm10,%xmm10
        vmulsd  %xmm0,%xmm10,%xmm10
        vaddsd  \fo+16(%rbp),%xmm10,%xmm10
        vmovsd  %xmm10,232(%rbp)
        vmulsd  \bs+24(%rbp),%xmm6,%xmm10
        vsubsd  \uo+24(%rbp),%xmm10,%xmm10
        vmulsd  %xmm0,%xmm10,%xmm10
        vaddsd  \fo+24(%rbp),%xmm10,%xmm10
        vmovsd  %xmm10,240(%rbp)
        vsubsd  \uo+32(%rbp),%xmm9,%xmm10
        vmulsd  %xmm0,%xmm10,%xmm10
        vaddsd  \fo+32(%rbp),%xmm10,%xmm10
        vmovsd  %xmm10,248(%rbp)
.endm

.macro HLL i
        vmulsd  256+8*\i(%rbp),%xmm1,%xmm4
        vmulsd  296+8*\i(%rbp),%xmm0,%xmm5
        vsubsd  %xmm5,%xmm4,%xmm4
        vmovsd  376+8*\i(%rbp),%xmm5
        vsubsd  336+8*\i(%rbp),%xmm5,%xmm5
        vmulsd  %xmm2,%xmm5,%xmm5
        vaddsd  %xmm5,%xmm4,%xmm4
        vdivsd  %xmm3,%xmm4,%xmm4
        vmovsd  %xmm4,216+8*\i(%rbp)
.endm

.macro COPY5 src
        .irp i,0,1,2,3,4
        vmovsd  \src+8*\i(%rbp),%xmm0
        vmovsd  %xmm0,216+8*\i(%rbp)
        .endr
.endm

.macro COPYPL
        .irp i,0,1,2,3,4,5,6
        vmovsd  160+8*\i(%rbp),%xmm0
        vmovsd  %xmm0,48+8*\i(%rbp)
        .endr
.endm

.macro WCELL reg, off
        vmovsd  (\reg),%xmm0
        vmovsd  8(\reg),%xmm1
        vmovsd  16(\reg),%xmm2
        vmovsd  24(\reg),%xmm3
        vmulsd  %xmm1,%xmm1,%xmm5
        vmulsd  %xmm2,%xmm2,%xmm6
        vaddsd  %xmm6,%xmm5,%xmm5
        vmulsd  %xmm3,%xmm3,%xmm6
        vaddsd  %xmm6,%xmm5,%xmm5
        vmulsd  K05(%rip),%xmm0,%xmm6
        vmulsd  %xmm5,%xmm6,%xmm6
        vaddsd  48(\reg),%xmm6,%xmm6
        vmovsd  %xmm0,\off(%rbp)
        vmulsd  %xmm0,%xmm1,%xmm1
        vmovsd  %xmm1,\off+8(%rbp)
        vmulsd  %xmm0,%xmm2,%xmm2
        vmovsd  %xmm2,\off+16(%rbp)
        vmulsd  %xmm0,%xmm3,%xmm3
        vmovsd  %xmm3,\off+24(%rbp)
        vmovsd  %xmm6,\off+32(%rbp)
.endm

ni_faceflux:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $568,%rsp
        movq    %rsp,%rbp
        movq    %rdi,%r12
        movq    %rsi,%r13
        movq    %rdx,%r14
        movq    %r8,%r15
        movq    %rcx,40(%rbp)
        vmovsd  %xmm0,0(%rbp)
        vmovsd  %xmm1,8(%rbp)
        vmovsd  %xmm2,16(%rbp)
        vmovsd  %xmm3,24(%rbp)
        leaq    112(%r13),%r10
        call    .Lcellrecon
        COPYPL
        leaq    168(%r13),%r10
        xorl    %ebx,%ebx
.Lloop:
        call    .Lcellrecon
        /* floors */
        vmovsd  48(%rbp),%xmm1
        vmaxsd  8(%rbp),%xmm1,%xmm1
        vmovsd  %xmm1,48(%rbp)
        vmovsd  80(%rbp),%xmm1
        vmaxsd  16(%rbp),%xmm1,%xmm1
        vmovsd  %xmm1,80(%rbp)
        vmovsd  104(%rbp),%xmm1
        vmaxsd  8(%rbp),%xmm1,%xmm1
        vmovsd  %xmm1,104(%rbp)
        vmovsd  136(%rbp),%xmm1
        vmaxsd  16(%rbp),%xmm1,%xmm1
        vmovsd  %xmm1,136(%rbp)
        /* tiny checks */
        vmovsd  48(%rbp),%xmm1
        vucomisd 0(%rbp),%xmm1
        jb      .Lzero
        vmovsd  80(%rbp),%xmm1
        vucomisd 0(%rbp),%xmm1
        jb      .Lzero
        vmovsd  104(%rbp),%xmm1
        vucomisd 0(%rbp),%xmm1
        jb      .Lzero
        vmovsd  136(%rbp),%xmm1
        vucomisd 0(%rbp),%xmm1
        jb      .Lzero
        STATE   48,336,256
        STATE   104,376,296
        /* wave speeds */
        vmovsd  88(%rbp),%xmm0
        vmulsd  80(%rbp),%xmm0,%xmm0
        vdivsd  48(%rbp),%xmm0,%xmm0
        vsqrtsd %xmm0,%xmm0,%xmm0
        vmovsd  144(%rbp),%xmm1
        vmulsd  136(%rbp),%xmm1,%xmm1
        vdivsd  104(%rbp),%xmm1,%xmm1
        vsqrtsd %xmm1,%xmm1,%xmm1
        vmovsd  56(%rbp),%xmm2
        vsubsd  %xmm0,%xmm2,%xmm3
        vaddsd  %xmm0,%xmm2,%xmm4
        vmovsd  112(%rbp),%xmm5
        vsubsd  %xmm1,%xmm5,%xmm6
        vaddsd  %xmm1,%xmm5,%xmm7
        vminsd  %xmm6,%xmm3,%xmm3
        vmaxsd  %xmm7,%xmm4,%xmm4
        vmovsd  %xmm3,416(%rbp)
        vmovsd  %xmm4,424(%rbp)
        /* q* */
        vsubsd  %xmm2,%xmm3,%xmm8
        vsubsd  %xmm5,%xmm4,%xmm9
        vmovsd  48(%rbp),%xmm10
        vmovsd  104(%rbp),%xmm11
        vmulsd  %xmm8,%xmm10,%xmm12
        vmulsd  %xmm9,%xmm11,%xmm13
        vmulsd  %xmm5,%xmm13,%xmm14
        vmulsd  %xmm2,%xmm12,%xmm15
        vsubsd  %xmm15,%xmm14,%xmm14
        vaddsd  80(%rbp),%xmm14,%xmm14
        vsubsd  136(%rbp),%xmm14,%xmm14
        vsubsd  %xmm12,%xmm13,%xmm15
        vdivsd  %xmm15,%xmm14,%xmm14
        vmovsd  %xmm14,432(%rbp)
        vxorpd  %xmm15,%xmm15,%xmm15
        cmpq    $0,40(%rbp)
        je      .Lnormal
        movq    (%r14,%rbx,8),%rax
        orq     8(%r14,%rbx,8),%rax
        jz      .Lnormal
        /* hybrid HLL */
        vmovsd  416(%rbp),%xmm0
        vmovsd  424(%rbp),%xmm1
        vucomisd %xmm15,%xmm0
        ja      .LcopyFL
        vucomisd %xmm15,%xmm1
        jb      .LcopyFR
        vmulsd  %xmm0,%xmm1,%xmm2
        vsubsd  %xmm0,%xmm1,%xmm3
        HLL 0
        HLL 1
        HLL 2
        HLL 3
        HLL 4
        jmp     .Lvisc
.Lnormal:
        vmovsd  416(%rbp),%xmm0
        vucomisd %xmm15,%xmm0
        jae     .LcopyFL
        vmovsd  432(%rbp),%xmm0
        vucomisd %xmm15,%xmm0
        jae     .LstarL
        vmovsd  424(%rbp),%xmm0
        vucomisd %xmm15,%xmm0
        jae     .LstarR
.LcopyFR:
        COPY5   296
        jmp     .Lvisc
.LcopyFL:
        COPY5   256
        jmp     .Lvisc
.LstarL:
        STARFLUX 48,336,256,416
        jmp     .Lvisc
.LstarR:
        STARFLUX 104,376,296,424
        jmp     .Lvisc
.Lzero:
        vxorpd  %xmm0,%xmm0,%xmm0
        vmovsd  %xmm0,216(%rbp)
        vmovsd  %xmm0,224(%rbp)
        vmovsd  %xmm0,232(%rbp)
        vmovsd  %xmm0,240(%rbp)
        vmovsd  %xmm0,248(%rbp)
.Lvisc:
        leaq    -56(%r10),%rax
        WCELL   %rax,464
        WCELL   %r10,504
        vmovsd  -48(%r10),%xmm0
        vsubsd  8(%r10),%xmm0,%xmm0
        vxorpd  %xmm1,%xmm1,%xmm1
        vmaxsd  %xmm1,%xmm0,%xmm0
        vmulsd  24(%rbp),%xmm0,%xmm0
        .irp i,0,1,2,3,4
        vmovsd  464+8*\i(%rbp),%xmm1
        vsubsd  504+8*\i(%rbp),%xmm1,%xmm1
        vmulsd  %xmm0,%xmm1,%xmm1
        vaddsd  216+8*\i(%rbp),%xmm1,%xmm1
        vmovsd  %xmm1,8*\i(%r15)
        .endr
        COPYPL
        addq    $56,%r10
        addq    $40,%r15
        incq    %rbx
        cmpq    %r12,%rbx
        jle     .Lloop
        addq    $568,%rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

/* r10 = cell pointer; fills P (plus) at 160(%rbp), R (minus) at 104(%rbp) */
.Lcellrecon:
        movq    %r10,%rdi
        call    .Lflatten
        vmovsd  %xmm0,32(%rbp)
        xorl    %r9d,%r9d
1:
        leaq    (%r10,%r9,8),%rdi
        vmovsd  32(%rbp),%xmm0
        call    .Lrecon
        vmovsd  %xmm0,160(%rbp,%r9,8)
        vmovsd  %xmm1,104(%rbp,%r9,8)
        incq    %r9
        cmpq    $7,%r9
        jb      1b
        ret

/* rdi = cell pointer; returns f in xmm0 */
.Lflatten:
        vmovsd  8(%rdi),%xmm1
        vmovsd  64(%rdi),%xmm2
        vucomisd %xmm1,%xmm2
        jae     2f
        vmovsd  88(%rdi),%xmm3
        vsubsd  -24(%rdi),%xmm3,%xmm3
        vandpd  ABSM(%rip),%xmm3,%xmm3
        vmovsd  144(%rdi),%xmm4
        vsubsd  -80(%rdi),%xmm4,%xmm4
        vandpd  ABSM(%rip),%xmm4,%xmm4
        vmaxsd  ETA(%rip),%xmm4,%xmm4
        vdivsd  %xmm4,%xmm3,%xmm5
        vmovsd  40(%rdi),%xmm6
        vmulsd  32(%rdi),%xmm6,%xmm6
        vdivsd  %xmm6,%xmm3,%xmm6
        vmovsd  K085(%rip),%xmm7
        vsubsd  %xmm5,%xmm7,%xmm7
        vmovsd  K085(%rip),%xmm8
        vsubsd  K075(%rip),%xmm8,%xmm8
        vdivsd  %xmm8,%xmm7,%xmm7
        vminsd  K1(%rip),%xmm7,%xmm7
        vxorpd  %xmm9,%xmm9,%xmm9
        vmaxsd  %xmm9,%xmm7,%xmm7
        vmovsd  K075(%rip),%xmm10
        vsubsd  %xmm6,%xmm10,%xmm10
        vdivsd  K05(%rip),%xmm10,%xmm10
        vminsd  K1(%rip),%xmm10,%xmm10
        vmaxsd  %xmm10,%xmm7,%xmm0
        ret
2:
        vmovsd  K1(%rip),%xmm0
        ret

/* rdi = &variable of cell C; xmm0 = f; returns xmm0 = q+, xmm1 = q- */
.Lrecon:
        vmovsd  -112(%rdi),%xmm1
        vmovsd  -56(%rdi),%xmm2
        vmovsd  (%rdi),%xmm3
        vmovsd  56(%rdi),%xmm4
        vmovsd  112(%rdi),%xmm5
        vaddsd  %xmm2,%xmm2,%xmm6
        vaddsd  %xmm6,%xmm6,%xmm7
        vaddsd  %xmm3,%xmm3,%xmm8
        vaddsd  %xmm8,%xmm3,%xmm9
        vaddsd  %xmm4,%xmm4,%xmm10
        vaddsd  %xmm10,%xmm10,%xmm11
        /* beta1 */
        vsubsd  %xmm6,%xmm1,%xmm12
        vaddsd  %xmm3,%xmm12,%xmm12
        vmulsd  %xmm12,%xmm12,%xmm12
        vmulsd  K13_12(%rip),%xmm12,%xmm12
        vsubsd  %xmm7,%xmm1,%xmm13
        vaddsd  %xmm9,%xmm13,%xmm13
        vmulsd  %xmm13,%xmm13,%xmm13
        vmulsd  K025(%rip),%xmm13,%xmm13
        vaddsd  %xmm13,%xmm12,%xmm12
        /* beta2 */
        vsubsd  %xmm8,%xmm2,%xmm13
        vaddsd  %xmm4,%xmm13,%xmm13
        vmulsd  %xmm13,%xmm13,%xmm13
        vmulsd  K13_12(%rip),%xmm13,%xmm13
        vsubsd  %xmm4,%xmm2,%xmm14
        vmulsd  %xmm14,%xmm14,%xmm14
        vmulsd  K025(%rip),%xmm14,%xmm14
        vaddsd  %xmm14,%xmm13,%xmm13
        /* beta3 */
        vsubsd  %xmm10,%xmm3,%xmm14
        vaddsd  %xmm5,%xmm14,%xmm14
        vmulsd  %xmm14,%xmm14,%xmm14
        vmulsd  K13_12(%rip),%xmm14,%xmm14
        vsubsd  %xmm11,%xmm9,%xmm15
        vaddsd  %xmm5,%xmm15,%xmm15
        vmulsd  %xmm15,%xmm15,%xmm15
        vmulsd  K025(%rip),%xmm15,%xmm15
        vaddsd  %xmm15,%xmm14,%xmm14
        /* tau */
        vsubsd  %xmm14,%xmm12,%xmm15
        vandpd  ABSM(%rip),%xmm15,%xmm15
        vaddsd  K1e36(%rip),%xmm12,%xmm12
        vdivsd  %xmm12,%xmm15,%xmm12
        vaddsd  K1(%rip),%xmm12,%xmm12
        vaddsd  K1e36(%rip),%xmm13,%xmm13
        vdivsd  %xmm13,%xmm15,%xmm13
        vaddsd  K1(%rip),%xmm13,%xmm13
        vaddsd  K1e36(%rip),%xmm14,%xmm14
        vdivsd  %xmm14,%xmm15,%xmm14
        vaddsd  K1(%rip),%xmm14,%xmm14
        /* P1 */
        vmulsd  K1_3(%rip),%xmm1,%xmm6
        vmulsd  K7_6(%rip),%xmm2,%xmm7
        vsubsd  %xmm7,%xmm6,%xmm6
        vmulsd  K11_6(%rip),%xmm3,%xmm7
        vaddsd  %xmm7,%xmm6,%xmm6
        /* P2 */
        vmulsd  K5_6(%rip),%xmm3,%xmm7
        vmulsd  K1_6(%rip),%xmm2,%xmm8
        vsubsd  %xmm8,%xmm7,%xmm7
        vmulsd  K1_3(%rip),%xmm4,%xmm8
        vaddsd  %xmm8,%xmm7,%xmm7
        /* P3 */
        vmulsd  K1_3(%rip),%xmm3,%xmm8
        vmulsd  K5_6(%rip),%xmm4,%xmm9
        vaddsd  %xmm9,%xmm8,%xmm8
        vmulsd  K1_6(%rip),%xmm5,%xmm9
        vsubsd  %xmm9,%xmm8,%xmm8
        /* weights plus */
        vmulsd  K01(%rip),%xmm12,%xmm9
        vmulsd  K06(%rip),%xmm13,%xmm10
        vmulsd  K03(%rip),%xmm14,%xmm11
        vaddsd  %xmm10,%xmm9,%xmm15
        vaddsd  %xmm11,%xmm15,%xmm15
        vmulsd  %xmm6,%xmm9,%xmm6
        vmulsd  %xmm7,%xmm10,%xmm7
        vmulsd  %xmm8,%xmm11,%xmm8
        vaddsd  %xmm7,%xmm6,%xmm6
        vaddsd  %xmm8,%xmm6,%xmm6
        vdivsd  %xmm15,%xmm6,%xmm6
        vmovsd  K1(%rip),%xmm9
        vsubsd  %xmm0,%xmm9,%xmm9
        vmulsd  %xmm0,%xmm6,%xmm6
        vmulsd  %xmm3,%xmm9,%xmm10
        vaddsd  %xmm10,%xmm6,%xmm6
        /* M1 */
        vmulsd  K5_6(%rip),%xmm2,%xmm7
        vmulsd  K1_6(%rip),%xmm1,%xmm8
        vsubsd  %xmm8,%xmm7,%xmm7
        vmulsd  K1_3(%rip),%xmm3,%xmm8
        vaddsd  %xmm8,%xmm7,%xmm7
        /* M2 */
        vmulsd  K1_3(%rip),%xmm2,%xmm8
        vmulsd  K5_6(%rip),%xmm3,%xmm10
        vaddsd  %xmm10,%xmm8,%xmm8
        vmulsd  K1_6(%rip),%xmm4,%xmm10
        vsubsd  %xmm10,%xmm8,%xmm8
        /* M3 */
        vmulsd  K11_6(%rip),%xmm3,%xmm10
        vmulsd  K7_6(%rip),%xmm4,%xmm11
        vsubsd  %xmm11,%xmm10,%xmm10
        vmulsd  K1_3(%rip),%xmm5,%xmm11
        vaddsd  %xmm11,%xmm10,%xmm10
        /* weights minus */
        vmulsd  K03(%rip),%xmm12,%xmm1
        vmulsd  K06(%rip),%xmm13,%xmm2
        vmulsd  K01(%rip),%xmm14,%xmm4
        vaddsd  %xmm2,%xmm1,%xmm15
        vaddsd  %xmm4,%xmm15,%xmm15
        vmulsd  %xmm7,%xmm1,%xmm7
        vmulsd  %xmm8,%xmm2,%xmm8
        vmulsd  %xmm10,%xmm4,%xmm10
        vaddsd  %xmm8,%xmm7,%xmm7
        vaddsd  %xmm10,%xmm7,%xmm7
        vdivsd  %xmm15,%xmm7,%xmm7
        vmulsd  %xmm3,%xmm9,%xmm11
        vmulsd  %xmm0,%xmm7,%xmm7
        vaddsd  %xmm11,%xmm7,%xmm7
        /* monotonicity check */
        vsubsd  %xmm3,%xmm6,%xmm8
        vsubsd  %xmm7,%xmm3,%xmm10
        vmulsd  %xmm10,%xmm8,%xmm8
        vxorpd  %xmm11,%xmm11,%xmm11
        vucomisd %xmm11,%xmm8
        jbe     3f
        vmovapd %xmm6,%xmm0
        vmovapd %xmm7,%xmm1
        ret
3:
        vmovapd %xmm3,%xmm0
        vmovapd %xmm3,%xmm1
        ret

        .size ni_faceflux, .-ni_faceflux

        .section .rodata
        .p2align 4
ABSM:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
K1:     .double 1.0
K05:    .double 0.5
K025:   .double 0.25
K1_3:   .double 0.33333333333333331483
K7_6:   .double 1.1666666666666667407
K11_6:  .double 1.8333333333333332593
K1_6:   .double 0.16666666666666665741
K5_6:   .double 0.83333333333333337034
K13_12: .double 1.0833333333333332593
K1e36:  .double 1e-36
K085:   .double 0.85
K075:   .double 0.75
ETA:    .double 1e-99
K01:    .double 0.1
K06:    .double 0.6
K03:    .double 0.3

        .section .note.GNU-stack,"",@progbits
