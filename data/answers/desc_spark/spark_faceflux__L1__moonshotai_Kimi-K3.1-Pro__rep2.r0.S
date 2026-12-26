/* Stack-frame layout.  All states use the same seven-double layout as q. */
        .equ    TINY,       -48
        .equ    SMALLDENS,  -56
        .equ    SMALLPRES,  -64
        .equ    CVISC,      -72
        .equ    HYBRID,     -80
        .equ    FLAT,       -88

        .equ    PREV_R,     -160
        .equ    CUR_L,      -224
        .equ    CUR_R,      -288
        .equ    FOUT,       -336

        .equ    UL,         -400
        .equ    UR,         -448
        .equ    FL,         -496
        .equ    FR,         -544
        .equ    US,         -592
        .equ    CA,         -640
        .equ    CB,         -688

        .equ    S0,         -696
        .equ    S1,         -704
        .equ    S2,         -712
        .equ    S3,         -720
        .equ    S4,         -728
        .equ    B1,         -736
        .equ    B2,         -744
        .equ    B3,         -752
        .equ    C1,         -760
        .equ    C2,         -768
        .equ    C3,         -776
        .equ    R1,         -784
        .equ    R2,         -792
        .equ    R3,         -800
        .equ    L1,         -808
        .equ    L2,         -816
        .equ    L3,         -824

        .equ    CL,         -832
        .equ    CR,         -840
        .equ    SL,         -848
        .equ    SR,         -856
        .equ    QS,         -864
        .equ    PS,         -872
        .equ    SS,         -880
        .equ    DD,         -888
        .equ    NU,         -896
        .equ    RVAL,       -912
        .equ    LVAL,       -920

/* Construct U and the corresponding physical flux from a primitive state. */
        .macro  MAKE_STATE st, up, fp
        movsd   0(\st), %xmm0           /* rho */
        movsd   8(\st), %xmm1           /* u */
        movsd   16(\st), %xmm2          /* v */
        movsd   24(\st), %xmm3          /* w */
        movsd   32(\st), %xmm4          /* p */
        movsd   48(\st), %xmm5          /* re */

        movsd   %xmm0, 0(\up)

        movsd   %xmm0, %xmm6
        mulsd   %xmm1, %xmm6            /* rho*u */
        movsd   %xmm6, 8(\up)
        movsd   %xmm6, 0(\fp)

        movsd   %xmm0, %xmm7
        mulsd   %xmm2, %xmm7
        movsd   %xmm7, 16(\up)

        movsd   %xmm0, %xmm8
        mulsd   %xmm3, %xmm8
        movsd   %xmm8, 24(\up)

        movsd   %xmm1, %xmm9
        mulsd   %xmm1, %xmm9
        movsd   %xmm2, %xmm10
        mulsd   %xmm2, %xmm10
        addsd   %xmm10, %xmm9
        movsd   %xmm3, %xmm11
        mulsd   %xmm3, %xmm11
        addsd   %xmm11, %xmm9

        movsd   %xmm0, %xmm12
        mulsd   .Lhalf(%rip), %xmm12
        mulsd   %xmm9, %xmm12
        addsd   %xmm5, %xmm12           /* total energy */
        movsd   %xmm12, 32(\up)

        movsd   %xmm6, %xmm13
        mulsd   %xmm1, %xmm13
        addsd   %xmm4, %xmm13
        movsd   %xmm13, 8(\fp)

        movsd   %xmm6, %xmm13
        mulsd   %xmm2, %xmm13
        movsd   %xmm13, 16(\fp)

        movsd   %xmm6, %xmm13
        mulsd   %xmm3, %xmm13
        movsd   %xmm13, 24(\fp)

        movsd   %xmm12, %xmm13
        addsd   %xmm4, %xmm13
        mulsd   %xmm1, %xmm13
        movsd   %xmm13, 32(\fp)
        .endm

/* Construct the conserved variables from a primitive q state. */
        .macro  MAKE_CONS st, cp
        movsd   0(\st), %xmm0
        movsd   8(\st), %xmm1
        movsd   16(\st), %xmm2
        movsd   24(\st), %xmm3
        movsd   48(\st), %xmm4

        movsd   %xmm0, 0(\cp)

        movsd   %xmm0, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, 8(\cp)

        movsd   %xmm0, %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm5, 16(\cp)

        movsd   %xmm0, %xmm5
        mulsd   %xmm3, %xmm5
        movsd   %xmm5, 24(\cp)

        movsd   %xmm1, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm2, %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm3, %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5

        mulsd   .Lhalf(%rip), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   %xmm4, %xmm0
        movsd   %xmm0, 32(\cp)
        .endm

        .macro  COPY5 src, dst
        movsd   \src(%rbp), %xmm0
        movsd   %xmm0, \dst(%rbp)
        movsd   \src+8(%rbp), %xmm0
        movsd   %xmm0, \dst+8(%rbp)
        movsd   \src+16(%rbp), %xmm0
        movsd   %xmm0, \dst+16(%rbp)
        movsd   \src+24(%rbp), %xmm0
        movsd   %xmm0, \dst+24(%rbp)
        movsd   \src+32(%rbp), %xmm0
        movsd   %xmm0, \dst+32(%rbp)
        .endm

        .macro  TEST_SMALL base, off
        movsd   \off(\base), %xmm0
        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        jbe     .Lsmall_done_\@
        comisd  TINY(%rbp), %xmm0
        jb      .Lzero_flux
.Lsmall_done_\@:
        .endm

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $1024, %rsp

        movq    %rdi, %r12              /* n */
        movq    %rsi, %r13              /* q */
        movq    %rdx, %r14              /* shock */
        movq    %rcx, HYBRID(%rbp)
        movq    %r8, %r15               /* flux */
        movsd   %xmm0, TINY(%rbp)
        movsd   %xmm1, SMALLDENS(%rbp)
        movsd   %xmm2, SMALLPRES(%rbp)
        movsd   %xmm3, CVISC(%rbp)

        movq    $-1, %rbx               /* current cell c */

.Lcell_loop:
        /* r9 = address of primitive cell c. */
        leaq    4(%rbx), %rax
        imulq   $56, %rax, %rax
        leaq    (%r13,%rax), %r9

        /* Flattening coefficient for cell c. */
        movsd   .Lone(%rip), %xmm15     /* m = 1 */
        leaq    -56(%r9), %rdi          /* primitive cell j=c-1 */
        movl    $3, %ecx

.Lflat_loop:
        /* d1 = abs(p[j+1]-p[j-1]). */
        movsd   88(%rdi), %xmm0
        subsd   -24(%rdi), %xmm0
        andpd   .Labsmask(%rip), %xmm0

        /* d2 = abs(p[j+2]-p[j-2]). */
        movsd   144(%rdi), %xmm1
        subsd   -80(%rdi), %xmm1
        andpd   .Labsmask(%rip), %xmm1

        movsd   %xmm1, %xmm2
        maxsd   .Lbeta_eps(%rip), %xmm2
        movsd   %xmm0, %xmm3
        divsd   %xmm2, %xmm3            /* beta */

        movsd   40(%rdi), %xmm2
        mulsd   32(%rdi), %xmm2
        movsd   %xmm0, %xmm4
        divsd   %xmm2, %xmm4            /* z */

        /* g = max(0,min(1,(0.85-beta)/(0.85-0.75))). */
        movsd   .L085(%rip), %xmm5
        subsd   %xmm3, %xmm5
        movsd   .L085(%rip), %xmm2
        subsd   .L075(%rip), %xmm2
        divsd   %xmm2, %xmm5
        movsd   .Lone(%rip), %xmm6
        minsd   %xmm6, %xmm5
        xorpd   %xmm6, %xmm6
        maxsd   %xmm6, %xmm5

        /* Test whether u[j+1] < u[j-1]. */
        movsd   64(%rdi), %xmm6
        comisd  -48(%rdi), %xmm6
        jb      .Lflat_decreasing
        movsd   .Lone(%rip), %xmm5
        jmp     .Lflat_update

.Lflat_decreasing:
        movsd   .L075(%rip), %xmm6
        subsd   %xmm4, %xmm6
        movsd   .L075(%rip), %xmm2
        subsd   .L025(%rip), %xmm2
        divsd   %xmm2, %xmm6
        movsd   .Lone(%rip), %xmm2
        minsd   %xmm2, %xmm6
        maxsd   %xmm6, %xmm5

.Lflat_update:
        minsd   %xmm5, %xmm15
        addq    $56, %rdi
        decl    %ecx
        jne     .Lflat_loop

        movsd   %xmm15, FLAT(%rbp)

        /* Reconstruct left and right states, one primitive variable at a time. */
        xorl    %r10d, %r10d            /* byte offset of variable k */

.Lweno_loop:
        movsd   -112(%r9,%r10,1), %xmm0
        movsd   %xmm0, S0(%rbp)
        movsd   -56(%r9,%r10,1), %xmm0
        movsd   %xmm0, S1(%rbp)
        movsd   0(%r9,%r10,1), %xmm0
        movsd   %xmm0, S2(%rbp)
        movsd   56(%r9,%r10,1), %xmm0
        movsd   %xmm0, S3(%rbp)
        movsd   112(%r9,%r10,1), %xmm0
        movsd   %xmm0, S4(%rbp)

        /* b1 */
        movsd   S0(%rbp), %xmm0
        movsd   S1(%rbp), %xmm1
        addsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        addsd   S2(%rbp), %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   .L13_12(%rip), %xmm0

        movsd   S0(%rbp), %xmm1
        movsd   S1(%rbp), %xmm2
        addsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm2            /* 4*s1 */
        subsd   %xmm2, %xmm1
        movsd   S2(%rbp), %xmm2
        addsd   S2(%rbp), %xmm2
        addsd   S2(%rbp), %xmm2         /* 3*s2 */
        addsd   %xmm2, %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   .Lquarter(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, B1(%rbp)

        /* b2 */
        movsd   S1(%rbp), %xmm0
        movsd   S2(%rbp), %xmm1
        addsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        addsd   S3(%rbp), %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   .L13_12(%rip), %xmm0

        movsd   S1(%rbp), %xmm1
        subsd   S3(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   .Lquarter(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, B2(%rbp)

        /* b3 */
        movsd   S2(%rbp), %xmm0
        movsd   S3(%rbp), %xmm1
        addsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        addsd   S4(%rbp), %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   .L13_12(%rip), %xmm0

        movsd   S2(%rbp), %xmm1
        addsd   S2(%rbp), %xmm1
        addsd   S2(%rbp), %xmm1         /* 3*s2 */
        movsd   S3(%rbp), %xmm2
        addsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm2            /* 4*s3 */
        subsd   %xmm2, %xmm1
        addsd   S4(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   .Lquarter(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, B3(%rbp)

        /* tau and the three smoothness cofactors ck. */
        movsd   B1(%rbp), %xmm15
        subsd   B3(%rbp), %xmm15
        andpd   .Labsmask(%rip), %xmm15

        movsd   B1(%rbp), %xmm1
        addsd   .Lweno_eps(%rip), %xmm1
        movsd   %xmm15, %xmm0
        divsd   %xmm1, %xmm0
        addsd   .Lone(%rip), %xmm0
        movsd   %xmm0, C1(%rbp)

        movsd   B2(%rbp), %xmm1
        addsd   .Lweno_eps(%rip), %xmm1
        movsd   %xmm15, %xmm0
        divsd   %xmm1, %xmm0
        addsd   .Lone(%rip), %xmm0
        movsd   %xmm0, C2(%rbp)

        movsd   B3(%rbp), %xmm1
        addsd   .Lweno_eps(%rip), %xmm1
        movsd   %xmm15, %xmm0
        divsd   %xmm1, %xmm0
        addsd   .Lone(%rip), %xmm0
        movsd   %xmm0, C3(%rbp)

        /* Right-biased stencil polynomials. */
        movsd   S0(%rbp), %xmm0
        addsd   %xmm0, %xmm0
        movsd   S1(%rbp), %xmm1
        mulsd   .Lseven(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movsd   S2(%rbp), %xmm1
        mulsd   .Leleven(%rip), %xmm1
        addsd   %xmm1, %xmm0
        divsd   .Lsix(%rip), %xmm0
        movsd   %xmm0, R1(%rbp)

        xorpd   %xmm0, %xmm0
        subsd   S1(%rbp), %xmm0
        movsd   S2(%rbp), %xmm1
        mulsd   .Lfive(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   S3(%rbp), %xmm1
        addsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        divsd   .Lsix(%rip), %xmm0
        movsd   %xmm0, R2(%rbp)

        movsd   S2(%rbp), %xmm0
        addsd   %xmm0, %xmm0
        movsd   S3(%rbp), %xmm1
        mulsd   .Lfive(%rip), %xmm1
        addsd   %xmm1, %xmm0
        subsd   S4(%rbp), %xmm0
        divsd   .Lsix(%rip), %xmm0
        movsd   %xmm0, R3(%rbp)

        /* Left-biased stencil polynomials. */
        xorpd   %xmm0, %xmm0
        subsd   S0(%rbp), %xmm0
        movsd   S1(%rbp), %xmm1
        mulsd   .Lfive(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   S2(%rbp), %xmm1
        addsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        divsd   .Lsix(%rip), %xmm0
        movsd   %xmm0, L1(%rbp)

        movsd   S1(%rbp), %xmm0
        addsd   %xmm0, %xmm0
        movsd   S2(%rbp), %xmm1
        mulsd   .Lfive(%rip), %xmm1
        addsd   %xmm1, %xmm0
        subsd   S3(%rbp), %xmm0
        divsd   .Lsix(%rip), %xmm0
        movsd   %xmm0, L2(%rbp)

        movsd   S2(%rbp), %xmm0
        mulsd   .Leleven(%rip), %xmm0
        movsd   S3(%rbp), %xmm1
        mulsd   .Lseven(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movsd   S4(%rbp), %xmm1
        addsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        divsd   .Lsix(%rip), %xmm0
        movsd   %xmm0, L3(%rbp)

        /* Right weights d=(0.1,0.6,0.3). */
        movsd   C1(%rbp), %xmm0
        mulsd   .Ld01(%rip), %xmm0
        movsd   C2(%rbp), %xmm1
        mulsd   .Ld06(%rip), %xmm1
        movsd   C3(%rbp), %xmm2
        mulsd   .Ld03(%rip), %xmm2
        movsd   %xmm0, %xmm3
        addsd   %xmm1, %xmm3
        addsd   %xmm2, %xmm3
        mulsd   R1(%rbp), %xmm0
        mulsd   R2(%rbp), %xmm1
        mulsd   R3(%rbp), %xmm2
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        divsd   %xmm3, %xmm0
        movsd   %xmm0, RVAL(%rbp)

        /* Left weights d=(0.3,0.6,0.1). */
        movsd   C1(%rbp), %xmm0
        mulsd   .Ld03(%rip), %xmm0
        movsd   C2(%rbp), %xmm1
        mulsd   .Ld06(%rip), %xmm1
        movsd   C3(%rbp), %xmm2
        mulsd   .Ld01(%rip), %xmm2
        movsd   %xmm0, %xmm3
        addsd   %xmm1, %xmm3
        addsd   %xmm2, %xmm3
        mulsd   L1(%rbp), %xmm0
        mulsd   L2(%rbp), %xmm1
        mulsd   L3(%rbp), %xmm2
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        divsd   %xmm3, %xmm0
        movsd   %xmm0, LVAL(%rbp)

        /* Flatten both reconstructed values. */
        movsd   FLAT(%rbp), %xmm4
        movsd   .Lone(%rip), %xmm5
        subsd   %xmm4, %xmm5

        movsd   RVAL(%rbp), %xmm0
        mulsd   %xmm4, %xmm0
        movsd   S2(%rbp), %xmm1
        mulsd   %xmm5, %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, RVAL(%rbp)

        movsd   LVAL(%rbp), %xmm0
        mulsd   %xmm4, %xmm0
        movsd   S2(%rbp), %xmm1
        mulsd   %xmm5, %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, LVAL(%rbp)

        /* Monotonicity safeguard. */
        movsd   RVAL(%rbp), %xmm0
        subsd   S2(%rbp), %xmm0
        movsd   S2(%rbp), %xmm1
        subsd   LVAL(%rbp), %xmm1
        mulsd   %xmm1, %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jbe     .Lreset_weno
        jmp     .Lstore_weno

.Lreset_weno:
        movsd   S2(%rbp), %xmm0
        movsd   %xmm0, RVAL(%rbp)
        movsd   %xmm0, LVAL(%rbp)

.Lstore_weno:
        movsd   RVAL(%rbp), %xmm0
        movsd   %xmm0, CUR_R(%rbp,%r10,1)
        movsd   LVAL(%rbp), %xmm0
        movsd   %xmm0, CUR_L(%rbp,%r10,1)

        addq    $8, %r10
        cmpq    $56, %r10
        jne     .Lweno_loop

        /* Density and pressure floors on both face states. */
        movsd   CUR_R(%rbp), %xmm0
        maxsd   SMALLDENS(%rbp), %xmm0
        movsd   %xmm0, CUR_R(%rbp)
        movsd   CUR_L(%rbp), %xmm0
        maxsd   SMALLDENS(%rbp), %xmm0
        movsd   %xmm0, CUR_L(%rbp)

        movsd   CUR_R+32(%rbp), %xmm0
        maxsd   SMALLPRES(%rbp), %xmm0
        movsd   %xmm0, CUR_R+32(%rbp)
        movsd   CUR_L+32(%rbp), %xmm0
        maxsd   SMALLPRES(%rbp), %xmm0
        movsd   %xmm0, CUR_L+32(%rbp)

        /* Cell -1 only initializes right[-1]. */
        cmpq    $-1, %rbx
        je      .Lcopy_and_advance

        /* Face f=c: L=right[f-1], R=left[f]. */
        leaq    PREV_R(%rbp), %rsi
        leaq    CUR_L(%rbp), %rdi

        TEST_SMALL %rsi, 0
        TEST_SMALL %rdi, 0
        TEST_SMALL %rsi, 32
        TEST_SMALL %rdi, 32

        /* Sound speeds. */
        movsd   40(%rsi), %xmm0
        mulsd   32(%rsi), %xmm0
        divsd   0(%rsi), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, CL(%rbp)

        movsd   40(%rdi), %xmm0
        mulsd   32(%rdi), %xmm0
        divsd   0(%rdi), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, CR(%rbp)

        /* SL and SR. */
        movsd   8(%rsi), %xmm0
        subsd   CL(%rbp), %xmm0
        movsd   8(%rdi), %xmm1
        subsd   CR(%rbp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, SL(%rbp)

        movsd   8(%rsi), %xmm0
        addsd   CL(%rbp), %xmm0
        movsd   8(%rdi), %xmm1
        addsd   CR(%rbp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, SR(%rbp)

        leaq    UL(%rbp), %r9
        leaq    FL(%rbp), %r10
        MAKE_STATE %rsi, %r9, %r10

        leaq    UR(%rbp), %r9
        leaq    FR(%rbp), %r10
        MAKE_STATE %rdi, %r9, %r10

        /* Select hybrid HLL only next to a marked shock. */
        cmpq    $0, HYBRID(%rbp)
        je      .Lnormal_path
        cmpq    $0, (%r14,%rbx,8)
        jne     .Lhybrid_path
        cmpq    $0, 8(%r14,%rbx,8)
        jne     .Lhybrid_path

.Lnormal_path:
        xorpd   %xmm0, %xmm0
        movsd   SL(%rbp), %xmm1
        comisd  %xmm0, %xmm1
        jae     .Lcopy_fl

        /* Contact-wave speed qs. */
        movsd   SR(%rbp), %xmm0
        subsd   8(%rdi), %xmm0          /* SR-uR */
        movsd   UR+8(%rbp), %xmm1
        mulsd   %xmm0, %xmm1            /* rhoR*uR*(SR-uR) */
        movsd   0(%rdi), %xmm2
        mulsd   %xmm0, %xmm2            /* rhoR*(SR-uR) */

        movsd   SL(%rbp), %xmm3
        subsd   8(%rsi), %xmm3          /* SL-uL */
        movsd   UL+8(%rbp), %xmm4
        mulsd   %xmm3, %xmm4            /* rhoL*uL*(SL-uL) */
        movsd   0(%rsi), %xmm5
        mulsd   %xmm3, %xmm5            /* rhoL*(SL-uL) */

        movsd   %xmm1, %xmm6
        subsd   %xmm4, %xmm6
        addsd   32(%rsi), %xmm6
        subsd   32(%rdi), %xmm6
        movsd   %xmm2, %xmm7
        subsd   %xmm5, %xmm7
        divsd   %xmm7, %xmm6
        movsd   %xmm6, QS(%rbp)

        /* Star-region pressure. */
        movsd   QS(%rbp), %xmm0
        subsd   8(%rsi), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   32(%rsi), %xmm0
        movsd   %xmm0, PS(%rbp)

        xorpd   %xmm0, %xmm0
        movsd   QS(%rbp), %xmm1
        comisd  %xmm0, %xmm1
        jae     .Lstar_left

        movsd   SR(%rbp), %xmm1
        comisd  %xmm0, %xmm1
        jae     .Lstar_right
        jmp     .Lcopy_fr

.Lstar_left:
        movq    %rsi, %r8
        leaq    UL(%rbp), %r9
        leaq    FL(%rbp), %r10
        movsd   SL(%rbp), %xmm0
        movsd   %xmm0, SS(%rbp)
        jmp     .Lstar_build

.Lstar_right:
        movq    %rdi, %r8
        leaq    UR(%rbp), %r9
        leaq    FR(%rbp), %r10
        movsd   SR(%rbp), %xmm0
        movsd   %xmm0, SS(%rbp)

.Lstar_build:
        movsd   SS(%rbp), %xmm0
        subsd   QS(%rbp), %xmm0
        movsd   %xmm0, DD(%rbp)         /* d = S-qs */

        movsd   SS(%rbp), %xmm0
        subsd   8(%r8), %xmm0
        divsd   DD(%rbp), %xmm0         /* t = (S-uK)/d */

        movsd   0(%r8), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, US(%rbp)

        movsd   %xmm1, %xmm2
        mulsd   QS(%rbp), %xmm2
        movsd   %xmm2, US+8(%rbp)

        movsd   %xmm1, %xmm2
        mulsd   16(%r8), %xmm2
        movsd   %xmm2, US+16(%rbp)

        movsd   %xmm1, %xmm2
        mulsd   24(%r8), %xmm2
        movsd   %xmm2, US+24(%rbp)

        movsd   32(%r9), %xmm2
        mulsd   %xmm0, %xmm2            /* EK*t */

        movsd   PS(%rbp), %xmm3
        mulsd   QS(%rbp), %xmm3
        movsd   32(%r8), %xmm4
        mulsd   8(%r8), %xmm4
        subsd   %xmm4, %xmm3
        divsd   DD(%rbp), %xmm3
        addsd   %xmm3, %xmm2
        movsd   %xmm2, US+32(%rbp)

        xorl    %r11d, %r11d
.Lstar_flux_loop:
        movsd   0(%r10,%r11,1), %xmm0
        movsd   US(%rbp,%r11,1), %xmm1
        subsd   0(%r9,%r11,1), %xmm1
        mulsd   SS(%rbp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, FOUT(%rbp,%r11,1)
        addq    $8, %r11
        cmpq    $40, %r11
        jne     .Lstar_flux_loop
        jmp     .Lviscosity

.Lhybrid_path:
        xorpd   %xmm0, %xmm0
        movsd   SL(%rbp), %xmm1
        comisd  %xmm0, %xmm1
        ja      .Lcopy_fl               /* SL > 0 */

        movsd   SR(%rbp), %xmm1
        comisd  %xmm0, %xmm1
        jb      .Lcopy_fr               /* SR < 0 */

        movsd   SR(%rbp), %xmm6
        mulsd   SL(%rbp), %xmm6         /* SR*SL */
        movsd   SR(%rbp), %xmm7
        subsd   SL(%rbp), %xmm7         /* SR-SL */

        xorl    %r11d, %r11d
.Lhll_loop:
        movsd   SR(%rbp), %xmm0
        mulsd   FL(%rbp,%r11,1), %xmm0
        movsd   SL(%rbp), %xmm1
        mulsd   FR(%rbp,%r11,1), %xmm1
        subsd   %xmm1, %xmm0

        movsd   UR(%rbp,%r11,1), %xmm2
        subsd   UL(%rbp,%r11,1), %xmm2
        mulsd   %xmm6, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm7, %xmm0
        movsd   %xmm0, FOUT(%rbp,%r11,1)

        addq    $8, %r11
        cmpq    $40, %r11
        jne     .Lhll_loop
        jmp     .Lviscosity

.Lcopy_fl:
        COPY5   FL, FOUT
        jmp     .Lviscosity

.Lcopy_fr:
        COPY5   FR, FOUT
        jmp     .Lviscosity

.Lzero_flux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, FOUT(%rbp)
        movsd   %xmm0, FOUT+8(%rbp)
        movsd   %xmm0, FOUT+16(%rbp)
        movsd   %xmm0, FOUT+24(%rbp)
        movsd   %xmm0, FOUT+32(%rbp)

.Lviscosity:
        /* A is original cell f-1, B is original cell f. */
        movq    %rbx, %rax
        addq    $3, %rax
        imulq   $56, %rax, %rax
        leaq    (%r13,%rax), %r8
        leaq    56(%r8), %r9

        movsd   8(%r8), %xmm0
        subsd   8(%r9), %xmm0
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   CVISC(%rbp), %xmm0
        movsd   %xmm0, NU(%rbp)

        leaq    CA(%rbp), %r10
        MAKE_CONS %r8, %r10
        leaq    CB(%rbp), %r11
        MAKE_CONS %r9, %r11

        movq    %rbx, %rax
        imulq   $40, %rax, %rax
        leaq    (%r15,%rax), %rdx

        xorl    %ecx, %ecx
.Loutput_loop:
        movsd   FOUT(%rbp,%rcx,1), %xmm0
        movsd   CA(%rbp,%rcx,1), %xmm1
        subsd   CB(%rbp,%rcx,1), %xmm1
        mulsd   NU(%rbp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%rdx,%rcx,1)
        addq    $8, %rcx
        cmpq    $40, %rcx
        jne     .Loutput_loop

.Lcopy_and_advance:
        /* Preserve right[c] for the next face. */
        leaq    CUR_R(%rbp), %rsi
        leaq    PREV_R(%rbp), %rdi
        movl    $7, %ecx
.Lcopy_state_loop:
        movsd   (%rsi), %xmm0
        movsd   %xmm0, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decl    %ecx
        jne     .Lcopy_state_loop

        incq    %rbx
        cmpq    %r12, %rbx
        jle     .Lcell_loop

        addq    $1024, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   spark_faceflux, .-spark_faceflux

        .section .rodata
        .p2align 4
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffffUber
.Lone:
        .double 1.0
.Lhalf:
        .double 0.5
.Lquarter:
        .double 0.25
.Lfive:
        .double 5.0
.Lsix:
        .double 6.0
.Lseven:
        .double 7.0
.Leleven:
        .double 11.0
.L13_12:
        .double 1.083333333333333333333333333333333333
.Ld01:
        .double 0.1
.Ld03:
        .double 0.3
.Ld06:
        .double 0.6
.Lbeta_eps:
        .double 1.0e-99
.Lweno_eps:
        .double 1.0e-36
.L085:
        .double 0.85
.L075:
        .double 0.75
.L025:
        .double 0.25

        .section .note.GNU-stack,"",@progbits
