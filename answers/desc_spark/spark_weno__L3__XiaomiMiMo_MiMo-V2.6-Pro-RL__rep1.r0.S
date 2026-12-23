/*  spark_weno : fifth order WENO-Z reconstruction of face states.

    void spark_weno(long n, const double *q, const double *flat,
                    double smalldens, double smallpres,
                    double *qm, double *qp);

    System V AMD64 ABI:  n         = rdi
                         q         = rsi
                         flat      = rdx
                         smalldens = xmm0
                         smallpres = xmm1
                         qm        = rcx
                         qp        = r8

    Layout:  value v of cell j is q[7*(j+2)+v], i.e. byte offset 56*(j+2)+8*v
    of the q array.  The five stencil cells i-2 .. i+2 of cell i therefore
    start at byte offset 56*i of q, so q+56*i is the moving "window" base.

    Four consecutive variables of a cell are handled at once in packed
    doubles:  group A covers v = 0..3 (byte offset 0 of a cell) and group B
    covers v = 3..6 (byte offset 24 of a cell).  v = 3 is hence evaluated
    twice, which is harmless.  All memory accesses stay inside the legal
    q / qm / qp ranges.
*/

/*  WENO_GROUP \off   : reconstruct one group of 4 variables of the cell.
 *
 *  \off = byte offset of the first variable of the group inside a cell.
 *  Incoming pointers: rsi = q + 56*i  (window base), rdx = flat + i,
 *                     rcx = qm + 56*i, r8 = qp + 56*i.
 *  Registers: ymm0/ymm1 keep smalldens/smallpres, everything else is scratch.
 */
        .macro  WENO_GROUP off

        /* ---- stencil s0..s4 for the four variables -------------------- */
        vmovupd  \off(%rsi),       %ymm2           /* s0 = cell i-2 */
        vmovupd  \off+56(%rsi),    %ymm3           /* s1 = cell i-1 */
        vmovupd  \off+112(%rsi),   %ymm4           /* s2 = cell i   */
        vmovupd  \off+168(%rsi),   %ymm5           /* s3 = cell i+1 */
        vmovupd  \off+224(%rsi),   %ymm6           /* s4 = cell i+2 */

        /* ---- b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2 ------------ */
        vmulpd   k2(%rip),         %ymm3,   %ymm7  /* 2 s1            */
        vsubpd   %ymm7,            %ymm2,   %ymm7  /* s0 - 2 s1       */
        vaddpd   %ymm4,            %ymm7,   %ymm7  /* A               */
        vmulpd   k4(%rip),         %ymm3,   %ymm10 /* 4 s1            */
        vsubpd   %ymm10,           %ymm2,   %ymm10 /* s0 - 4 s1       */
        vmulpd   k3(%rip),         %ymm4,   %ymm11 /* 3 s2            */
        vaddpd   %ymm11,           %ymm10,  %ymm10 /* D               */
        vmulpd   %ymm7,            %ymm7,   %ymm7  /* A^2             */
        vmulpd   k1312(%rip),      %ymm7,   %ymm7
        vmulpd   %ymm10,           %ymm10,  %ymm10 /* D^2             */
        vmulpd   k025(%rip),       %ymm10,  %ymm10
        vaddpd   %ymm10,           %ymm7,   %ymm7  /* b1              */

        /* ---- b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2 ---------------- */
        vmulpd   k2(%rip),         %ymm4,   %ymm8  /* 2 s2            */
        vsubpd   %ymm8,            %ymm3,   %ymm8  /* s1 - 2 s2       */
        vaddpd   %ymm5,            %ymm8,   %ymm8  /* B               */
        vsubpd   %ymm5,            %ymm3,   %ymm10 /* E = s1 - s3     */
        vmulpd   %ymm8,            %ymm8,   %ymm8  /* B^2             */
        vmulpd   k1312(%rip),      %ymm8,   %ymm8
        vmulpd   %ymm10,           %ymm10,  %ymm10 /* E^2             */
        vmulpd   k025(%rip),       %ymm10,  %ymm10
        vaddpd   %ymm10,           %ymm8,   %ymm8  /* b2              */

        /* ---- b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2 ----------- */
        vmulpd   k2(%rip),         %ymm5,   %ymm9  /* 2 s3            */
        vsubpd   %ymm9,            %ymm4,   %ymm9  /* s2 - 2 s3       */
        vaddpd   %ymm6,            %ymm9,   %ymm9  /* C               */
        vmulpd   k3(%rip),         %ymm4,   %ymm10 /* 3 s2            */
        vmulpd   k4(%rip),         %ymm5,   %ymm11 /* 4 s3            */
        vsubpd   %ymm11,           %ymm10,  %ymm10 /* 3s2 - 4s3       */
        vaddpd   %ymm6,            %ymm10,  %ymm10 /* F               */
        vmulpd   %ymm9,            %ymm9,   %ymm9  /* C^2             */
        vmulpd   k1312(%rip),      %ymm9,   %ymm9
        vmulpd   %ymm10,           %ymm10,  %ymm10 /* F^2             */
        vmulpd   k025(%rip),       %ymm10,  %ymm10
        vaddpd   %ymm10,           %ymm9,   %ymm9  /* b3              */

        /* ---- tau = |b1-b3| , ck = 1 + tau/(bk+1e-36) ----------------- */
        vsubpd   %ymm9,            %ymm7,   %ymm11 /* b1 - b3         */
        vandpd   kabs(%rip),       %ymm11,  %ymm11 /* tau             */
        vaddpd   keps(%rip),       %ymm7,   %ymm10
        vdivpd   %ymm10,           %ymm11,  %ymm10
        vaddpd   k1(%rip),         %ymm10,  %ymm10 /* c1              */
        vaddpd   keps(%rip),       %ymm8,   %ymm12
        vdivpd   %ymm12,           %ymm11,  %ymm12
        vaddpd   k1(%rip),         %ymm12,  %ymm12 /* c2              */
        vaddpd   keps(%rip),       %ymm9,   %ymm13
        vdivpd   %ymm13,           %ymm11,  %ymm13
        vaddpd   k1(%rip),         %ymm13,  %ymm13 /* c3              */

        /* ---- right face candidates (numerators of (...)/6) ----------- */
        vmulpd   k2(%rip),         %ymm2,   %ymm7  /* 2 s0            */
        vmulpd   k7(%rip),         %ymm3,   %ymm11
        vsubpd   %ymm11,           %ymm7,   %ymm7  /* 2s0 - 7s1       */
        vmulpd   k11(%rip),        %ymm4,   %ymm11
        vaddpd   %ymm11,           %ymm7,   %ymm7  /* 2s0-7s1+11s2    */
        vmulpd   k5(%rip),         %ymm4,   %ymm8  /* 5 s2            */
        vmulpd   k2(%rip),         %ymm5,   %ymm11
        vaddpd   %ymm11,           %ymm8,   %ymm8  /* 5s2 + 2s3       */
        vsubpd   %ymm3,            %ymm8,   %ymm8  /* -s1+5s2+2s3     */
        vmulpd   k2(%rip),         %ymm4,   %ymm9  /* 2 s2            */
        vmulpd   k5(%rip),         %ymm5,   %ymm11
        vaddpd   %ymm11,           %ymm9,   %ymm9  /* 2s2 + 5s3       */
        vsubpd   %ymm6,            %ymm9,   %ymm9  /* 2s2+5s3-s4      */

        /* ---- right face = (0.1c1*R0+0.6c2*R1+0.3c3*R2) --------------- */
        /*          / (0.1c1+0.6c2+0.3c3)   (candidates carry the /6)    */
        vmulpd   k01(%rip),        %ymm10,  %ymm11 /* 0.1 c1          */
        vmulpd   k06(%rip),        %ymm12,  %ymm14 /* 0.6 c2          */
        vmulpd   k03(%rip),        %ymm13,  %ymm15 /* 0.3 c3          */
        vmulpd   %ymm11,           %ymm7,   %ymm7
        vmulpd   %ymm14,           %ymm8,   %ymm8
        vmulpd   %ymm15,           %ymm9,   %ymm9
        vaddpd   %ymm8,            %ymm7,   %ymm7
        vaddpd   %ymm9,            %ymm7,   %ymm7  /* numerator       */
        vaddpd   %ymm14,           %ymm11,  %ymm11
        vaddpd   %ymm15,           %ymm11,  %ymm11 /* weight sum      */
        vmulpd   k16(%rip),        %ymm7,   %ymm7  /* candidates /6   */
        vdivpd   %ymm11,           %ymm7,   %ymm7  /* right face      */

        /* ---- left face candidates (numerators of (...)/6) ------------ */
        vmulpd   k5(%rip),         %ymm3,   %ymm8  /* 5 s1            */
        vmulpd   k2(%rip),         %ymm4,   %ymm11
        vaddpd   %ymm11,           %ymm8,   %ymm8  /* 5s1 + 2s2       */
        vsubpd   %ymm2,            %ymm8,   %ymm8  /* -s0+5s1+2s2     */
        vmulpd   k2(%rip),         %ymm3,   %ymm9  /* 2 s1            */
        vmulpd   k5(%rip),         %ymm4,   %ymm11
        vaddpd   %ymm11,           %ymm9,   %ymm9  /* 2s1 + 5s2       */
        vsubpd   %ymm5,            %ymm9,   %ymm9  /* 2s1+5s2-s3      */
        vmulpd   k11(%rip),        %ymm4,   %ymm11 /* 11 s2           */
        vmulpd   k7(%rip),         %ymm5,   %ymm14
        vsubpd   %ymm14,           %ymm11,  %ymm11 /* 11s2 - 7s3      */
        vmulpd   k2(%rip),         %ymm6,   %ymm14
        vaddpd   %ymm14,           %ymm11,  %ymm11 /* 11s2-7s3+2s4    */

        /* ---- left face = (0.3c1*L0+0.6c2*L1+0.1c3*L2) ---------------- */
        /*          / (0.3c1+0.6c2+0.1c3)   (candidates carry the /6)    */
        vmulpd   k03(%rip),        %ymm10,  %ymm14 /* 0.3 c1          */
        vmulpd   k06(%rip),        %ymm12,  %ymm15 /* 0.6 c2          */
        vmulpd   k01(%rip),        %ymm13,  %ymm10 /* 0.1 c3          */
        vmulpd   %ymm14,           %ymm8,   %ymm8
        vmulpd   %ymm15,           %ymm9,   %ymm9
        vmulpd   %ymm10,           %ymm11,  %ymm11
        vaddpd   %ymm9,            %ymm8,   %ymm8
        vaddpd   %ymm11,           %ymm8,   %ymm8  /* numerator       */
        vaddpd   %ymm15,           %ymm14,  %ymm14
        vaddpd   %ymm10,           %ymm14,  %ymm14 /* weight sum      */
        vmulpd   k16(%rip),        %ymm8,   %ymm8  /* candidates /6   */
        vdivpd   %ymm14,           %ymm8,   %ymm8  /* left face       */

        /* ---- flatness blending:  face = flat*face + (1-flat)*s2 ------ */
        vbroadcastsd (%rdx),       %ymm15           /* flat            */
        vmovapd  k1(%rip),         %ymm14
        vsubpd   %ymm15,           %ymm14,  %ymm14  /* 1 - flat        */
        vmulpd   %ymm15,           %ymm7,   %ymm7
        vmulpd   %ymm14,           %ymm4,   %ymm10  /* (1-flat)*s2     */
        vaddpd   %ymm10,           %ymm7,   %ymm7   /* right mixed     */
        vmulpd   %ymm15,           %ymm8,   %ymm8
        vmulpd   %ymm14,           %ymm4,   %ymm10
        vaddpd   %ymm10,           %ymm8,   %ymm8   /* left mixed      */

        /* ---- extrema clipping --------------------------------------- */
        /* if (right-s2)*(s2-left) <= 0  then  right = left = s2          */
        vsubpd   %ymm4,            %ymm7,   %ymm9   /* right - s2      */
        vsubpd   %ymm8,            %ymm4,   %ymm10  /* s2 - left       */
        vmulpd   %ymm10,           %ymm9,   %ymm9   /* product         */
        vxorpd   %ymm11,           %ymm11,  %ymm11
        vcmppd   $0x12,            %ymm11,  %ymm9,  %ymm11 /* <= 0 ?   */
        vblendvpd %ymm11,          %ymm4,   %ymm7,  %ymm7
        vblendvpd %ymm11,          %ymm4,   %ymm8,  %ymm8

        /* ---- store left face (qm) and right face (qp) ---------------- */
        vmovupd  %ymm8,            \off(%rcx)       /* qm : left face  */
        vmovupd  %ymm7,            \off(%r8)        /* qp : right face */
        .endm


        .section .rodata
        .align 32
k1:     .double 1.0, 1.0, 1.0, 1.0
        .align 32
k2:     .double 2.0, 2.0, 2.0, 2.0
        .align 32
k3:     .double 3.0, 3.0, 3.0, 3.0
        .align 32
k4:     .double 4.0, 4.0, 4.0, 4.0
        .align 32
k5:     .double 5.0, 5.0, 5.0, 5.0
        .align 32
k7:     .double 7.0, 7.0, 7.0, 7.0
        .align 32
k11:    .double 11.0, 11.0, 11.0, 11.0
        .align 32
k1312:  .double 1.0833333333333333, 1.0833333333333333, \
                1.0833333333333333, 1.0833333333333333   /* 13/12 */
        .align 32
k025:   .double 0.25, 0.25, 0.25, 0.25
        .align 32
k16:    .double 0.16666666666666666, 0.16666666666666666, \
                0.16666666666666666, 0.16666666666666666  /* 1/6 */
        .align 32
keps:   .double 1e-36, 1e-36, 1e-36, 1e-36
        .align 32
k01:    .double 0.1, 0.1, 0.1, 0.1
        .align 32
k03:    .double 0.3, 0.3, 0.3, 0.3
        .align 32
k06:    .double 0.6, 0.6, 0.6, 0.6
        .align 32
kabs:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff, \
              0x7fffffffffffffff, 0x7fffffffffffffff


        .text
        .globl  spark_weno
        .type   spark_weno, @function
        .p2align 4
spark_weno:
        testq   %rdi, %rdi                 /* n <= 0 ?                  */
        jle     .Ldone

        .p2align 4
.Lcell:
        WENO_GROUP 0                       /* variables v = 0..3        */
        WENO_GROUP 24                      /* variables v = 3..6        */

        /* density floors: variable 0 of both faces */
        vmovsd  (%rcx),            %xmm2
        vmaxsd  %xmm0,             %xmm2,   %xmm2
        vmovsd  %xmm2,             (%rcx)
        vmovsd  (%r8),             %xmm2
        vmaxsd  %xmm0,             %xmm2,   %xmm2
        vmovsd  %xmm2,             (%r8)

        /* pressure floors: variable 4 of both faces (byte offset 32) */
        vmovsd  32(%rcx),          %xmm3
        vmaxsd  %xmm1,             %xmm3,   %xmm3
        vmovsd  %xmm3,             32(%rcx)
        vmovsd  32(%r8),           %xmm3
        vmaxsd  %xmm1,             %xmm3,   %xmm3
        vmovsd  %xmm3,             32(%r8)

        addq    $56, %rsi                  /* next window (one cell)    */
        addq    $56, %rcx                  /* next qm cell              */
        addq    $56, %r8                   /* next qp cell              */
        addq    $8,  %rdx                  /* next flat entry           */
        decq    %rdi
        jne     .Lcell

.Ldone:
        vzeroupper
        ret
        .size   spark_weno, .-spark_weno

        .section .note.GNU-stack,"",@progbits
