/* spark_weno.s — WENO reconstruction with strong stability / flattening.
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * Vectorized across the primitive variables: the 7 values of each cell
 * are processed as a 4-lane chunk (DENS,VELX,VELY,VELZ) and a 3-lane
 * chunk (PRES,GAMC,RHOE) using AVX2. Both chunks run the identical
 * scalar pipeline (via a macro). All float operations follow the C
 * reference expression-by-expression (no FMA contraction).
 * GNU assembler, AT&T syntax, System V AMD64.
 */

        .section .rodata
        .align 64
C2:     .quad 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000   /* 2.0   */
C3:     .quad 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000   /* 3.0   */
C4:     .quad 0x4010000000000000, 0x4010000000000000, 0x4010000000000000, 0x4010000000000000   /* 4.0   */
C1:     .quad 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000   /* 1.0   */
C025:   .quad 0x3fd0000000000000, 0x3fd0000000000000, 0x3fd0000000000000, 0x3fd0000000000000   /* 0.25  */
C1312:  .quad 0x3ff1555555555555, 0x3ff1555555555555, 0x3ff1555555555555, 0x3ff1555555555555   /* 13/12 */
C01:    .quad 0x3fb999999999999a, 0x3fb999999999999a, 0x3fb999999999999a, 0x3fb999999999999a   /* 0.1   */
C06:    .quad 0x3fe3333333333333, 0x3fe3333333333333, 0x3fe3333333333333, 0x3fe3333333333333   /* 0.6   */
C03:    .quad 0x3fd3333333333333, 0x3fd3333333333333, 0x3fd3333333333333, 0x3fd3333333333333   /* 0.3   */
CEPS:   .double 1e-36, 1e-36, 1e-36, 1e-36
C26:    .quad 0x3fd5555555555555, 0x3fd5555555555555, 0x3fd5555555555555, 0x3fd5555555555555   /*  2/6  */
C16N:   .quad 0xbfc5555555555555, 0xbfc5555555555555, 0xbfc5555555555555, 0xbfc5555555555555   /* -1/6  */
C516:   .quad 0x3feaaaaaaaaaaaab, 0x3feaaaaaaaaaaaab, 0x3feaaaaaaaaaaaab, 0x3feaaaaaaaaaaaab   /*  5/6  */
C1116:  .quad 0x3ffd555555555555, 0x3ffd555555555555, 0x3ffd555555555555, 0x3ffd555555555555   /* 11/6  */
C716N:  .quad 0xbff2aaaaaaaaaaab, 0xbff2aaaaaaaaaaab, 0xbff2aaaaaaaaaaab, 0xbff2aaaaaaaaaaab   /* -7/6  */
CABS:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff   /* |x| mask */

        .text
        .globl spark_weno
        .type spark_weno, @function

/* ------------------------------------------------------------------ */
/* PIPE  off                                                           */
/*  Process one 4-double (or 3-double) chunk of the 7 variables for    */
/*  the current cell.  off = byte offset of the chunk within a cell    */
/*  (0 for the 4-lane chunk, 32 for the 3-lane chunk).                 */
/*  ptrs: %rsi = &Q(i-2,0)   %rax = &qp[7i]   %r9 = &qm[7i]            */
/*  %ymm13 = f broadcast; %ymm0..4 = s0..s4                            */
/*  results: %ymm11 = up, %ymm12 = um (stored to memory)               */
/*  The 4-lane chunk is stored with one unaligned 32-byte store per    */
/*  output; the 3-lane chunk is stored lane-by-lane so that byte       */
/*  (7i+7)*8 (the next cell's DENS slot) is never touched.             */
/* ------------------------------------------------------------------ */
        .macro PIPE off
        /* ---- load s0..s4 (32 bytes each; extra lanes in the 3-chunk
               are harmless scratch data, never stored) ---- */
        vmovupd \off(%rsi),       %ymm0
        vmovupd 56+\off(%rsi),    %ymm1
        vmovupd 112+\off(%rsi),   %ymm2
        vmovupd 168+\off(%rsi),   %ymm3
        vmovupd 224+\off(%rsi),   %ymm4

        /* ---- b1 : t = s0-2s1+s2 ; u = s0-4s1+3s2 ---- */
        vmulpd  C2(%rip), %ymm1, %ymm5
        vsubpd  %ymm5, %ymm0, %ymm10
        vaddpd  %ymm2, %ymm10, %ymm10              /* t */
        vmulpd  C4(%rip), %ymm1, %ymm5
        vsubpd  %ymm5, %ymm0, %ymm6
        vmulpd  C3(%rip), %ymm2, %ymm5
        vaddpd  %ymm5, %ymm6, %ymm6                /* u */
        vmulpd  %ymm10, %ymm10, %ymm7
        vmulpd  C1312(%rip), %ymm7, %ymm7
        vmulpd  %ymm6, %ymm6, %ymm5
        vmulpd  C025(%rip), %ymm5, %ymm5
        vaddpd  %ymm5, %ymm7, %ymm7                /* b1 */

        /* ---- b2 : t = s1-2s2+s3 ; u = s1-s3 ---- */
        vmulpd  C2(%rip), %ymm2, %ymm5
        vsubpd  %ymm5, %ymm1, %ymm10
        vaddpd  %ymm3, %ymm10, %ymm10              /* t */
        vsubpd  %ymm3, %ymm1, %ymm6                /* u */
        vmulpd  %ymm10, %ymm10, %ymm8
        vmulpd  C1312(%rip), %ymm8, %ymm8
        vmulpd  %ymm6, %ymm6, %ymm5
        vmulpd  C025(%rip), %ymm5, %ymm5
        vaddpd  %ymm5, %ymm8, %ymm8                /* b2 */

        /* ---- b3 : t = s2-2s3+s4 ; u = 3s2-4s3+s4 ---- */
        vmulpd  C2(%rip), %ymm3, %ymm5
        vsubpd  %ymm5, %ymm2, %ymm10
        vaddpd  %ymm4, %ymm10, %ymm10              /* t */
        vmulpd  C3(%rip), %ymm2, %ymm6
        vmulpd  C4(%rip), %ymm3, %ymm5
        vsubpd  %ymm5, %ymm6, %ymm6
        vaddpd  %ymm4, %ymm6, %ymm6                /* u */
        vmulpd  %ymm10, %ymm10, %ymm9
        vmulpd  C1312(%rip), %ymm9, %ymm9
        vmulpd  %ymm6, %ymm6, %ymm5
        vmulpd  C025(%rip), %ymm5, %ymm5
        vaddpd  %ymm5, %ymm9, %ymm9                /* b3 */

        /* ---- tau = |b1-b3| ; b = 1 + tau/(b+1e-36) ---- */
        vsubpd  %ymm9, %ymm7, %ymm10
        vandpd  CABS(%rip), %ymm10, %ymm10
        vaddpd  CEPS(%rip), %ymm7, %ymm5
        vdivpd  %ymm5, %ymm10, %ymm7
        vaddpd  C1(%rip), %ymm7, %ymm7
        vaddpd  CEPS(%rip), %ymm8, %ymm5
        vdivpd  %ymm5, %ymm10, %ymm8
        vaddpd  C1(%rip), %ymm8, %ymm8
        vaddpd  CEPS(%rip), %ymm9, %ymm5
        vdivpd  %ymm5, %ymm10, %ymm9
        vaddpd  C1(%rip), %ymm9, %ymm9

        /* ---- up: weights 0.1/0.6/0.3 ---- */
        vmulpd  C01(%rip), %ymm7, %ymm5            /* a1 */
        vmulpd  C06(%rip), %ymm8, %ymm6            /* a2 */
        vmulpd  C03(%rip), %ymm9, %ymm10           /* a3 */
        vaddpd  %ymm6, %ymm5, %ymm12
        vaddpd  %ymm10, %ymm12, %ymm12
        vbroadcastsd C1(%rip), %ymm11
        vdivpd  %ymm12, %ymm11, %ymm12             /* inv */
        vmulpd  %ymm12, %ymm5, %ymm5               /* w1 */
        vmulpd  %ymm12, %ymm6, %ymm6               /* w2 */
        vmulpd  %ymm12, %ymm10, %ymm10             /* w3 */
        /* t1 = w1*(2/6*s0 - 7/6*s1 + 11/6*s2) */
        vmulpd  C26(%rip),  %ymm0, %ymm12
        vmulpd  C716N(%rip),%ymm1, %ymm11
        vaddpd  %ymm11, %ymm12, %ymm12
        vmulpd  C1116(%rip),%ymm2, %ymm11
        vaddpd  %ymm11, %ymm12, %ymm12
        vmulpd  %ymm5, %ymm12, %ymm12
        /* t2 = w2*(-1/6*s1 + 5/6*s2 + 2/6*s3) */
        vmulpd  C16N(%rip), %ymm1, %ymm11
        vmulpd  C516(%rip), %ymm2, %ymm5
        vaddpd  %ymm5, %ymm11, %ymm11
        vmulpd  C26(%rip),  %ymm3, %ymm5
        vaddpd  %ymm5, %ymm11, %ymm11
        vmulpd  %ymm6, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm12, %ymm12
        /* t3 = w3*(2/6*s2 + 5/6*s3 - 1/6*s4) */
        vmulpd  C26(%rip),  %ymm2, %ymm11
        vmulpd  C516(%rip), %ymm3, %ymm5
        vaddpd  %ymm5, %ymm11, %ymm11
        vmulpd  C16N(%rip), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm11, %ymm11
        vmulpd  %ymm10, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm12, %ymm12
        /* up = f*up + (1-f)*s2 */
        vmulpd  %ymm13, %ymm12, %ymm11
        vbroadcastsd C1(%rip), %ymm5
        vsubpd  %ymm13, %ymm5, %ymm5
        vmulpd  %ymm2, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm11, %ymm11              /* up */

        /* ---- um: weights 0.3/0.6/0.1 ---- */
        vmulpd  C03(%rip), %ymm7, %ymm5            /* a1 */
        vmulpd  C06(%rip), %ymm8, %ymm6            /* a2 */
        vmulpd  C01(%rip), %ymm9, %ymm10           /* a3 */
        vaddpd  %ymm6, %ymm5, %ymm12
        vaddpd  %ymm10, %ymm12, %ymm12
        vbroadcastsd C1(%rip), %ymm10
        vdivpd  %ymm12, %ymm10, %ymm12             /* inv */
        /* t1 = w1*(-1/6*s0 + 5/6*s1 + 2/6*s2) */
        vmulpd  C16N(%rip), %ymm0, %ymm5
        vmulpd  C516(%rip), %ymm1, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        vmulpd  C26(%rip),  %ymm2, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        vmulpd  C03(%rip), %ymm7, %ymm6
        vmulpd  %ymm12, %ymm6, %ymm6               /* w1 */
        vmulpd  %ymm6, %ymm5, %ymm5
        /* t2 = w2*(2/6*s1 + 5/6*s2 - 1/6*s3) */
        vmulpd  C26(%rip),  %ymm1, %ymm0
        vmulpd  C516(%rip), %ymm2, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        vmulpd  C16N(%rip), %ymm3, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        vmulpd  C06(%rip), %ymm8, %ymm6
        vmulpd  %ymm12, %ymm6, %ymm6               /* w2 */
        vmulpd  %ymm6, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm5, %ymm5
        /* t3 = w3*(11/6*s2 - 7/6*s3 + 2/6*s4) */
        vmulpd  C1116(%rip),%ymm2, %ymm0
        vmulpd  C716N(%rip),%ymm3, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        vmulpd  C26(%rip),  %ymm4, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        vmulpd  C01(%rip), %ymm9, %ymm6
        vmulpd  %ymm12, %ymm6, %ymm6               /* w3 */
        vmulpd  %ymm6, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm5, %ymm5
        /* um = f*um + (1-f)*s2 */
        vbroadcastsd C1(%rip), %ymm6
        vsubpd  %ymm13, %ymm6, %ymm6
        vmulpd  %ymm2, %ymm6, %ymm0
        vmulpd  %ymm13, %ymm5, %ymm5
        vaddpd  %ymm0, %ymm5, %ymm12               /* um */

        /* ---- extremum clamp ----
         * if ((up-s2)*(s2-um) <= 0) { up = s2; um = s2; } */
        vsubpd  %ymm2, %ymm11, %ymm5
        vsubpd  %ymm12, %ymm2, %ymm6
        vmulpd  %ymm6, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vcmppd  $2, %ymm6, %ymm5, %ymm5            /* <= 0.0 (ordered) */
        vblendvpd %ymm5, %ymm2, %ymm11, %ymm11
        vblendvpd %ymm5, %ymm2, %ymm12, %ymm12

        /* ---- store ---- */
        .if \off == 0
        vmovupd %ymm11, 0(%rax)
        vmovupd %ymm12, 0(%r9)
        .else
        vmovsd  %xmm11, 32(%rax)
        vmovhpd %xmm11, 40(%rax)
        vextractf128 $1, %ymm11, %xmm5
        vmovsd  %xmm5, 48(%rax)
        vmovsd  %xmm12, 32(%r9)
        vmovhpd %xmm12, 40(%r9)
        vextractf128 $1, %ymm12, %xmm5
        vmovsd  %xmm5, 48(%r9)
        .endif
        .endm

        .p2align 4
spark_weno:
        pushq   %rbp
        movq    %rsp, %rbp
        subq    $32, %rsp
        vmovsd  %xmm0, 0(%rsp)                     /* smalldens */
        vmovsd  %xmm1, 8(%rsp)                     /* smallpres */
        movq    %r8,  %rax                         /* qp  */
        movq    %rcx, %r9                          /* qm  */
        movq    %rdi, %rcx                         /* n   */

.Lloop:
        vbroadcastsd (%rdx), %ymm13                /* f = flat[i] */

        PIPE 0                                     /* vars DENS..VELZ */
        PIPE 32                                    /* vars PRES..RHOE */

        /* floors: qp DENS, qp PRES, qm DENS, qm PRES */
        vmovsd  0(%rsp), %xmm5
        vmovsd  0(%rax), %xmm3
        vcomisd %xmm5, %xmm3
        jnc     1f
        jp      1f
        vmovsd  %xmm5, 0(%rax)
1:      vmovsd  8(%rsp), %xmm6
        vmovsd  32(%rax), %xmm3
        vcomisd %xmm6, %xmm3
        jnc     2f
        jp      2f
        vmovsd  %xmm6, 32(%rax)
2:      vmovsd  0(%r9), %xmm3
        vcomisd %xmm5, %xmm3
        jnc     3f
        jp      3f
        vmovsd  %xmm5, 0(%r9)
3:      vmovsd  32(%r9), %xmm3
        vcomisd %xmm6, %xmm3
        jnc     4f
        jp      4f
        vmovsd  %xmm6, 32(%r9)
4:

        addq    $56, %rsi
        addq    $8,  %rdx
        addq    $56, %rax
        addq    $56, %r9
        decq    %rcx
        jnz     .Lloop

.Ldone:
        vzeroupper
        movq    %rbp, %rsp
        popq    %rbp
        ret

        .size spark_weno, .-spark_weno
