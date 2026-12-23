/* spark_faceflux: WENO-Z reconstruction + HLLC/HLL Riemann solver + artificial viscosity
 * x86-64 System V, AT&T syntax, SSE2/AVX (no AVX-512)
 * call-id: 274863
 */

    .section .rodata
    .align 16
CABS:   .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
    .align 8
CONE:   .double 1.0
CHALF:  .double 0.5
CE99:   .double 1e-99
CE36:   .double 1e-36
C085:   .double 0.85
C075:   .double 0.75
/* exact double value of (0.85 - 0.75) */
CD01:   .double 0.09999999999999997779553950749686919152736663818359375
C3:     .double 3.0
C4:     .double 4.0
C5:     .double 5.0
C6:     .double 6.0
C7:     .double 7.0
C11:    .double 11.0
C1312:  .double 1.08333333333333333333333333333333
C025:   .double 0.25
C01:    .double 0.1
C03:    .double 0.3
C06:    .double 0.6

/* ---- stack frame layout (offsets from %rsp) ---- */
    .set BUFA, 0            /* recon buffer A: right[7] then left[7]            */
    .set BUFB, 112          /* recon buffer B                                   */
    .set FTMP, 224          /* step-3 flux, 5 doubles                           */
    .set ULO,  264          /* left conserved state, 5 doubles                  */
    .set URO,  304          /* right conserved state                            */
    .set FLO,  344          /* left physical flux                               */
    .set FRO,  384          /* right physical flux                              */
    .set TINYV,424
    .set SDENS,432
    .set SPRES,440
    .set CVISCV,448
    .set COEF, 456
    .set SLL,  464
    .set SRL,  472
    .set SLR,  480
    .set SRR,  488
    .set SLV,  496
    .set SRV,  504
    .set QSV,  512
    .set PSV,  520

/* ---------------------------------------------------------------- */
/* per-side Riemann precompute: sound speed, conserved vector,       */
/* physical flux, Davis wave speed candidates                        */
/* ---------------------------------------------------------------- */
    .macro SIDEPREP br, bo, Uo, Fo, Slo, Sro
    vmovsd  \bo+0(\br),%xmm0            /* rho */
    vmovsd  \bo+8(\br),%xmm1            /* u   */
    vmovsd  \bo+16(\br),%xmm2           /* v   */
    vmovsd  \bo+24(\br),%xmm3           /* w   */
    vmovsd  \bo+32(\br),%xmm4           /* p   */
    vmovsd  \bo+40(\br),%xmm5           /* g   */
    vmovsd  \bo+48(\br),%xmm6           /* eint per volume */
    vmulsd  %xmm4,%xmm5,%xmm7
    vdivsd  %xmm0,%xmm7,%xmm7
    vsqrtsd %xmm7,%xmm7,%xmm7           /* c = sqrt(g p / rho) */
    vmulsd  %xmm1,%xmm1,%xmm8
    vmulsd  %xmm2,%xmm2,%xmm9
    vaddsd  %xmm9,%xmm8,%xmm8
    vmulsd  %xmm3,%xmm3,%xmm9
    vaddsd  %xmm9,%xmm8,%xmm8           /* u^2+v^2+w^2 */
    vmulsd  %xmm0,%xmm8,%xmm8
    vmulsd  CHALF(%rip),%xmm8,%xmm8
    vaddsd  %xmm6,%xmm8,%xmm8           /* E */
    vmovsd  %xmm0,\Uo+0(%rsp)
    vmulsd  %xmm1,%xmm0,%xmm9           /* rho u */
    vmovsd  %xmm9,\Uo+8(%rsp)
    vmulsd  %xmm2,%xmm0,%xmm10
    vmovsd  %xmm10,\Uo+16(%rsp)
    vmulsd  %xmm3,%xmm0,%xmm10
    vmovsd  %xmm10,\Uo+24(%rsp)
    vmovsd  %xmm8,\Uo+32(%rsp)
    vmovsd  %xmm9,\Fo+0(%rsp)
    vmulsd  %xmm1,%xmm9,%xmm10
    vaddsd  %xmm4,%xmm10,%xmm10
    vmovsd  %xmm10,\Fo+8(%rsp)
    vmulsd  %xmm2,%xmm9,%xmm10
    vmovsd  %xmm10,\Fo+16(%rsp)
    vmulsd  %xmm3,%xmm9,%xmm10
    vmovsd  %xmm10,\Fo+24(%rsp)
    vaddsd  %xmm4,%xmm8,%xmm10
    vmulsd  %xmm1,%xmm10,%xmm10
    vmovsd  %xmm10,\Fo+32(%rsp)
    vsubsd  %xmm7,%xmm1,%xmm10
    vmovsd  %xmm10,\Slo(%rsp)
    vaddsd  %xmm7,%xmm1,%xmm10
    vmovsd  %xmm10,\Sro(%rsp)
    .endm

/* zero-flux test: 0 < x < tiny  (xmm14 = 0.0, xmm15 = tiny) */
    .macro ZCHK mem
    vmovsd  \mem,%xmm0
    vcomisd %xmm14,%xmm0
    jbe     9f
    vcomisd %xmm15,%xmm0
    jae     9f
    jmp     .Lzeroflux
9:
    .endm

    .text
    .globl spark_faceflux
    .type   spark_faceflux, @function
spark_faceflux:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $584,%rsp

    mov     %rdi,%r12                   /* n            */
    lea     224(%rsi),%r13              /* &cell 0      */
    mov     %rdx,%r14                   /* shock        */
    mov     %rcx,%rbp                   /* hybrid       */
    mov     %r8,%r15                    /* flux         */
    vmovsd  %xmm0,TINYV(%rsp)
    vmovsd  %xmm1,SDENS(%rsp)
    vmovsd  %xmm2,SPRES(%rsp)
    vmovsd  %xmm3,CVISCV(%rsp)

    lea     BUFA(%rsp),%r10             /* current cell recon   */
    lea     BUFB(%rsp),%r11             /* previous cell recon  */
    mov     $-1,%rbx                    /* c = -1               */

/* ================================================================ */
.Lcell_loop:
    /* rax = 56*c  (= 7 doubles per cell), computed as (c*8 - c)*8 */
    lea     0(,%rbx,8),%rax
    sub     %rbx,%rax                   /* 7*c */
    shl     $3,%rax                     /* 56*c */
    add     %r13,%rax
    mov     %rax,%rcx                   /* rcx = &cell c */

/* ---------------- step 1: flattening coefficient ---------------- */
    sub     $56,%rax                    /* rax = &cell j, j = c-1 */
    vmovsd  CONE(%rip),%xmm7            /* running minimum = 1 */
    mov     $3,%r9d
.Lflat:
    vmovsd  64(%rax),%xmm4              /* u[j+1] */
    vcomisd -48(%rax),%xmm4             /* vs u[j-1] */
    jae     .Lflat_next                 /* not compressing -> value 1 */
    vmovsd  88(%rax),%xmm0              /* p[j+1] */
    vsubsd  -24(%rax),%xmm0,%xmm0       /* - p[j-1] */
    vandpd  CABS(%rip),%xmm0,%xmm0      /* d */
    vmovsd  144(%rax),%xmm1             /* p[j+2] */
    vsubsd  -80(%rax),%xmm1,%xmm1       /* - p[j-2] */
    vandpd  CABS(%rip),%xmm1,%xmm1
    vmaxsd  CE99(%rip),%xmm1,%xmm1
    vdivsd  %xmm1,%xmm0,%xmm2           /* beta */
    vmovsd  40(%rax),%xmm3              /* gamma[j] */
    vmulsd  32(%rax),%xmm3,%xmm3        /* * p[j]   */
    vdivsd  %xmm3,%xmm0,%xmm3           /* z */
    vmovsd  C085(%rip),%xmm1
    vsubsd  %xmm2,%xmm1,%xmm1
    vdivsd  CD01(%rip),%xmm1,%xmm1      /* (0.85-beta)/(0.85-0.75) */
    vxorpd  %xmm5,%xmm5,%xmm5
    vmaxsd  %xmm5,%xmm1,%xmm1
    vminsd  CONE(%rip),%xmm1,%xmm1      /* clamped to 0..1 */
    vmovsd  C075(%rip),%xmm6
    vsubsd  %xmm3,%xmm6,%xmm6
    vaddsd  %xmm6,%xmm6,%xmm6           /* /(0.75-0.25) */
    vminsd  CONE(%rip),%xmm6,%xmm6      /* capped at 1 */
    vmaxsd  %xmm6,%xmm1,%xmm1
    vminsd  %xmm1,%xmm7,%xmm7
.Lflat_next:
    add     $56,%rax
    dec     %r9d
    jnz     .Lflat
    vmovsd  %xmm7,COEF(%rsp)

/* ---------------- step 2: WENO-Z reconstruction ----------------- */
    lea     -112(%rcx),%rax             /* &cell c-2 */
    xor     %r9d,%r9d                   /* variable byte offset */
.Lweno_v:
    vmovsd  (%rax,%r9),%xmm0            /* s0 */
    vmovsd  56(%rax,%r9),%xmm1          /* s1 */
    vmovsd  112(%rax,%r9),%xmm2         /* s2 */
    vmovsd  168(%rax,%r9),%xmm3         /* s3 */
    vmovsd  224(%rax,%r9),%xmm4         /* s4 */

    /* b1 */
    vaddsd  %xmm1,%xmm1,%xmm5
    vsubsd  %xmm5,%xmm0,%xmm6
    vaddsd  %xmm2,%xmm6,%xmm6           /* s0-2s1+s2 */
    vmulsd  C4(%rip),%xmm1,%xmm7
    vsubsd  %xmm7,%xmm0,%xmm7
    vmulsd  C3(%rip),%xmm2,%xmm8
    vaddsd  %xmm8,%xmm7,%xmm7           /* s0-4s1+3s2 */
    vmulsd  %xmm6,%xmm6,%xmm6
    vmulsd  C1312(%rip),%xmm6,%xmm6
    vmulsd  %xmm7,%xmm7,%xmm7
    vmulsd  C025(%rip),%xmm7,%xmm7
    vaddsd  %xmm7,%xmm6,%xmm9           /* b1 */
    /* b2 */
    vaddsd  %xmm2,%xmm2,%xmm5
    vsubsd  %xmm5,%xmm1,%xmm6
    vaddsd  %xmm3,%xmm6,%xmm6           /* s1-2s2+s3 */
    vsubsd  %xmm3,%xmm1,%xmm7           /* s1-s3 */
    vmulsd  %xmm6,%xmm6,%xmm6
    vmulsd  C1312(%rip),%xmm6,%xmm6
    vmulsd  %xmm7,%xmm7,%xmm7
    vmulsd  C025(%rip),%xmm7,%xmm7
    vaddsd  %xmm7,%xmm6,%xmm10          /* b2 */
    /* b3 */
    vaddsd  %xmm3,%xmm3,%xmm5
    vsubsd  %xmm5,%xmm2,%xmm6
    vaddsd  %xmm4,%xmm6,%xmm6           /* s2-2s3+s4 */
    vmulsd  C3(%rip),%xmm2,%xmm7
    vmulsd  C4(%rip),%xmm3,%xmm8
    vsubsd  %xmm8,%xmm7,%xmm7
    vaddsd  %xmm4,%xmm7,%xmm7           /* 3s2-4s3+s4 */
    vmulsd  %xmm6,%xmm6,%xmm6
    vmulsd  C1312(%rip),%xmm6,%xmm6
    vmulsd  %xmm7,%xmm7,%xmm7
    vmulsd  C025(%rip),%xmm7,%xmm7
    vaddsd  %xmm7,%xmm6,%xmm11          /* b3 */

    /* tau and c_k */
    vsubsd  %xmm11,%xmm9,%xmm5
    vandpd  CABS(%rip),%xmm5,%xmm5      /* tau */
    vaddsd  CE36(%rip),%xmm9,%xmm6
    vdivsd  %xmm6,%xmm5,%xmm12
    vaddsd  CONE(%rip),%xmm12,%xmm12    /* c1 */
    vaddsd  CE36(%rip),%xmm10,%xmm6
    vdivsd  %xmm6,%xmm5,%xmm13
    vaddsd  CONE(%rip),%xmm13,%xmm13    /* c2 */
    vaddsd  CE36(%rip),%xmm11,%xmm6
    vdivsd  %xmm6,%xmm5,%xmm14
    vaddsd  CONE(%rip),%xmm14,%xmm14    /* c3 */

    vmulsd  C06(%rip),%xmm13,%xmm13     /* 0.6 c2 (shared weight) */

    /* ---- right-face value ---- */
    vmulsd  C01(%rip),%xmm12,%xmm15     /* 0.1 c1 */
    vmulsd  C03(%rip),%xmm14,%xmm11     /* 0.3 c3 */
    vaddsd  %xmm13,%xmm15,%xmm10
    vaddsd  %xmm11,%xmm10,%xmm10        /* sum */
    vaddsd  %xmm0,%xmm0,%xmm5
    vmulsd  C7(%rip),%xmm1,%xmm6
    vsubsd  %xmm6,%xmm5,%xmm5
    vmulsd  C11(%rip),%xmm2,%xmm6
    vaddsd  %xmm6,%xmm5,%xmm5           /* 2s0-7s1+11s2 */
    vmulsd  %xmm15,%xmm5,%xmm9
    vmulsd  C5(%rip),%xmm2,%xmm5
    vsubsd  %xmm1,%xmm5,%xmm5
    vaddsd  %xmm3,%xmm3,%xmm6
    vaddsd  %xmm6,%xmm5,%xmm5           /* -s1+5s2+2s3 */
    vmulsd  %xmm13,%xmm5,%xmm5
    vaddsd  %xmm5,%xmm9,%xmm9
    vaddsd  %xmm2,%xmm2,%xmm5
    vmulsd  C5(%rip),%xmm3,%xmm6
    vaddsd  %xmm6,%xmm5,%xmm5
    vsubsd  %xmm4,%xmm5,%xmm5           /* 2s2+5s3-s4 */
    vmulsd  %xmm11,%xmm5,%xmm5
    vaddsd  %xmm5,%xmm9,%xmm9
    vmulsd  C6(%rip),%xmm10,%xmm10
    vdivsd  %xmm10,%xmm9,%xmm9          /* right */

    /* ---- left-face value ---- */
    vmulsd  C03(%rip),%xmm12,%xmm15     /* 0.3 c1 */
    vmulsd  C01(%rip),%xmm14,%xmm11     /* 0.1 c3 */
    vaddsd  %xmm13,%xmm15,%xmm10
    vaddsd  %xmm11,%xmm10,%xmm10
    vmulsd  C5(%rip),%xmm1,%xmm5
    vsubsd  %xmm0,%xmm5,%xmm5
    vaddsd  %xmm2,%xmm2,%xmm6
    vaddsd  %xmm6,%xmm5,%xmm5           /* -s0+5s1+2s2 */
    vmulsd  %xmm15,%xmm5,%xmm8
    vaddsd  %xmm1,%xmm1,%xmm5
    vmulsd  C5(%rip),%xmm2,%xmm6
    vaddsd  %xmm6,%xmm5,%xmm5
    vsubsd  %xmm3,%xmm5,%xmm5           /* 2s1+5s2-s3 */
    vmulsd  %xmm13,%xmm5,%xmm5
    vaddsd  %xmm5,%xmm8,%xmm8
    vmulsd  C11(%rip),%xmm2,%xmm5
    vmulsd  C7(%rip),%xmm3,%xmm6
    vsubsd  %xmm6,%xmm5,%xmm5
    vaddsd  %xmm4,%xmm4,%xmm6
    vaddsd  %xmm6,%xmm5,%xmm5           /* 11s2-7s3+2s4 */
    vmulsd  %xmm11,%xmm5,%xmm5
    vaddsd  %xmm5,%xmm8,%xmm8
    vmulsd  C6(%rip),%xmm10,%xmm10
    vdivsd  %xmm10,%xmm8,%xmm8          /* left */

    /* ---- blend with flattening coefficient ---- */
    vmovsd  COEF(%rsp),%xmm7
    vmovsd  CONE(%rip),%xmm6
    vsubsd  %xmm7,%xmm6,%xmm6
    vmulsd  %xmm2,%xmm6,%xmm6           /* (1-coef)*s2 */
    vmulsd  %xmm7,%xmm9,%xmm9
    vaddsd  %xmm6,%xmm9,%xmm9
    vmulsd  %xmm7,%xmm8,%xmm8
    vaddsd  %xmm6,%xmm8,%xmm8

    /* ---- monotonicity check ---- */
    vsubsd  %xmm2,%xmm9,%xmm5
    vsubsd  %xmm8,%xmm2,%xmm6
    vmulsd  %xmm6,%xmm5,%xmm5
    vxorpd  %xmm6,%xmm6,%xmm6
    vcomisd %xmm6,%xmm5
    ja      .Lweno_keep
    vmovapd %xmm2,%xmm9
    vmovapd %xmm2,%xmm8
.Lweno_keep:
    vmovsd  %xmm9,(%r10,%r9)            /* right state */
    vmovsd  %xmm8,56(%r10,%r9)          /* left state  */
    add     $8,%r9
    cmp     $56,%r9
    jb      .Lweno_v

    /* floors on density and pressure of both face states */
    vmovsd  (%r10),%xmm0
    vmaxsd  SDENS(%rsp),%xmm0,%xmm0
    vmovsd  %xmm0,(%r10)
    vmovsd  56(%r10),%xmm0
    vmaxsd  SDENS(%rsp),%xmm0,%xmm0
    vmovsd  %xmm0,56(%r10)
    vmovsd  32(%r10),%xmm0
    vmaxsd  SPRES(%rsp),%xmm0,%xmm0
    vmovsd  %xmm0,32(%r10)
    vmovsd  88(%r10),%xmm0
    vmaxsd  SPRES(%rsp),%xmm0,%xmm0
    vmovsd  %xmm0,88(%r10)

    test    %rbx,%rbx
    js      .Lno_face                   /* cell -1: no face yet */

/* ---------------- step 3: Riemann solver at face c -------------- */
    /* left state  = right part of previous buffer : (%r11)         */
    /* right state = left  part of current buffer  : 56(%r10)       */
    vxorpd  %xmm14,%xmm14,%xmm14
    vmovsd  TINYV(%rsp),%xmm15
    ZCHK    (%r11)
    ZCHK    32(%r11)
    ZCHK    56(%r10)
    ZCHK    88(%r10)

    SIDEPREP %r11, 0,  ULO, FLO, SLL, SRL
    SIDEPREP %r10, 56, URO, FRO, SLR, SRR

    vmovsd  SLL(%rsp),%xmm0
    vminsd  SLR(%rsp),%xmm0,%xmm0
    vmovsd  %xmm0,SLV(%rsp)             /* SL */
    vmovsd  SRL(%rsp),%xmm2
    vmaxsd  SRR(%rsp),%xmm2,%xmm2
    vmovsd  %xmm2,SRV(%rsp)             /* SR */

    test    %rbp,%rbp
    jz      .Lhllc
    mov     (%r14,%rbx,8),%rax          /* shock[c]   -> cell c-1 */
    or      8(%r14,%rbx,8),%rax         /* shock[c+1] -> cell c   */
    jz      .Lhllc

/* ------------------------ HLL branch --------------------------- */
    vxorpd  %xmm1,%xmm1,%xmm1
    vcomisd %xmm1,%xmm0
    ja      .Lcopy_FL                   /* SL > 0 */
    vcomisd %xmm1,%xmm2
    jb      .Lcopy_FR                   /* SR < 0 */
    vsubsd  %xmm0,%xmm2,%xmm3           /* SR - SL */
    vmulsd  %xmm0,%xmm2,%xmm4           /* SR * SL */
    xor     %eax,%eax
.Lhll_loop:
    vmovsd  FLO(%rsp,%rax),%xmm5
    vmulsd  %xmm2,%xmm5,%xmm5
    vmovsd  FRO(%rsp,%rax),%xmm6
    vmulsd  %xmm0,%xmm6,%xmm6
    vsubsd  %xmm6,%xmm5,%xmm5
    vmovsd  URO(%rsp,%rax),%xmm6
    vsubsd  ULO(%rsp,%rax),%xmm6,%xmm6
    vmulsd  %xmm4,%xmm6,%xmm6
    vaddsd  %xmm6,%xmm5,%xmm5
    vdivsd  %xmm3,%xmm5,%xmm5
    vmovsd  %xmm5,FTMP(%rsp,%rax)
    add     $8,%rax
    cmp     $40,%rax
    jb      .Lhll_loop
    jmp     .Lvisc

/* ------------------------ HLLC branch -------------------------- */
.Lhllc:
    vxorpd  %xmm1,%xmm1,%xmm1
    vcomisd %xmm1,%xmm0
    jae     .Lcopy_FL                   /* SL >= 0 */
    vmovsd  56(%r10),%xmm3              /* rhoR */
    vmovsd  64(%r10),%xmm4              /* uR   */
    vsubsd  %xmm4,%xmm2,%xmm5
    vmulsd  %xmm3,%xmm5,%xmm5           /* AR = rhoR(SR-uR) */
    vmovsd  (%r11),%xmm6                /* rhoL */
    vmovsd  8(%r11),%xmm7               /* uL   */
    vsubsd  %xmm7,%xmm0,%xmm8
    vmulsd  %xmm6,%xmm8,%xmm8           /* AL = rhoL(SL-uL) */
    vmulsd  %xmm4,%xmm5,%xmm9
    vmulsd  %xmm7,%xmm8,%xmm10
    vsubsd  %xmm10,%xmm9,%xmm9
    vaddsd  32(%r11),%xmm9,%xmm9        /* + pL */
    vsubsd  88(%r10),%xmm9,%xmm9        /* - pR */
    vsubsd  %xmm8,%xmm5,%xmm11          /* AR - AL */
    vdivsd  %xmm11,%xmm9,%xmm9          /* qs */
    vsubsd  %xmm7,%xmm9,%xmm12
    vmulsd  %xmm8,%xmm12,%xmm12
    vaddsd  32(%r11),%xmm12,%xmm12      /* ps */
    vmovsd  %xmm9,QSV(%rsp)
    vmovsd  %xmm12,PSV(%rsp)
    vcomisd %xmm1,%xmm9
    jae     .Lstar_left                 /* qs >= 0 */
    vcomisd %xmm1,%xmm2
    jb      .Lcopy_FR                   /* SR < 0 */
    /* right star state */
    vmovsd  SRV(%rsp),%xmm15
    lea     56(%r10),%rax
    mov     $URO,%edi
    mov     $FRO,%esi
    jmp     .Lstar
.Lstar_left:
    vmovsd  SLV(%rsp),%xmm15
    mov     %r11,%rax
    mov     $ULO,%edi
    mov     $FLO,%esi
.Lstar:
    vmovsd  QSV(%rsp),%xmm0             /* qs */
    vmovsd  PSV(%rsp),%xmm1             /* ps */
    vsubsd  %xmm0,%xmm15,%xmm2          /* S - qs */
    vmovsd  (%rax),%xmm3                /* rho */
    vmovsd  8(%rax),%xmm4               /* u   */
    vsubsd  %xmm4,%xmm15,%xmm5
    vdivsd  %xmm2,%xmm5,%xmm5           /* r */
    vmulsd  %xmm3,%xmm5,%xmm6           /* rho r        */
    vmulsd  %xmm0,%xmm6,%xmm7           /* rho r qs     */
    vmovsd  16(%rax),%xmm8
    vmulsd  %xmm6,%xmm8,%xmm8           /* rho r v      */
    vmovsd  24(%rax),%xmm9
    vmulsd  %xmm6,%xmm9,%xmm9           /* rho r w      */
    vmovsd  32(%rsp,%rdi),%xmm10        /* E */
    vmulsd  %xmm5,%xmm10,%xmm10
    vmulsd  %xmm0,%xmm1,%xmm11          /* ps qs */
    vmovsd  32(%rax),%xmm12             /* p */
    vmulsd  %xmm4,%xmm12,%xmm12         /* p u */
    vsubsd  %xmm12,%xmm11,%xmm11
    vdivsd  %xmm2,%xmm11,%xmm11
    vaddsd  %xmm11,%xmm10,%xmm10        /* star energy */
    /* flux = F + S*(star - U) */
    vsubsd  (%rsp,%rdi),%xmm6,%xmm6
    vmulsd  %xmm15,%xmm6,%xmm6
    vaddsd  (%rsp,%rsi),%xmm6,%xmm6
    vmovsd  %xmm6,FTMP+0(%rsp)
    vsubsd  8(%rsp,%rdi),%xmm7,%xmm7
    vmulsd  %xmm15,%xmm7,%xmm7
    vaddsd  8(%rsp,%rsi),%xmm7,%xmm7
    vmovsd  %xmm7,FTMP+8(%rsp)
    vsubsd  16(%rsp,%rdi),%xmm8,%xmm8
    vmulsd  %xmm15,%xmm8,%xmm8
    vaddsd  16(%rsp,%rsi),%xmm8,%xmm8
    vmovsd  %xmm8,FTMP+16(%rsp)
    vsubsd  24(%rsp,%rdi),%xmm9,%xmm9
    vmulsd  %xmm15,%xmm9,%xmm9
    vaddsd  24(%rsp,%rsi),%xmm9,%xmm9
    vmovsd  %xmm9,FTMP+24(%rsp)
    vsubsd  32(%rsp,%rdi),%xmm10,%xmm10
    vmulsd  %xmm15,%xmm10,%xmm10
    vaddsd  32(%rsp,%rsi),%xmm10,%xmm10
    vmovsd  %xmm10,FTMP+32(%rsp)
    jmp     .Lvisc

.Lcopy_FL:
    xor     %eax,%eax
.Lcfl:
    vmovsd  FLO(%rsp,%rax),%xmm5
    vmovsd  %xmm5,FTMP(%rsp,%rax)
    add     $8,%rax
    cmp     $40,%rax
    jb      .Lcfl
    jmp     .Lvisc

.Lcopy_FR:
    xor     %eax,%eax
.Lcfr:
    vmovsd  FRO(%rsp,%rax),%xmm5
    vmovsd  %xmm5,FTMP(%rsp,%rax)
    add     $8,%rax
    cmp     $40,%rax
    jb      .Lcfr
    jmp     .Lvisc

.Lzeroflux:
    vxorpd  %xmm5,%xmm5,%xmm5
    vmovsd  %xmm5,FTMP+0(%rsp)
    vmovsd  %xmm5,FTMP+8(%rsp)
    vmovsd  %xmm5,FTMP+16(%rsp)
    vmovsd  %xmm5,FTMP+24(%rsp)
    vmovsd  %xmm5,FTMP+32(%rsp)

/* ---------------- step 4: artificial viscosity ------------------ */
.Lvisc:
    lea     (%rbx,%rbx,4),%rdx
    shl     $3,%rdx
    add     %r15,%rdx                   /* &flux[5*c] */
    /* A = cell c-1 (rcx-56), B = cell c (rcx) */
    vmovsd  -48(%rcx),%xmm0             /* uA */
    vsubsd  8(%rcx),%xmm0,%xmm0         /* uA - uB */
    vxorpd  %xmm1,%xmm1,%xmm1
    vmaxsd  %xmm1,%xmm0,%xmm0
    vmulsd  CVISCV(%rsp),%xmm0,%xmm0    /* nu */
    vmovsd  -56(%rcx),%xmm1             /* rhoA */
    vmovsd  (%rcx),%xmm2                /* rhoB */
    /* mass */
    vsubsd  %xmm2,%xmm1,%xmm3
    vmulsd  %xmm0,%xmm3,%xmm3
    vaddsd  FTMP+0(%rsp),%xmm3,%xmm3
    vmovsd  %xmm3,0(%rdx)
    /* x-momentum */
    vmovsd  -48(%rcx),%xmm3
    vmulsd  %xmm1,%xmm3,%xmm3
    vmovsd  8(%rcx),%xmm4
    vmulsd  %xmm2,%xmm4,%xmm4
    vsubsd  %xmm4,%xmm3,%xmm3
    vmulsd  %xmm0,%xmm3,%xmm3
    vaddsd  FTMP+8(%rsp),%xmm3,%xmm3
    vmovsd  %xmm3,8(%rdx)
    /* y-momentum */
    vmovsd  -40(%rcx),%xmm3
    vmulsd  %xmm1,%xmm3,%xmm3
    vmovsd  16(%rcx),%xmm4
    vmulsd  %xmm2,%xmm4,%xmm4
    vsubsd  %xmm4,%xmm3,%xmm3
    vmulsd  %xmm0,%xmm3,%xmm3
    vaddsd  FTMP+16(%rsp),%xmm3,%xmm3
    vmovsd  %xmm3,16(%rdx)
    /* z-momentum */
    vmovsd  -32(%rcx),%xmm3
    vmulsd  %xmm1,%xmm3,%xmm3
    vmovsd  24(%rcx),%xmm4
    vmulsd  %xmm2,%xmm4,%xmm4
    vsubsd  %xmm4,%xmm3,%xmm3
    vmulsd  %xmm0,%xmm3,%xmm3
    vaddsd  FTMP+24(%rsp),%xmm3,%xmm3
    vmovsd  %xmm3,24(%rdx)
    /* energy */
    vmovsd  -48(%rcx),%xmm3
    vmulsd  %xmm3,%xmm3,%xmm3
    vmovsd  -40(%rcx),%xmm4
    vmulsd  %xmm4,%xmm4,%xmm4
    vaddsd  %xmm4,%xmm3,%xmm3
    vmovsd  -32(%rcx),%xmm4
    vmulsd  %xmm4,%xmm4,%xmm4
    vaddsd  %xmm4,%xmm3,%xmm3
    vmulsd  %xmm1,%xmm3,%xmm3
    vmulsd  CHALF(%rip),%xmm3,%xmm3
    vaddsd  -8(%rcx),%xmm3,%xmm3        /* consA energy */
    vmovsd  8(%rcx),%xmm4
    vmulsd  %xmm4,%xmm4,%xmm4
    vmovsd  16(%rcx),%xmm5
    vmulsd  %xmm5,%xmm5,%xmm5
    vaddsd  %xmm5,%xmm4,%xmm4
    vmovsd  24(%rcx),%xmm5
    vmulsd  %xmm5,%xmm5,%xmm5
    vaddsd  %xmm5,%xmm4,%xmm4
    vmulsd  %xmm2,%xmm4,%xmm4
    vmulsd  CHALF(%rip),%xmm4,%xmm4
    vaddsd  48(%rcx),%xmm4,%xmm4        /* consB energy */
    vsubsd  %xmm4,%xmm3,%xmm3
    vmulsd  %xmm0,%xmm3,%xmm3
    vaddsd  FTMP+32(%rsp),%xmm3,%xmm3
    vmovsd  %xmm3,32(%rdx)

.Lno_face:
    xchg    %r10,%r11                   /* current becomes previous */
    inc     %rbx
    cmp     %r12,%rbx
    jle     .Lcell_loop

    add     $584,%rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   spark_faceflux, .-spark_faceflux
    .section .note.GNU-stack,"",@progbits
