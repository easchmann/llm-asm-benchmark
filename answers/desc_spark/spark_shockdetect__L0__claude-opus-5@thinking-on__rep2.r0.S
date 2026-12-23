/* spark_shockdetect: shock detector for a 1-D sweep
 *
 *  void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 *  rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * Strategy: process the cells in blocks of 128.  For every block the
 * per-cell quantities that are actually needed (pressure, x-velocity and
 * sound speed) are gathered from the 7-double interleaved cell records
 * into three contiguous scratch arrays (4 cells at a time with AVX),
 * then the min/compare stage runs on contiguous data, also 4 cells at a
 * time.  Scalar tails handle leftovers.  All arithmetic is performed in
 * exactly the same order as the reference C so the results are
 * bit-identical.
 */

    .set    BLK,   128              /* cells per block                  */
    .set    PBUF,  0                /* pressure   scratch (136 doubles) */
    .set    CBUF,  1088             /* sound spd  scratch (136 doubles) */
    .set    VBUF,  2176             /* x-velocity scratch (136 doubles) */
    .set    FRAME, 3264

    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
spark_shockdetect:
    push    %rbp
    mov     %rsp, %rbp
    sub     $(FRAME+32), %rsp
    and     $-32, %rsp

    /* broadcast the constants we need */
    vbroadcastsd %xmm0, %ymm15              /* tiny                     */
    vbroadcastsd c_half(%rip),   %ymm14     /* 0.5                      */
    vbroadcastsd c_dblmax(%rip), %ymm13     /* DBL_MAX                  */
    vbroadcastsd c_absmsk(%rip), %ymm12     /* 0x7fff...                */
    vbroadcastsd c_one(%rip),    %ymm11     /* integer 1                */
    vbroadcastsd c_negp1(%rip),  %ymm10     /* -0.1                     */

    /* rsi now walks over the cell records: it points at cell (start-1),
       i.e. at q + 56*start (cell -1 lives at q+0).                     */

/* ------------------------------------------------------------------ */
.Lblock:
    mov     %rdi, %r8                       /* B = min(remaining,BLK)   */
    cmp     $BLK, %r8
    jle     .Lhaveb
    mov     $BLK, %r8
.Lhaveb:

/* ---------------- stage 1: gather  m = B+2 cells ------------------- */
    lea     2(%r8), %rax                    /* m                        */
    mov     %rax, %rcx
    shr     $2, %rcx                        /* number of 4-cell groups  */
    and     $3, %rax
    mov     %rax, %r9                       /* scalar remainder         */
    mov     %rsi, %r11                      /* walking q pointer        */
    xor     %r10, %r10                      /* byte offset into buffers */
    test    %rcx, %rcx
    je      .Ls1tail

.Ls1loop:
    vmovupd   0(%r11), %xmm0                /* [dens0, velx0]           */
    vmovupd  56(%r11), %xmm1                /* [dens1, velx1]           */
    vunpcklpd %xmm1, %xmm0, %xmm2           /* dens0, dens1             */
    vunpckhpd %xmm1, %xmm0, %xmm3           /* velx0, velx1             */
    vmovupd 112(%r11), %xmm0
    vmovupd 168(%r11), %xmm1
    vunpcklpd %xmm1, %xmm0, %xmm4           /* dens2, dens3             */
    vunpckhpd %xmm1, %xmm0, %xmm5           /* velx2, velx3             */
    vinsertf128 $1, %xmm4, %ymm2, %ymm2     /* dens 0..3                */
    vinsertf128 $1, %xmm5, %ymm3, %ymm3     /* velx 0..3                */
    vmovupd %ymm3, VBUF(%rsp,%r10)

    vmovupd  32(%r11), %xmm0                /* [pres0, gamc0]           */
    vmovupd  88(%r11), %xmm1
    vunpcklpd %xmm1, %xmm0, %xmm4           /* pres0, pres1             */
    vunpckhpd %xmm1, %xmm0, %xmm5           /* gamc0, gamc1             */
    vmovupd 144(%r11), %xmm0
    vmovupd 200(%r11), %xmm1
    vunpcklpd %xmm1, %xmm0, %xmm6           /* pres2, pres3             */
    vunpckhpd %xmm1, %xmm0, %xmm7           /* gamc2, gamc3             */
    vinsertf128 $1, %xmm6, %ymm4, %ymm4     /* pres 0..3                */
    vinsertf128 $1, %xmm7, %ymm5, %ymm5     /* gamc 0..3                */
    vmovupd %ymm4, PBUF(%rsp,%r10)

    vmaxpd  %ymm15, %ymm2, %ymm6            /* r > tiny ? r : tiny      */
    vmulpd  %ymm4,  %ymm5, %ymm5            /* gamc * pres              */
    vdivpd  %ymm6,  %ymm5, %ymm5            /* / max(r,tiny)            */
    vsqrtpd %ymm5,  %ymm5                   /* sound speed              */
    vmovupd %ymm5, CBUF(%rsp,%r10)

    add     $224, %r11                      /* 4 cells                  */
    add     $32,  %r10
    dec     %rcx
    jne     .Ls1loop

.Ls1tail:
    test    %r9, %r9
    je      .Ls2
.Ls1tloop:
    vmovsd   8(%r11), %xmm0                 /* velx                     */
    vmovsd  %xmm0, VBUF(%rsp,%r10)
    vmovsd  32(%r11), %xmm1                 /* pres                     */
    vmovsd  %xmm1, PBUF(%rsp,%r10)
    vmovsd   0(%r11), %xmm2                 /* dens                     */
    vmaxsd  %xmm15, %xmm2, %xmm2            /* r > tiny ? r : tiny      */
    vmulsd  40(%r11), %xmm1, %xmm3          /* gamc * pres              */
    vdivsd  %xmm2, %xmm3, %xmm3
    vsqrtsd %xmm3, %xmm3, %xmm3
    vmovsd  %xmm3, CBUF(%rsp,%r10)
    add     $56, %r11
    add     $8,  %r10
    dec     %r9
    jne     .Ls1tloop

/* ---------------- stage 2: detect, B cells ------------------------- */
.Ls2:
    mov     %r8, %rcx
    shr     $2, %rcx                        /* vector groups            */
    mov     %r8, %r9
    and     $3, %r9                         /* scalar remainder         */
    xor     %r10, %r10
    test    %rcx, %rcx
    je      .Ls2tail

.Ls2loop:
    /* pressures: entries k, k+1, k+2 are cells i-1, i, i+1            */
    vmovupd 0(%rsp,%r10),  %ymm0            /* p(i-1)                   */
    vmovupd 8(%rsp,%r10),  %ymm1            /* p(i)                     */
    vmovupd 16(%rsp,%r10), %ymm2            /* p(i+1)                   */
    vminpd  %ymm0, %ymm13, %ymm3
    vminpd  %ymm1, %ymm3,  %ymm3
    vminpd  %ymm2, %ymm3,  %ymm3            /* minp                     */
    vsubpd  %ymm0, %ymm2,  %ymm4            /* p(i+1) - p(i-1)          */
    vmulpd  %ymm14, %ymm4, %ymm4            /* * 0.5                    */
    vandpd  %ymm12, %ymm4, %ymm4            /* gradp = |.|              */
    vmulpd  %ymm14, %ymm3, %ymm3            /* 0.5 * minp               */
    vcmppd  $29, %ymm3, %ymm4, %ymm5        /* gradp >= 0.5*minp        */

    /* sound speeds */
    vmovupd 1088(%rsp,%r10), %ymm0
    vmovupd 1096(%rsp,%r10), %ymm1
    vmovupd 1104(%rsp,%r10), %ymm2
    vminpd  %ymm0, %ymm13, %ymm3
    vminpd  %ymm1, %ymm3,  %ymm3
    vminpd  %ymm2, %ymm3,  %ymm3            /* minc                     */
    vmulpd  %ymm10, %ymm3, %ymm3            /* -(0.1*minc)              */

    /* velocities */
    vmovupd 2176(%rsp,%r10), %ymm0          /* vx(i-1)                  */
    vmovupd 2192(%rsp,%r10), %ymm1          /* vx(i+1)                  */
    vsubpd  %ymm0, %ymm1, %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2            /* divv                     */
    vcmppd  $29, %ymm2, %ymm3, %ymm6        /* -(0.1*minc) >= divv      */

    vandpd  %ymm5, %ymm6, %ymm6
    vandpd  %ymm11, %ymm6, %ymm6            /* 0 / 1 as int64           */
    vmovupd %ymm6, (%rdx,%r10)

    add     $32, %r10
    dec     %rcx
    jne     .Ls2loop

.Ls2tail:
    test    %r9, %r9
    je      .Lnext
.Ls2tloop:
    vmovsd  0(%rsp,%r10),  %xmm0            /* p(i-1)                   */
    vmovsd  16(%rsp,%r10), %xmm2            /* p(i+1)                   */
    vminsd  %xmm0, %xmm13, %xmm3
    vminsd  8(%rsp,%r10), %xmm3, %xmm3
    vminsd  %xmm2, %xmm3, %xmm3             /* minp                     */
    vsubsd  %xmm0, %xmm2, %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4
    vandpd  %xmm12, %xmm4, %xmm4            /* gradp                    */
    vmulsd  %xmm14, %xmm3, %xmm3            /* 0.5*minp                 */
    vcomisd %xmm3, %xmm4
    setae   %al

    vmovsd  1088(%rsp,%r10), %xmm0
    vminsd  %xmm0, %xmm13, %xmm3
    vminsd  1096(%rsp,%r10), %xmm3, %xmm3
    vminsd  1104(%rsp,%r10), %xmm3, %xmm3   /* minc                     */
    vmulsd  %xmm10, %xmm3, %xmm3            /* -(0.1*minc)              */

    vmovsd  2192(%rsp,%r10), %xmm1          /* vx(i+1)                  */
    vsubsd  2176(%rsp,%r10), %xmm1, %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2            /* divv                     */
    vcomisd %xmm2, %xmm3
    setae   %cl

    and     %cl, %al
    movzbl  %al, %eax
    mov     %rax, (%rdx,%r10)
    add     $8, %r10
    dec     %r9
    jne     .Ls2tloop

/* ------------------------------------------------------------------ */
.Lnext:
    sub     %r8, %rdi                       /* remaining -= B           */
    je      .Ldone
    imul    $56, %r8, %rax
    add     %rax, %rsi                      /* advance cell pointer     */
    lea     (%rdx,%r8,8), %rdx              /* advance output pointer   */
    jmp     .Lblock

.Ldone:
    vzeroupper
    mov     %rbp, %rsp
    pop     %rbp
    ret
    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata.cst8,"aM",@progbits,8
    .align  8
c_half:     .quad 0x3fe0000000000000        /*  0.5                     */
c_dblmax:   .quad 0x7fefffffffffffff        /*  DBL_MAX                 */
c_absmsk:   .quad 0x7fffffffffffffff
c_one:      .quad 1
c_negp1:    .quad 0xbfb999999999999a        /* -0.1                     */

    .section .note.GNU-stack,"",@progbits
