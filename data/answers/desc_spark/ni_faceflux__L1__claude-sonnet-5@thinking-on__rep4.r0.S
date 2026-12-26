/* ni_faceflux: x86-64 SysV, AT&T syntax, SSE2 only */

        .section .rodata
        .align 16
ABS_MASK:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff

        .align 8
C_0:        .double 0.0
C_1:        .double 1.0
C_2:        .double 2.0
C_3:        .double 3.0
C_4:        .double 4.0
C_5:        .double 5.0
C_6:        .double 6.0
C_7:        .double 7.0
C_11:       .double 11.0
C_13_12:    .double 1.0833333333333333
C_025:      .double 0.25
C_1E_36:    .double 1e-36
C_1E_99:    .double 1e-99
C_085:      .double 0.85
C_010:      .double 0.10
C_075:      .double 0.75
C_050:      .double 0.50
C_01:       .double 0.1
C_06:       .double 0.6
C_03:       .double 0.3
C_HALF:     .double 0.5

        .text
        .globl ni_faceflux
        .type ni_faceflux,@function
ni_faceflux:
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        movsd   %xmm0, %xmm12   /* tiny */
        movsd   %xmm1, %xmm13   /* smalldens */
        movsd   %xmm2, %xmm14   /* smallpres */
        movsd   %xmm3, %xmm15   /* cvisc */

        sub     $384, %rsp
        mov     %rsp, %r13      /* TEMP scratch base */

        mov     %rdi, %rax
        add     $2, %rax
        mov     %rax, %r9       /* cnt = n+2 */
        imul    $120, %r9, %r10
        add     $15, %r10
        and     $-16, %r10
        sub     %r10, %rsp
        mov     %rsp, %r12      /* FLAT base */
        lea     (%r12,%r9,8), %r14  /* LEFT base */
        imul    $56, %r9, %r11
        mov     %r14, %r15
        add     %r11, %r15      /* RIGHT base */

        /* ================= Phase A: flattening ================= */
        mov     $-1, %rbp
.LphaseA:
        cmp     %rdi, %rbp
        jg      .LdoneA

        imul    $56, %rbp, %rax
        add     %rsi, %rax
        add     $168, %rax      /* CBASE */

        movsd   88(%rax), %xmm0
        movsd   -24(%rax), %xmm1
        subsd   %xmm1, %xmm0
        andpd   ABS_MASK(%rip), %xmm0   /* d1 */

        movsd   144(%rax), %xmm1
        movsd   -80(%rax), %xmm2
        subsd   %xmm2, %xmm1
        andpd   ABS_MASK(%rip), %xmm1   /* d2 */
        movsd   C_1E_99(%rip), %xmm2
        maxsd   %xmm2, %xmm1

        movsd   %xmm0, %xmm3
        divsd   %xmm1, %xmm3            /* b */

        movsd   40(%rax), %xmm4
        mulsd   32(%rax), %xmm4
        movsd   %xmm0, %xmm5
        divsd   %xmm4, %xmm5            /* z */

        movsd   C_085(%rip), %xmm6
        subsd   %xmm3, %xmm6
        movsd   C_010(%rip), %xmm7
        divsd   %xmm7, %xmm6
        movsd   C_1(%rip), %xmm7
        minsd   %xmm7, %xmm6
        movsd   C_0(%rip), %xmm7
        maxsd   %xmm7, %xmm6             /* a */

        movsd   C_075(%rip), %xmm9
        subsd   %xmm5, %xmm9
        movsd   C_050(%rip), %xmm10
        divsd   %xmm10, %xmm9
        movsd   C_1(%rip), %xmm10
        minsd   %xmm10, %xmm9
        maxsd   %xmm6, %xmm9             /* g2 */

        movsd   64(%rax), %xmm7
        movsd   8(%rax), %xmm8
        movsd   C_1(%rip), %xmm10
        comisd  %xmm8, %xmm7
        jae     .LnoFlat
        movsd   %xmm9, %xmm10
.LnoFlat:
        movsd   C_1(%rip), %xmm11
        minsd   %xmm11, %xmm10

        lea     1(%rbp), %r10
        shl     $3, %r10
        movsd   %xmm10, (%r12,%r10,1)

        inc     %rbp
        jmp     .LphaseA
.LdoneA:

        /* ================= Phase B: face states ================= */
        mov     $-1, %rbp
.LphaseB:
        cmp     %rdi, %rbp
        jg      .LdoneB

        imul    $56, %rbp, %r9
        add     %rsi, %r9
        add     $168, %r9       /* CBASE */

        lea     1(%rbp), %r10
        shl     $3, %r10
        movsd   (%r12,%r10,1), %xmm10  /* flat[c] */

        mov     $0, %r11
.LloopK:
        cmp     $7, %r11
        jge     .LdoneK

        movsd   -112(%r9,%r11,8), %xmm0
        movsd   -56(%r9,%r11,8), %xmm1
        movsd   (%r9,%r11,8), %xmm2
        movsd   56(%r9,%r11,8), %xmm3
        movsd   112(%r9,%r11,8), %xmm4

        /* R1 */
        movsd   %xmm0, %xmm5
        mulsd   C_2(%rip), %xmm5
        movsd   %xmm1, %xmm6
        mulsd   C_7(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movsd   %xmm2, %xmm6
        mulsd   C_11(%rip), %xmm6
        addsd   %xmm6, %xmm5
        divsd   C_6(%rip), %xmm5
        movsd   %xmm5, 0(%r13)

        /* R2 */
        movsd   %xmm2, %xmm5
        mulsd   C_5(%rip), %xmm5
        movsd   %xmm3, %xmm6
        mulsd   C_2(%rip), %xmm6
        addsd   %xmm6, %xmm5
        subsd   %xmm1, %xmm5
        divsd   C_6(%rip), %xmm5
        movsd   %xmm5, 8(%r13)

        /* R3 */
        movsd   %xmm2, %xmm5
        mulsd   C_2(%rip), %xmm5
        movsd   %xmm3, %xmm6
        mulsd   C_5(%rip), %xmm6
        addsd   %xmm6, %xmm5
        subsd   %xmm4, %xmm5
        divsd   C_6(%rip), %xmm5
        movsd   %xmm5, 16(%r13)

        /* L1 */
        movsd   %xmm1, %xmm5
        mulsd   C_5(%rip), %xmm5
        movsd   %xmm2, %xmm6
        mulsd   C_2(%rip), %xmm6
        addsd   %xmm6, %xmm5
        subsd   %xmm0, %xmm5
        divsd   C_6(%rip), %xmm5
        movsd   %xmm5, 24(%r13)

        /* L2 */
        movsd   %xmm1, %xmm5
        mulsd   C_2(%rip), %xmm5
        movsd   %xmm2, %xmm6
        mulsd   C_5(%rip), %xmm6
        addsd   %xmm6, %xmm5
        subsd   %xmm3, %xmm5
        divsd   C_6(%rip), %xmm5
        movsd   %xmm5, 32(%r13)

        /* L3 */
        movsd   %xmm2, %xmm5
        mulsd   C_11(%rip), %xmm5
        movsd   %xmm3, %xmm6
        mulsd   C_7(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movsd   %xmm4, %xmm6
        mulsd   C_2(%rip), %xmm6
        addsd   %xmm6, %xmm5
        divsd   C_6(%rip), %xmm5
        movsd   %xmm5, 40(%r13)

        /* b1 */
        movsd   %xmm0, %xmm5
        subsd   %xmm1, %xmm5
        subsd   %xmm1, %xmm5
        addsd   %xmm2, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   C_13_12(%rip), %xmm5
        movsd   %xmm1, %xmm6
        mulsd   C_4(%rip), %xmm6
        movsd   %xmm0, %xmm7
        subsd   %xmm6, %xmm7
        movsd   %xmm2, %xmm8
        mulsd   C_3(%rip), %xmm8
        addsd   %xmm8, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   C_025(%rip), %xmm7
        addsd   %xmm7, %xmm5
        movsd   %xmm5, 48(%r13)

        /* b2 */
        movsd   %xmm1, %xmm5
        subsd   %xmm2, %xmm5
        subsd   %xmm2, %xmm5
        addsd   %xmm3, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   C_13_12(%rip), %xmm5
        movsd   %xmm1, %xmm6
        subsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   C_025(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, 56(%r13)

        /* b3 */
        movsd   %xmm2, %xmm5
        subsd   %xmm3, %xmm5
        subsd   %xmm3, %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   C_13_12(%rip), %xmm5
        movsd   %xmm2, %xmm6
        mulsd   C_3(%rip), %xmm6
        movsd   %xmm3, %xmm7
        mulsd   C_4(%rip), %xmm7
        subsd   %xmm7, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   C_025(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, 64(%r13)

        /* tau */
        movsd   48(%r13), %xmm5
        movsd   64(%r13), %xmm6
        subsd   %xmm6, %xmm5
        andpd   ABS_MASK(%rip), %xmm5
        movsd   %xmm5, 72(%r13)

        /* c1,c2,c3 */
        movsd   48(%r13), %xmm5
        addsd   C_1E_36(%rip), %xmm5
        movsd   72(%r13), %xmm6
        divsd   %xmm5, %xmm6
        addsd   C_1(%rip), %xmm6
        movsd   %xmm6, 80(%r13)

        movsd   56(%r13), %xmm5
        addsd   C_1E_36(%rip), %xmm5
        movsd   72(%r13), %xmm6
        divsd   %xmm5, %xmm6
        addsd   C_1(%rip), %xmm6
        movsd   %xmm6, 88(%r13)

        movsd   64(%r13), %xmm5
        addsd   C_1E_36(%rip), %xmm5
        movsd   72(%r13), %xmm6
        divsd   %xmm5, %xmm6
        addsd   C_1(%rip), %xmm6
        movsd   %xmm6, 96(%r13)

        /* right weights */
        movsd   80(%r13), %xmm5
        mulsd   C_01(%rip), %xmm5
        movsd   %xmm5, 104(%r13)
        movsd   88(%r13), %xmm6
        mulsd   C_06(%rip), %xmm6
        movsd   %xmm6, 112(%r13)
        movsd   96(%r13), %xmm7
        mulsd   C_03(%rip), %xmm7
        movsd   %xmm7, 120(%r13)

        movsd   104(%r13), %xmm5
        addsd   112(%r13), %xmm5
        addsd   120(%r13), %xmm5
        movsd   %xmm5, 152(%r13)

        movsd   104(%r13), %xmm5
        divsd   152(%r13), %xmm5
        movsd   %xmm5, 104(%r13)
        movsd   112(%r13), %xmm6
        divsd   152(%r13), %xmm6
        movsd   %xmm6, 112(%r13)
        movsd   120(%r13), %xmm7
        divsd   152(%r13), %xmm7
        movsd   %xmm7, 120(%r13)

        movsd   104(%r13), %xmm5
        mulsd   0(%r13), %xmm5
        movsd   112(%r13), %xmm6
        mulsd   8(%r13), %xmm6
        addsd   %xmm6, %xmm5
        movsd   120(%r13), %xmm6
        mulsd   16(%r13), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, 168(%r13)   /* r */

        /* left weights */
        movsd   80(%r13), %xmm5
        mulsd   C_03(%rip), %xmm5
        movsd   %xmm5, 128(%r13)
        movsd   88(%r13), %xmm6
        mulsd   C_06(%rip), %xmm6
        movsd   %xmm6, 136(%r13)
        movsd   96(%r13), %xmm7
        mulsd   C_01(%rip), %xmm7
        movsd   %xmm7, 144(%r13)

        movsd   128(%r13), %xmm5
        addsd   136(%r13), %xmm5
        addsd   144(%r13), %xmm5
        movsd   %xmm5, 152(%r13)

        movsd   128(%r13), %xmm5
        divsd   152(%r13), %xmm5
        movsd   %xmm5, 128(%r13)
        movsd   136(%r13), %xmm6
        divsd   152(%r13), %xmm6
        movsd   %xmm6, 136(%r13)
        movsd   144(%r13), %xmm7
        divsd   152(%r13), %xmm7
        movsd   %xmm7, 144(%r13)

        movsd   128(%r13), %xmm5
        mulsd   24(%r13), %xmm5
        movsd   136(%r13), %xmm6
        mulsd   32(%r13), %xmm6
        addsd   %xmm6, %xmm5
        movsd   144(%r13), %xmm6
        mulsd   40(%r13), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, 160(%r13)   /* l */

        /* blend with flat */
        movsd   160(%r13), %xmm6
        mulsd   %xmm10, %xmm6
        movsd   C_1(%rip), %xmm7
        subsd   %xmm10, %xmm7
        movsd   %xmm2, %xmm8
        mulsd   %xmm7, %xmm8
        addsd   %xmm8, %xmm6
        movsd   %xmm6, 160(%r13)

        movsd   168(%r13), %xmm6
        mulsd   %xmm10, %xmm6
        movsd   %xmm2, %xmm8
        mulsd   %xmm7, %xmm8
        addsd   %xmm8, %xmm6
        movsd   %xmm6, 168(%r13)

        /* monotonicity */
        movsd   168(%r13), %xmm5
        subsd   %xmm2, %xmm5
        movsd   %xmm2, %xmm6
        subsd   160(%r13), %xmm6
        mulsd   %xmm6, %xmm5
        xorpd   %xmm6, %xmm6
        comisd  %xmm6, %xmm5
        ja      .LafterMono
        movsd   %xmm2, 160(%r13)
        movsd   %xmm2, 168(%r13)
.LafterMono:

        lea     1(%rbp), %rax
        imul    $7, %rax, %rax
        add     %r11, %rax
        shl     $3, %rax
        movsd   160(%r13), %xmm9
        movsd   %xmm9, (%r14,%rax,1)
        movsd   168(%r13), %xmm9
        movsd   %xmm9, (%r15,%rax,1)

        inc     %r11
        jmp     .LloopK
.LdoneK:

        lea     1(%rbp), %rax
        imul    $7, %rax, %rax
        shl     $3, %rax
        movsd   (%r14,%rax,1), %xmm0
        maxsd   %xmm13, %xmm0
        movsd   %xmm0, (%r14,%rax,1)
        movsd   32(%r14,%rax,1), %xmm0
        maxsd   %xmm14, %xmm0
        movsd   %xmm0, 32(%r14,%rax,1)
        movsd   (%r15,%rax,1), %xmm0
        maxsd   %xmm13, %xmm0
        movsd   %xmm0, (%r15,%rax,1)
        movsd   32(%r15,%rax,1), %xmm0
        maxsd   %xmm14, %xmm0
        movsd   %xmm0, 32(%r15,%rax,1)

        inc     %rbp
        jmp     .LphaseB
.LdoneB:

        /* ================= Phase C: Riemann flux ================= */
        mov     $0, %rbp
.LphaseC:
        cmp     %rdi, %rbp
        jg      .LdoneC

        imul    $56, %rbp, %rax
        lea     (%r15,%rax,1), %r9      /* L_addr */
        lea     56(%r14,%rax,1), %r10   /* R_addr */

        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 200(%r13)
        movsd   %xmm0, 208(%r13)
        movsd   %xmm0, 216(%r13)
        movsd   %xmm0, 224(%r13)
        movsd   %xmm0, 232(%r13)

        movsd   (%r9), %xmm0
        minsd   (%r10), %xmm0
        minsd   32(%r9), %xmm0
        minsd   32(%r10), %xmm0
        comisd  %xmm12, %xmm0
        jb      .Lviscadd

        movsd   40(%r9), %xmm1
        mulsd   32(%r9), %xmm1
        divsd   (%r9), %xmm1
        sqrtsd  %xmm1, %xmm1

        movsd   40(%r10), %xmm2
        mulsd   32(%r10), %xmm2
        divsd   (%r10), %xmm2
        sqrtsd  %xmm2, %xmm2

        movsd   8(%r9), %xmm3
        subsd   %xmm1, %xmm3
        movsd   8(%r10), %xmm4
        subsd   %xmm2, %xmm4
        minsd   %xmm4, %xmm3
        movsd   %xmm3, 240(%r13)

        movsd   8(%r9), %xmm5
        addsd   %xmm1, %xmm5
        movsd   8(%r10), %xmm6
        addsd   %xmm2, %xmm6
        maxsd   %xmm6, %xmm5
        movsd   %xmm5, 248(%r13)

        movsd   (%r9), %xmm0
        movsd   %xmm0, 0(%r13)
        movsd   8(%r9), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 8(%r13)
        movsd   (%r9), %xmm2
        mulsd   16(%r9), %xmm2
        movsd   %xmm2, 16(%r13)
        movsd   (%r9), %xmm3
        mulsd   24(%r9), %xmm3
        movsd   %xmm3, 24(%r13)
        movsd   8(%r9), %xmm4
        mulsd   %xmm4, %xmm4
        movsd   16(%r9), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        movsd   24(%r9), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        mulsd   (%r9), %xmm4
        mulsd   C_HALF(%rip), %xmm4
        addsd   48(%r9), %xmm4
        movsd   %xmm4, 32(%r13)

        movsd   (%r10), %xmm0
        movsd   %xmm0, 40(%r13)
        movsd   8(%r10), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 48(%r13)
        movsd   (%r10), %xmm2
        mulsd   16(%r10), %xmm2
        movsd   %xmm2, 56(%r13)
        movsd   (%r10), %xmm3
        mulsd   24(%r10), %xmm3
        movsd   %xmm3, 64(%r13)
        movsd   8(%r10), %xmm4
        mulsd   %xmm4, %xmm4
        movsd   16(%r10), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        movsd   24(%r10), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        mulsd   (%r10), %xmm4
        mulsd   C_HALF(%rip), %xmm4
        addsd   48(%r10), %xmm4
        movsd   %xmm4, 72(%r13)

        movsd   8(%r13), %xmm0
        movsd   %xmm0, 80(%r13)
        movsd   8(%r13), %xmm1
        mulsd   8(%r9), %xmm1
        addsd   32(%r9), %xmm1
        movsd   %xmm1, 88(%r13)
        movsd   16(%r13), %xmm2
        mulsd   8(%r9), %xmm2
        movsd   %xmm2, 96(%r13)
        movsd   24(%r13), %xmm3
        mulsd   8(%r9), %xmm3
        movsd   %xmm3, 104(%r13)
        movsd   32(%r13), %xmm4
        addsd   32(%r9), %xmm4
        mulsd   8(%r9), %xmm4
        movsd   %xmm4, 112(%r13)

        movsd   48(%r13), %xmm0
        movsd   %xmm0, 120(%r13)
        movsd   48(%r13), %xmm1
        mulsd   8(%r10), %xmm1
        addsd   32(%r10), %xmm1
        movsd   %xmm1, 128(%r13)
        movsd   56(%r13), %xmm2
        mulsd   8(%r10), %xmm2
        movsd   %xmm2, 136(%r13)
        movsd   64(%r13), %xmm3
        mulsd   8(%r10), %xmm3
        movsd   %xmm3, 144(%r13)
        movsd   72(%r13), %xmm4
        addsd   32(%r10), %xmm4
        mulsd   8(%r10), %xmm4
        movsd   %xmm4, 152(%r13)

        test    %rcx, %rcx
        jz      .LstdBranch
        mov     (%rdx,%rbp,8), %rax
        mov     8(%rdx,%rbp,8), %r11
        or      %r11, %rax
        jz      .LstdBranch

        movsd   240(%r13), %xmm0
        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        ja      .Lhll_FL
        movsd   248(%r13), %xmm0
        comisd  %xmm1, %xmm0
        jb      .Lhll_FR

        movsd   248(%r13), %xmm2
        movsd   240(%r13), %xmm3
        movsd   %xmm2, %xmm4
        subsd   %xmm3, %xmm4

        movsd   %xmm2, %xmm5
        mulsd   80(%r13), %xmm5
        movsd   %xmm3, %xmm6
        mulsd   120(%r13), %xmm6
        subsd   %xmm6, %xmm5
        movsd   %xmm2, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   40(%r13), %xmm7
        subsd   0(%r13), %xmm7
        mulsd   %xmm7, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm4, %xmm5
        movsd   %xmm5, 200(%r13)

        movsd   %xmm2, %xmm5
        mulsd   88(%r13), %xmm5
        movsd   %xmm3, %xmm6
        mulsd   128(%r13), %xmm6
        subsd   %xmm6, %xmm5
        movsd   %xmm2, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   48(%r13), %xmm7
        subsd   8(%r13), %xmm7
        mulsd   %xmm7, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm4, %xmm5
        movsd   %xmm5, 208(%r13)

        movsd   %xmm2, %xmm5
        mulsd   96(%r13), %xmm5
        movsd   %xmm3, %xmm6
        mulsd   136(%r13), %xmm6
        subsd   %xmm6, %xmm5
        movsd   %xmm2, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   56(%r13), %xmm7
        subsd   16(%r13), %xmm7
        mulsd   %xmm7, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm4, %xmm5
        movsd   %xmm5, 216(%r13)

        movsd   %xmm2, %xmm5
        mulsd   104(%r13), %xmm5
        movsd   %xmm3, %xmm6
        mulsd   144(%r13), %xmm6
        subsd   %xmm6, %xmm5
        movsd   %xmm2, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   64(%r13), %xmm7
        subsd   24(%r13), %xmm7
        mulsd   %xmm7, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm4, %xmm5
        movsd   %xmm5, 224(%r13)

        movsd   %xmm2, %xmm5
        mulsd   112(%r13), %xmm5
        movsd   %xmm3, %xmm6
        mulsd   152(%r13), %xmm6
        subsd   %xmm6, %xmm5
        movsd   %xmm2, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   72(%r13), %xmm7
        subsd   32(%r13), %xmm7
        mulsd   %xmm7, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm4, %xmm5
        movsd   %xmm5, 232(%r13)

        jmp     .Lviscadd

.Lhll_FL:
        movsd   80(%r13), %xmm0
        movsd   %xmm0, 200(%r13)
        movsd   88(%r13), %xmm0
        movsd   %xmm0, 208(%r13)
        movsd   96(%r13), %xmm0
        movsd   %xmm0, 216(%r13)
        movsd   104(%r13), %xmm0
        movsd   %xmm0, 224(%r13)
        movsd   112(%r13), %xmm0
        movsd   %xmm0, 232(%r13)
        jmp     .Lviscadd

.Lhll_FR:
        movsd   120(%r13), %xmm0
        movsd   %xmm0, 200(%r13)
        movsd   128(%r13), %xmm0
        movsd   %xmm0, 208(%r13)
        movsd   136(%r13), %xmm0
        movsd   %xmm0, 216(%r13)
        movsd   144(%r13), %xmm0
        movsd   %xmm0, 224(%r13)
        movsd   152(%r13), %xmm0
        movsd   %xmm0, 232(%r13)
        jmp     .Lviscadd

.LstdBranch:
        movsd   240(%r13), %xmm0
        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        jae     .Lstd_FL
        movsd   248(%r13), %xmm0
        comisd  %xmm1, %xmm0
        jb      .Lstd_FR

        movsd   (%r9), %xmm0
        movsd   240(%r13), %xmm1
        subsd   8(%r9), %xmm1
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, 256(%r13)

        movsd   (%r10), %xmm0
        movsd   248(%r13), %xmm1
        subsd   8(%r10), %xmm1
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, 264(%r13)

        movsd   264(%r13), %xmm0
        mulsd   8(%r10), %xmm0
        movsd   256(%r13), %xmm1
        mulsd   8(%r9), %xmm1
        subsd   %xmm1, %xmm0
        addsd   32(%r9), %xmm0
        subsd   32(%r10), %xmm0
        movsd   264(%r13), %xmm1
        subsd   256(%r13), %xmm1
        divsd   %xmm1, %xmm0
        movsd   %xmm0, 272(%r13)

        movsd   272(%r13), %xmm0
        subsd   8(%r9), %xmm0
        mulsd   256(%r13), %xmm0
        addsd   32(%r9), %xmm0
        movsd   %xmm0, 280(%r13)

        movsd   272(%r13), %xmm0
        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        jae     .Lhllc_useL

        movsd   248(%r13), %xmm0
        subsd   8(%r10), %xmm0
        movsd   %xmm0, 288(%r13)
        movsd   248(%r13), %xmm1
        subsd   272(%r13), %xmm1
        movsd   %xmm1, 296(%r13)
        movsd   (%r10), %xmm2
        mulsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        movsd   %xmm2, 160(%r13)
        movsd   %xmm2, %xmm3
        mulsd   272(%r13), %xmm3
        movsd   %xmm3, 168(%r13)
        movsd   56(%r13), %xmm4
        mulsd   %xmm0, %xmm4
        divsd   %xmm1, %xmm4
        movsd   %xmm4, 176(%r13)
        movsd   64(%r13), %xmm5
        mulsd   %xmm0, %xmm5
        divsd   %xmm1, %xmm5
        movsd   %xmm5, 184(%r13)
        movsd   72(%r13), %xmm6
        mulsd   %xmm0, %xmm6
        movsd   280(%r13), %xmm7
        mulsd   272(%r13), %xmm7
        addsd   %xmm7, %xmm6
        movsd   32(%r10), %xmm7
        mulsd   8(%r10), %xmm7
        subsd   %xmm7, %xmm6
        divsd   %xmm1, %xmm6
        movsd   %xmm6, 192(%r13)

        movsd   248(%r13), %xmm0
        movsd   160(%r13), %xmm1
        subsd   40(%r13), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   120(%r13), %xmm1
        movsd   %xmm1, 200(%r13)
        movsd   168(%r13), %xmm1
        subsd   48(%r13), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   128(%r13), %xmm1
        movsd   %xmm1, 208(%r13)
        movsd   176(%r13), %xmm1
        subsd   56(%r13), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   136(%r13), %xmm1
        movsd   %xmm1, 216(%r13)
        movsd   184(%r13), %xmm1
        subsd   64(%r13), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   144(%r13), %xmm1
        movsd   %xmm1, 224(%r13)
        movsd   192(%r13), %xmm1
        subsd   72(%r13), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   152(%r13), %xmm1
        movsd   %xmm1, 232(%r13)

        jmp     .Lviscadd

.Lhllc_useL:
        movsd   240(%r13), %xmm0
        subsd   8(%r9), %xmm0
        movsd   %xmm0, 288(%r13)
        movsd   240(%r13), %xmm1
        subsd   272(%r13), %xmm1
        movsd   %xmm1, 296(%r13)
        movsd   (%r9), %xmm2
        mulsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        movsd   %xmm2, 160(%r13)
        movsd   %xmm2, %xmm3
        mulsd   272(%r13), %xmm3
        movsd   %xmm3, 168(%r13)
        movsd   16(%r13), %xmm4
        mulsd   %xmm0, %xmm4
        divsd   %xmm1, %xmm4
        movsd   %xmm4, 176(%r13)
        movsd   24(%r13), %xmm5
        mulsd   %xmm0, %xmm5
        divsd   %xmm1, %xmm5
        movsd   %xmm5, 184(%r13)
        movsd   32(%r13), %xmm6
        mulsd   %xmm0, %xmm6
        movsd   280(%r13), %xmm7
        mulsd   272(%r13), %xmm7
        addsd   %xmm7, %xmm6
        movsd   32(%r9), %xmm7
        mulsd   8(%r9), %xmm7
        subsd   %xmm7, %xmm6
        divsd   %xmm1, %xmm6
        movsd   %xmm6, 192(%r13)

        movsd   240(%r13), %xmm0
        movsd   160(%r13), %xmm1
        subsd   0(%r13), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   80(%r13), %xmm1
        movsd   %xmm1, 200(%r13)
        movsd   168(%r13), %xmm1
        subsd   8(%r13), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   88(%r13), %xmm1
        movsd   %xmm1, 208(%r13)
        movsd   176(%r13), %xmm1
        subsd   16(%r13), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   96(%r13), %xmm1
        movsd   %xmm1, 216(%r13)
        movsd   184(%r13), %xmm1
        subsd   24(%r13), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   104(%r13), %xmm1
        movsd   %xmm1, 224(%r13)
        movsd   192(%r13), %xmm1
        subsd   32(%r13), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   112(%r13), %xmm1
        movsd   %xmm1, 232(%r13)

        jmp     .Lviscadd

.Lstd_FL:
        movsd   80(%r13), %xmm0
        movsd   %xmm0, 200(%r13)
        movsd   88(%r13), %xmm0
        movsd   %xmm0, 208(%r13)
        movsd   96(%r13), %xmm0
        movsd   %xmm0, 216(%r13)
        movsd   104(%r13), %xmm0
        movsd   %xmm0, 224(%r13)
        movsd   112(%r13), %xmm0
        movsd   %xmm0, 232(%r13)
        jmp     .Lviscadd

.Lstd_FR:
        movsd   120(%r13), %xmm0
        movsd   %xmm0, 200(%r13)
        movsd   128(%r13), %xmm0
        movsd   %xmm0, 208(%r13)
        movsd   136(%r13), %xmm0
        movsd   %xmm0, 216(%r13)
        movsd   144(%r13), %xmm0
        movsd   %xmm0, 224(%r13)
        movsd   152(%r13), %xmm0
        movsd   %xmm0, 232(%r13)
        jmp     .Lviscadd

.Lviscadd:
        imul    $56, %rbp, %rax
        lea     112(%rsi,%rax,1), %r9   /* A = cell f-1 */
        lea     168(%rsi,%rax,1), %r10  /* B = cell f */

        movsd   8(%r9), %xmm0
        subsd   8(%r10), %xmm0
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   %xmm15, %xmm0
        movsd   %xmm0, 288(%r13)   /* nu */

        movsd   (%r9), %xmm2
        movsd   %xmm2, 300(%r13)
        movsd   8(%r9), %xmm3
        mulsd   %xmm2, %xmm3
        movsd   %xmm3, 308(%r13)
        movsd   (%r9), %xmm4
        mulsd   16(%r9), %xmm4
        movsd   %xmm4, 316(%r13)
        movsd   (%r9), %xmm5
        mulsd   24(%r9), %xmm5
        movsd   %xmm5, 324(%r13)
        movsd   8(%r9), %xmm6
        mulsd   %xmm6, %xmm6
        movsd   16(%r9), %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        movsd   24(%r9), %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   (%r9), %xmm6
        mulsd   C_HALF(%rip), %xmm6
        addsd   48(%r9), %xmm6
        movsd   %xmm6, 332(%r13)

        movsd   (%r10), %xmm2
        movsd   %xmm2, 340(%r13)
        movsd   8(%r10), %xmm3
        mulsd   %xmm2, %xmm3
        movsd   %xmm3, 348(%r13)
        movsd   (%r10), %xmm4
        mulsd   16(%r10), %xmm4
        movsd   %xmm4, 356(%r13)
        movsd   (%r10), %xmm5
        mulsd   24(%r10), %xmm5
        movsd   %xmm5, 364(%r13)
        movsd   8(%r10), %xmm6
        mulsd   %xmm6, %xmm6
        movsd   16(%r10), %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        movsd   24(%r10), %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   (%r10), %xmm6
        mulsd   C_HALF(%rip), %xmm6
        addsd   48(%r10), %xmm6
        movsd   %xmm6, 372(%r13)

        imul    $40, %rbp, %rax
        add     %r8, %rax

        movsd   288(%r13), %xmm1

        movsd   300(%r13), %xmm0
        subsd   340(%r13), %xmm0
        mulsd   %xmm1, %xmm0
        addsd   200(%r13), %xmm0
        movsd   %xmm0, (%rax)

        movsd   308(%r13), %xmm0
        subsd   348(%r13), %xmm0
        mulsd   %xmm1, %xmm0
        addsd   208(%r13), %xmm0
        movsd   %xmm0, 8(%rax)

        movsd   316(%r13), %xmm0
        subsd   356(%r13), %xmm0
        mulsd   %xmm1, %xmm0
        addsd   216(%r13), %xmm0
        movsd   %xmm0, 16(%rax)

        movsd   324(%r13), %xmm0
        subsd   364(%r13), %xmm0
        mulsd   %xmm1, %xmm0
        addsd   224(%r13), %xmm0
        movsd   %xmm0, 24(%rax)

        movsd   332(%r13), %xmm0
        subsd   372(%r13), %xmm0
        mulsd   %xmm1, %xmm0
        addsd   232(%r13), %xmm0
        movsd   %xmm0, 32(%rax)

        inc     %rbp
        jmp     .LphaseC
.LdoneC:

        mov     %rdi, %rax
        add     $2, %rax
        imul    $120, %rax, %r10
        add     $15, %r10
        and     $-16, %r10
        add     %r10, %rsp
        add     $384, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        ret

        .size ni_faceflux, .-ni_faceflux
