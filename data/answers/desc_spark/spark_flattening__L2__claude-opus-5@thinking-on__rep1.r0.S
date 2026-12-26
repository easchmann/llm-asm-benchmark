/* spark_flattening: flattening coefficients (x86-64, AVX/AVX2, AT&T syntax) */

        .section .rodata
        .align 32
.Lc_abs:        .quad   0x7fffffffffffffff      /* |x| mask                 */
.Lc_eta:        .double 1e-99                   /* eta                      */
.Lc_085:        .quad   0x3feb333333333333      /* 0.85                     */
.Lc_c10:        .quad   0x3fb9999999999998      /* (double)0.85-(double)0.75*/
.Lc_075:        .quad   0x3fe8000000000000      /* 0.75                     */
.Lc_one:        .quad   0x3ff0000000000000      /* 1.0                      */
.Lc_two:        .quad   0x4000000000000000      /* 2.0  (== /0.5)           */

        .text

/* ---- build a 4-wide vector of doubles at byte offsets a,b,c,d from %rcx ---- */
        .macro  LD4 a, b, c, d, r
        vmovsd          \a(%rcx), %xmm\r
        vmovhpd         \b(%rcx), %xmm\r, %xmm\r
        vmovsd          \c(%rcx), %xmm7
        vmovhpd         \d(%rcx), %xmm7, %xmm7
        vinsertf128     $1, %xmm7, %ymm\r, %ymm\r
        .endm

/* ---- f(j0..j0+3) -> %ymm0 ; %rcx = &p_{j0} ; clobbers ymm0-ymm7 ---- */
        .macro  COMPF4
        LD4     -112, -56, 0, 56, 1             /* Pa  = p[j0-2 .. j0+1]    */
        LD4     112, 168, 224, 280, 2           /* Pb  = p[j0+2 .. j0+5]    */
        LD4     8, 64, 120, 176, 3              /* gam = gamma[j0 .. j0+3]  */
        LD4     -80, -24, 32, 88, 4             /* Ulo = u[j0-1 .. j0+2]    */
        LD4     32, 88, 144, 200, 5             /* Uhi = u[j0+1 .. j0+4]    */

        vperm2f128      $0x21, %ymm2, %ymm1, %ymm6      /* P   = p[j]       */
        vshufpd         $5, %ymm6, %ymm1, %ymm7         /* Pm1 = p[j-1]     */
        vshufpd         $5, %ymm2, %ymm6, %ymm0         /* Pp1 = p[j+1]     */

        vsubpd          %ymm7, %ymm0, %ymm0             /* p[j+1]-p[j-1]    */
        vandpd          %ymm10, %ymm0, %ymm0            /* dp               */

        vsubpd          %ymm1, %ymm2, %ymm1             /* p[j+2]-p[j-2]    */
        vandpd          %ymm10, %ymm1, %ymm1
        vmaxpd          %ymm11, %ymm1, %ymm1            /* max(eta,|..|)    */
        vdivpd          %ymm1, %ymm0, %ymm1             /* b                */
        vsubpd          %ymm1, %ymm12, %ymm1            /* 0.85 - b         */
        vdivpd          %ymm13, %ymm1, %ymm1            /* /(0.85-0.75)     */
        vminpd          %ymm15, %ymm1, %ymm1            /* min(1,.)         */
        vxorpd          %ymm7, %ymm7, %ymm7
        vmaxpd          %ymm7, %ymm1, %ymm1             /* a = max(0,.)     */

        vmulpd          %ymm6, %ymm3, %ymm3             /* gamma*p          */
        vdivpd          %ymm3, %ymm0, %ymm0             /* Z                */
        vsubpd          %ymm0, %ymm14, %ymm0            /* 0.75 - Z         */
        vmulpd          %ymm8, %ymm0, %ymm0             /* /(0.75-0.25)     */
        vminpd          %ymm15, %ymm0, %ymm0            /* min(1,.)         */
        vmaxpd          %ymm1, %ymm0, %ymm0             /* f = max(a,.)     */

        vcmpltpd        %ymm4, %ymm5, %ymm5             /* u[j+1] < u[j-1]  */
        vblendvpd       %ymm5, %ymm0, %ymm15, %ymm0     /* else f = 1       */
        .endm

/* ---- f(j) -> %xmm0 ; %rcx = &p_j ; xmm9 = 0.0 ; keeps xmm6, xmm7 ---- */
        .macro  SCALARF
        vmovsd          56(%rcx), %xmm0
        vsubsd          -56(%rcx), %xmm0, %xmm0
        vandpd          %xmm10, %xmm0, %xmm0            /* dp               */
        vmovsd          112(%rcx), %xmm1
        vsubsd          -112(%rcx), %xmm1, %xmm1
        vandpd          %xmm10, %xmm1, %xmm1
        vmaxsd          %xmm11, %xmm1, %xmm1
        vdivsd          %xmm1, %xmm0, %xmm1             /* b                */
        vsubsd          %xmm1, %xmm12, %xmm1
        vdivsd          %xmm13, %xmm1, %xmm1
        vminsd          %xmm15, %xmm1, %xmm1
        vmaxsd          %xmm9, %xmm1, %xmm1             /* a                */
        vmovsd          8(%rcx), %xmm2                  /* gamma_j          */
        vmulsd          (%rcx), %xmm2, %xmm2            /* gamma*p          */
        vdivsd          %xmm2, %xmm0, %xmm0             /* Z                */
        vsubsd          %xmm0, %xmm14, %xmm0
        vmulsd          %xmm8, %xmm0, %xmm0
        vminsd          %xmm15, %xmm0, %xmm0
        vmaxsd          %xmm1, %xmm0, %xmm0             /* f                */
        vmovsd          32(%rcx), %xmm3                 /* u_{j+1}          */
        vcmpltsd        -80(%rcx), %xmm3, %xmm3         /* < u_{j-1} ?      */
        vblendvpd       %xmm3, %xmm0, %xmm15, %xmm0
        .endm

        .globl  spark_flattening
        .type   spark_flattening, @function
        .align  16
spark_flattening:
        /* rdi = n, rsi = q, rdx = flat */
        testq   %rdi, %rdi
        jle     .Lret

        vbroadcastsd    .Lc_abs(%rip), %ymm10
        vbroadcastsd    .Lc_eta(%rip), %ymm11
        vbroadcastsd    .Lc_085(%rip), %ymm12
        vbroadcastsd    .Lc_c10(%rip), %ymm13
        vbroadcastsd    .Lc_075(%rip), %ymm14
        vbroadcastsd    .Lc_one(%rip), %ymm15
        vbroadcastsd    .Lc_two(%rip), %ymm8

        movq    %rdx, %r10                      /* output pointer           */
        leaq    144(%rsi), %rcx                 /* &p_{-1}                  */

        cmpq    $6, %rdi
        jl      .Ltail                          /* too small: scalar only   */

        leaq    -2(%rdi), %r8
        shrq    $2, %r8                         /* nb = (n-2)/4  >= 1       */

        COMPF4                                  /* Fa = f(-1..2)            */
        vmovapd %ymm0, %ymm9

        leaq    368(%rsi), %rcx                 /* &p_{3} (j0 of first Fb)  */
        .align  16
.Lvloop:
        COMPF4                                  /* Fb = f(i0+3..i0+6)       */
        vperm2f128      $0x21, %ymm0, %ymm9, %ymm1      /* [a2,a3,b0,b1]    */
        vshufpd         $5, %ymm1, %ymm9, %ymm2         /* [a1,a2,a3,b0]    */
        vminpd          %ymm1, %ymm2, %ymm2
        vminpd          %ymm9, %ymm2, %ymm2
        vmovupd         %ymm2, (%r10)
        vmovapd         %ymm0, %ymm9                    /* Fa <- Fb         */
        addq            $224, %rcx
        addq            $32, %r10
        subq            $4, %rdi
        decq            %r8
        jnz             .Lvloop

        subq    $224, %rcx                      /* &p_{i_start-1}           */

.Ltail:
        /* %rcx = &p_{i-1}, %rdi = remaining count (>=1), %r10 = out ptr */
        vxorpd  %xmm9, %xmm9, %xmm9
        SCALARF                                 /* f(i-1)                   */
        vmovapd %xmm0, %xmm6
        addq    $56, %rcx
        SCALARF                                 /* f(i)                     */
        vmovapd %xmm0, %xmm7
        .align  16
.Ltloop:
        addq    $56, %rcx
        SCALARF                                 /* f(i+1)                   */
        vminsd  %xmm7, %xmm6, %xmm1
        vminsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r10)
        vmovapd %xmm7, %xmm6
        vmovapd %xmm0, %xmm7
        addq    $8, %r10
        decq    %rdi
        jnz     .Ltloop

        vzeroupper
.Lret:
        ret
        .size   spark_flattening, .-spark_flattening

        .section .note.GNU-stack,"",@progbits
