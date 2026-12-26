/* ni_faceflux: x86-64 SysV, AT&T syntax, SSE2 scalar double implementation */

        .section .rodata
        .balign 16
abs_mask:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff

c_1e99:   .double 1e-99
c_085:    .double 0.85
c_010:    .double 0.10
c_075:    .double 0.75
c_050:    .double 0.50
c_1:      .double 1.0
c_13_12:  .double 1.0833333333333333
c_025:    .double 0.25
c_1e36:   .double 1e-36
c_w_r1:   .double 0.1
c_w_r2:   .double 0.6
c_w_r3:   .double 0.3
c_w_l1:   .double 0.3
c_w_l2:   .double 0.6
c_w_l3:   .double 0.1
c_2:      .double 2.0
c_3:      .double 3.0
c_4:      .double 4.0
c_5:      .double 5.0
c_6:      .double 6.0
c_7:      .double 7.0
c_11:     .double 11.0

        .text
        .globl ni_faceflux
        .att_syntax prefix

/* ---- macro: WENO-ish reconstruction for variable K of cell c (idx) ---- */
.macro RECON K
        movsd   -112+\K*8(%rdx), %xmm4
        movsd   -56+\K*8(%rdx), %xmm5
        movsd   \K*8(%rdx), %xmm6
        movsd   56+\K*8(%rdx), %xmm7
        movsd   112+\K*8(%rdx), %xmm8

        /* R1 = (2*s0-7*s1+11*s2)/6 */
        movsd   %xmm4, %xmm9
        mulsd   c_2(%rip), %xmm9
        movsd   %xmm5, %xmm10
        mulsd   c_7(%rip), %xmm10
        subsd   %xmm10, %xmm9
        movsd   %xmm6, %xmm10
        mulsd   c_11(%rip), %xmm10
        addsd   %xmm10, %xmm9
        divsd   c_6(%rip), %xmm9
        movsd   %xmm9, 40(%r8)

        /* R2 = (-s1+5*s2+2*s3)/6 */
        movsd   %xmm6, %xmm9
        mulsd   c_5(%rip), %xmm9
        subsd   %xmm5, %xmm9
        movsd   %xmm7, %xmm10
        mulsd   c_2(%rip), %xmm10
        addsd   %xmm10, %xmm9
        divsd   c_6(%rip), %xmm9
        movsd   %xmm9, 48(%r8)

        /* R3 = (2*s2+5*s3-s4)/6 */
        movsd   %xmm6, %xmm9
        mulsd   c_2(%rip), %xmm9
        movsd   %xmm7, %xmm10
        mulsd   c_5(%rip), %xmm10
        addsd   %xmm10, %xmm9
        subsd   %xmm8, %xmm9
        divsd   c_6(%rip), %xmm9
        movsd   %xmm9, 56(%r8)

        /* L1 = (-s0+5*s1+2*s2)/6 */
        movsd   %xmm5, %xmm9
        mulsd   c_5(%rip), %xmm9
        subsd   %xmm4, %xmm9
        movsd   %xmm6, %xmm10
        mulsd   c_2(%rip), %xmm10
        addsd   %xmm10, %xmm9
        divsd   c_6(%rip), %xmm9
        movsd   %xmm9, 64(%r8)

        /* L2 = (2*s1+5*s2-s3)/6 */
        movsd   %xmm5, %xmm9
        mulsd   c_2(%rip), %xmm9
        movsd   %xmm6, %xmm10
        mulsd   c_5(%rip), %xmm10
        addsd   %xmm10, %xmm9
        subsd   %xmm7, %xmm9
        divsd   c_6(%rip), %xmm9
        movsd   %xmm9, 72(%r8)

        /* L3 = (11*s2-7*s3+2*s4)/6 */
        movsd   %xmm6, %xmm9
        mulsd   c_11(%rip), %xmm9
        movsd   %xmm7, %xmm10
        mulsd   c_7(%rip), %xmm10
        subsd   %xmm10, %xmm9
        movsd   %xmm8, %xmm10
        mulsd   c_2(%rip), %xmm10
        addsd   %xmm10, %xmm9
        divsd   c_6(%rip), %xmm9
        movsd   %xmm9, 80(%r8)

        /* b1 */
        movsd   %xmm4, %xmm9
        movsd   %xmm5, %xmm10
        mulsd   c_2(%rip), %xmm10
        subsd   %xmm10, %xmm9
        addsd   %xmm6, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   c_13_12(%rip), %xmm9
        movsd   %xmm4, %xmm10
        movsd   %xmm5, %xmm11
        mulsd   c_4(%rip), %xmm11
        subsd   %xmm11, %xmm10
        movsd   %xmm6, %xmm11
        mulsd   c_3(%rip), %xmm11
        addsd   %xmm11, %xmm10
        mulsd   %xmm10, %xmm10
        mulsd   c_025(%rip), %xmm10
        addsd   %xmm10, %xmm9
        movsd   %xmm9, 88(%r8)

        /* b2 */
        movsd   %xmm5, %xmm9
        movsd   %xmm6, %xmm10
        mulsd   c_2(%rip), %xmm10
        subsd   %xmm10, %xmm9
        addsd   %xmm7, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   c_13_12(%rip), %xmm9
        movsd   %xmm5, %xmm10
        subsd   %xmm7, %xmm10
        mulsd   %xmm10, %xmm10
        mulsd   c_025(%rip), %xmm10
        addsd   %xmm10, %xmm9
        movsd   %xmm9, 96(%r8)

        /* b3 */
        movsd   %xmm6, %xmm9
        movsd   %xmm7, %xmm10
        mulsd   c_2(%rip), %xmm10
        subsd   %xmm10, %xmm9
        addsd   %xmm8, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   c_13_12(%rip), %xmm9
        movsd   %xmm6, %xmm10
        mulsd   c_3(%rip), %xmm10
        movsd   %xmm7, %xmm11
        mulsd   c_4(%rip), %xmm11
        subsd   %xmm11, %xmm10
        addsd   %xmm8, %xmm10
        mulsd   %xmm10, %xmm10
        mulsd   c_025(%rip), %xmm10
        addsd   %xmm10, %xmm9
        movsd   %xmm9, 104(%r8)

        /* tau */
        movsd   88(%r8), %xmm9
        movsd   104(%r8), %xmm10
        subsd   %xmm10, %xmm9
        andpd   abs_mask(%rip), %xmm9
        movsd   %xmm9, 112(%r8)

        /* c1,c2,c3 */
        movsd   88(%r8), %xmm9
        addsd   c_1e36(%rip), %xmm9
        movsd   112(%r8), %xmm10
        divsd   %xmm9, %xmm10
        addsd   c_1(%rip), %xmm10
        movsd   %xmm10, 120(%r8)

        movsd   96(%r8), %xmm9
        addsd   c_1e36(%rip), %xmm9
        movsd   112(%r8), %xmm10
        divsd   %xmm9, %xmm10
        addsd   c_1(%rip), %xmm10
        movsd   %xmm10, 128(%r8)

        movsd   104(%r8), %xmm9
        addsd   c_1e36(%rip), %xmm9
        movsd   112(%r8), %xmm10
        divsd   %xmm9, %xmm10
        addsd   c_1(%rip), %xmm10
        movsd   %xmm10, 136(%r8)

        /* right weights -> rval */
        movsd   120(%r8), %xmm9
        mulsd   c_w_r1(%rip), %xmm9
        movsd   128(%r8), %xmm10
        mulsd   c_w_r2(%rip), %xmm10
        movsd   136(%r8), %xmm11
        mulsd   c_w_r3(%rip), %xmm11
        movsd   %xmm9, %xmm12
        addsd   %xmm10, %xmm12
        addsd   %xmm11, %xmm12
        divsd   %xmm12, %xmm9
        divsd   %xmm12, %xmm10
        divsd   %xmm12, %xmm11
        movsd   40(%r8), %xmm13
        mulsd   %xmm9, %xmm13
        movsd   48(%r8), %xmm14
        mulsd   %xmm10, %xmm14
        addsd   %xmm14, %xmm13
        movsd   56(%r8), %xmm14
        mulsd   %xmm11, %xmm14
        addsd   %xmm14, %xmm13
        movsd   %xmm13, 184(%r8)

        /* left weights -> lval */
        movsd   120(%r8), %xmm9
        mulsd   c_w_l1(%rip), %xmm9
        movsd   128(%r8), %xmm10
        mulsd   c_w_l2(%rip), %xmm10
        movsd   136(%r8), %xmm11
        mulsd   c_w_l3(%rip), %xmm11
        movsd   %xmm9, %xmm12
        addsd   %xmm10, %xmm12
        addsd   %xmm11, %xmm12
        divsd   %xmm12, %xmm9
        divsd   %xmm12, %xmm10
        divsd   %xmm12, %xmm11
        movsd   64(%r8), %xmm13
        mulsd   %xmm9, %xmm13
        movsd   72(%r8), %xmm14
        mulsd   %xmm10, %xmm14
        addsd   %xmm14, %xmm13
        movsd   80(%r8), %xmm14
        mulsd   %xmm11, %xmm14
        addsd   %xmm14, %xmm13
        movsd   %xmm13, 176(%r8)

        /* blend with flat */
        movsd   32(%r8), %xmm9
        movsd   c_1(%rip), %xmm10
        subsd   %xmm9, %xmm10
        movsd   176(%r8), %xmm11
        mulsd   %xmm9, %xmm11
        movsd   %xmm6, %xmm12
        mulsd   %xmm10, %xmm12
        addsd   %xmm12, %xmm11
        movsd   184(%r8), %xmm13
        mulsd   %xmm9, %xmm13
        movsd   %xmm6, %xmm12
        mulsd   %xmm10, %xmm12
        addsd   %xmm12, %xmm13

        movsd   %xmm13, %xmm14
        subsd   %xmm6, %xmm14
        movsd   %xmm6, %xmm15
        subsd   %xmm11, %xmm15
        mulsd   %xmm15, %xmm14
        xorpd   %xmm15, %xmm15
        ucomisd %xmm15, %xmm14
        ja      93f
        movsd   %xmm6, %xmm11
        movsd   %xmm6, %xmm13
93:
        movsd   %xmm11, \K*8(%r10,%rax)
        movsd   %xmm13, \K*8(%r11,%rax)

        .if \K==0
        movsd   \K*8(%r10,%rax), %xmm9
        movsd   8(%r8), %xmm10
        maxsd   %xmm10, %xmm9
        movsd   %xmm9, \K*8(%r10,%rax)
        movsd   \K*8(%r11,%rax), %xmm9
        maxsd   %xmm10, %xmm9
        movsd   %xmm9, \K*8(%r11,%rax)
        .endif
        .if \K==4
        movsd   \K*8(%r10,%rax), %xmm9
        movsd   16(%r8), %xmm10
        maxsd   %xmm10, %xmm9
        movsd   %xmm9, \K*8(%r10,%rax)
        movsd   \K*8(%r11,%rax), %xmm9
        maxsd   %xmm10, %xmm9
        movsd   %xmm9, \K*8(%r11,%rax)
        .endif
.endm

/* ---- macro: compute U and F for one side ---- */
.macro COMPUTE_UF BASEREG, EXTRA, UOFF, FOFF
        movsd   \EXTRA+0(\BASEREG,%rax), %xmm0
        movsd   \EXTRA+8(\BASEREG,%rax), %xmm1
        movsd   \EXTRA+16(\BASEREG,%rax), %xmm2
        movsd   \EXTRA+24(\BASEREG,%rax), %xmm3
        movsd   \EXTRA+32(\BASEREG,%rax), %xmm4
        movsd   \EXTRA+48(\BASEREG,%rax), %xmm5

        movsd   %xmm0, \UOFF(%r8)

        movsd   %xmm0, %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, \UOFF+8(%r8)

        movsd   %xmm0, %xmm6
        mulsd   %xmm2, %xmm6
        movsd   %xmm6, \UOFF+16(%r8)

        movsd   %xmm0, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, \UOFF+24(%r8)

        movsd   %xmm1, %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm2, %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm3, %xmm7
        mulsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm0, %xmm6
        movsd   c_050(%rip), %xmm7
        mulsd   %xmm7, %xmm6
        addsd   %xmm5, %xmm6
        movsd   %xmm6, \UOFF+32(%r8)

        movsd   \UOFF(%r8), %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, \FOFF(%r8)

        movsd   \UOFF+8(%r8), %xmm6
        mulsd   %xmm1, %xmm6
        addsd   %xmm4, %xmm6
        movsd   %xmm6, \FOFF+8(%r8)

        movsd   \UOFF+16(%r8), %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, \FOFF+16(%r8)

        movsd   \UOFF+24(%r8), %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, \FOFF+24(%r8)

        movsd   \UOFF+32(%r8), %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, \FOFF+32(%r8)
.endm

ni_faceflux:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        mov     %rsp, %rbp

        mov     %rdi, %r12      /* n */
        mov     %rsi, %r13      /* q */
        mov     %rdx, %r14      /* shock */
        mov     %rcx, %rbx      /* hybrid */
        mov     %r8, %r15       /* flux */

        lea     2(%r12), %r9    /* m = n+2 */
        imul    $112, %r9, %rcx
        add     $416, %rcx
        add     $15, %rcx
        and     $-16, %rcx
        sub     %rcx, %rsp
        mov     %rsp, %r8        /* scratch base */
        lea     416(%r8), %r10   /* left_base */
        imul    $56, %r9, %rax
        lea     (%r10,%rax), %r11 /* right_base */

        movsd   %xmm0, (%r8)    /* tiny */
        movsd   %xmm1, 8(%r8)   /* smalldens */
        movsd   %xmm2, 16(%r8)  /* smallpres */
        movsd   %xmm3, 24(%r8)  /* cvisc */

        /* ===== Step 1+2: per-cell flatten + reconstruction ===== */
        mov     %r9, %rcx
        xor     %eax, %eax
        mov     $112, %rsi
idx_loop:
        lea     (%r13,%rsi), %rdx

        movsd   -24(%rdx), %xmm4
        movsd   88(%rdx), %xmm5
        movsd   %xmm5, %xmm6
        subsd   %xmm4, %xmm6
        andpd   abs_mask(%rip), %xmm6

        movsd   -80(%rdx), %xmm7
        movsd   144(%rdx), %xmm8
        movsd   %xmm8, %xmm9
        subsd   %xmm7, %xmm9
        andpd   abs_mask(%rip), %xmm9

        movsd   c_1e99(%rip), %xmm10
        maxsd   %xmm10, %xmm9
        movsd   %xmm6, %xmm11
        divsd   %xmm9, %xmm11

        movsd   40(%rdx), %xmm12
        movsd   32(%rdx), %xmm13
        mulsd   %xmm13, %xmm12
        movsd   %xmm6, %xmm14
        divsd   %xmm12, %xmm14

        movsd   c_085(%rip), %xmm15
        subsd   %xmm11, %xmm15
        movsd   c_010(%rip), %xmm9
        divsd   %xmm9, %xmm15
        movsd   c_1(%rip), %xmm10
        minsd   %xmm10, %xmm15
        xorpd   %xmm9, %xmm9
        maxsd   %xmm9, %xmm15

        movsd   c_1(%rip), %xmm3
        movsd   8(%rdx), %xmm4
        movsd   64(%rdx), %xmm5
        ucomisd %xmm4, %xmm5
        jae     flat_skip
        movsd   c_075(%rip), %xmm6
        subsd   %xmm14, %xmm6
        movsd   c_050(%rip), %xmm7
        divsd   %xmm7, %xmm6
        movsd   c_1(%rip), %xmm8
        minsd   %xmm8, %xmm6
        maxsd   %xmm15, %xmm6
        movsd   %xmm6, %xmm3
flat_skip:
        movsd   c_1(%rip), %xmm9
        minsd   %xmm9, %xmm3
        movsd   %xmm3, 32(%r8)

        .irp K,0,1,2,3,4,5,6
        RECON \K
        .endr

        add     $56, %rax
        add     $56, %rsi
        dec     %rcx
        jnz     idx_loop

        /* ===== Step 3+4: per-face Riemann flux + viscosity ===== */
        mov     %r12, %rcx
        inc     %rcx
        xor     %eax, %eax
        mov     $112, %rsi
        xor     %edi, %edi
        xor     %r9d, %r9d

face_loop:
        movsd   (%r11,%rax), %xmm0
        movsd   56(%r10,%rax), %xmm1
        minsd   %xmm1, %xmm0
        movsd   32(%r11,%rax), %xmm1
        minsd   %xmm1, %xmm0
        movsd   88(%r10,%rax), %xmm1
        minsd   %xmm1, %xmm0
        movsd   (%r8), %xmm1
        ucomisd %xmm1, %xmm0
        jb      face_zero

        COMPUTE_UF %r11, 0, 32, 112
        COMPUTE_UF %r10, 56, 72, 152

        movsd   40(%r11,%rax), %xmm0
        movsd   32(%r11,%rax), %xmm1
        mulsd   %xmm1, %xmm0
        movsd   (%r11,%rax), %xmm1
        divsd   %xmm1, %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, 192(%r8)

        movsd   96(%r10,%rax), %xmm0
        movsd   88(%r10,%rax), %xmm1
        mulsd   %xmm1, %xmm0
        movsd   56(%r10,%rax), %xmm1
        divsd   %xmm1, %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, 200(%r8)

        movsd   8(%r11,%rax), %xmm0
        movsd   192(%r8), %xmm1
        movsd   %xmm0, %xmm2
        subsd   %xmm1, %xmm2
        movsd   %xmm0, %xmm3
        addsd   %xmm1, %xmm3
        movsd   64(%r10,%rax), %xmm4
        movsd   200(%r8), %xmm5
        movsd   %xmm4, %xmm6
        subsd   %xmm5, %xmm6
        movsd   %xmm4, %xmm7
        addsd   %xmm5, %xmm7
        minsd   %xmm6, %xmm2
        maxsd   %xmm7, %xmm3
        movsd   %xmm2, 208(%r8)
        movsd   %xmm3, 216(%r8)

        xor     %r12d, %r12d
        test    %rbx, %rbx
        jz      mode_done
        mov     (%r14,%rdi), %rdx
        or      8(%r14,%rdi), %rdx
        jz      mode_done
        mov     $1, %r12
mode_done:
        movsd   208(%r8), %xmm0
        xorpd   %xmm1, %xmm1
        test    %r12, %r12
        jz      sl_std_chk
        ucomisd %xmm1, %xmm0
        ja      do_copyFL
        jmp     sl_done
sl_std_chk:
        ucomisd %xmm1, %xmm0
        jae     do_copyFL
sl_done:
        movsd   216(%r8), %xmm0
        ucomisd %xmm1, %xmm0
        jb      do_copyFR
        test    %r12, %r12
        jnz     do_hll_middle
        jmp     do_hllc_middle

do_copyFL:
        .irp I,0,1,2,3,4
        movsd   112+\I*8(%r8), %xmm0
        movsd   %xmm0, 304+\I*8(%r8)
        .endr
        jmp     after_riemann

do_copyFR:
        .irp I,0,1,2,3,4
        movsd   152+\I*8(%r8), %xmm0
        movsd   %xmm0, 304+\I*8(%r8)
        .endr
        jmp     after_riemann

do_hll_middle:
        movsd   208(%r8), %xmm2
        movsd   216(%r8), %xmm3
        movsd   %xmm3, %xmm4
        subsd   %xmm2, %xmm4
        movsd   %xmm3, %xmm5
        mulsd   %xmm2, %xmm5
        .irp I,0,1,2,3,4
        movsd   112+\I*8(%r8), %xmm6
        mulsd   %xmm3, %xmm6
        movsd   152+\I*8(%r8), %xmm7
        mulsd   %xmm2, %xmm7
        subsd   %xmm7, %xmm6
        movsd   72+\I*8(%r8), %xmm8
        movsd   32+\I*8(%r8), %xmm9
        subsd   %xmm9, %xmm8
        mulsd   %xmm5, %xmm8
        addsd   %xmm8, %xmm6
        divsd   %xmm4, %xmm6
        movsd   %xmm6, 304+\I*8(%r8)
        .endr
        jmp     after_riemann

do_hllc_middle:
        movsd   (%r11,%rax), %xmm0
        movsd   208(%r8), %xmm1
        movsd   8(%r11,%rax), %xmm2
        movsd   %xmm1, %xmm3
        subsd   %xmm2, %xmm3
        mulsd   %xmm0, %xmm3
        movsd   %xmm3, 224(%r8)

        movsd   56(%r10,%rax), %xmm0
        movsd   216(%r8), %xmm1
        movsd   64(%r10,%rax), %xmm2
        movsd   %xmm1, %xmm3
        subsd   %xmm2, %xmm3
        mulsd   %xmm0, %xmm3
        movsd   %xmm3, 232(%r8)

        movsd   232(%r8), %xmm0
        movsd   64(%r10,%rax), %xmm1
        mulsd   %xmm1, %xmm0
        movsd   224(%r8), %xmm2
        movsd   8(%r11,%rax), %xmm3
        mulsd   %xmm3, %xmm2
        subsd   %xmm2, %xmm0
        movsd   32(%r11,%rax), %xmm2
        addsd   %xmm2, %xmm0
        movsd   88(%r10,%rax), %xmm2
        subsd   %xmm2, %xmm0
        movsd   232(%r8), %xmm4
        movsd   224(%r8), %xmm5
        subsd   %xmm5, %xmm4
        divsd   %xmm4, %xmm0
        movsd   %xmm0, 240(%r8)

        movsd   240(%r8), %xmm0
        movsd   8(%r11,%rax), %xmm1
        subsd   %xmm1, %xmm0
        movsd   224(%r8), %xmm2
        mulsd   %xmm2, %xmm0
        movsd   32(%r11,%rax), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 248(%r8)

        movsd   240(%r8), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jae     use_L2
        movsd   216(%r8), %xmm2
        movsd   %xmm2, 352(%r8)
        movsd   56(%r10,%rax), %xmm3
        movsd   %xmm3, 360(%r8)
        movsd   64(%r10,%rax), %xmm3
        movsd   %xmm3, 368(%r8)
        movsd   88(%r10,%rax), %xmm3
        movsd   %xmm3, 376(%r8)
        mov     $72, %r12
        mov     $152, %rdx
        jmp     k_chosen2
use_L2:
        movsd   208(%r8), %xmm2
        movsd   %xmm2, 352(%r8)
        movsd   (%r11,%rax), %xmm3
        movsd   %xmm3, 360(%r8)
        movsd   8(%r11,%rax), %xmm3
        movsd   %xmm3, 368(%r8)
        movsd   32(%r11,%rax), %xmm3
        movsd   %xmm3, 376(%r8)
        mov     $32, %r12
        mov     $112, %rdx
k_chosen2:
        movsd   352(%r8), %xmm0
        movsd   368(%r8), %xmm1
        movsd   %xmm0, %xmm2
        subsd   %xmm1, %xmm2
        movsd   240(%r8), %xmm3
        movsd   %xmm0, %xmm4
        subsd   %xmm3, %xmm4
        movsd   %xmm2, 384(%r8)
        movsd   %xmm4, 392(%r8)

        movsd   360(%r8), %xmm0
        mulsd   %xmm2, %xmm0
        divsd   %xmm4, %xmm0
        movsd   %xmm0, 256(%r8)
        movsd   %xmm0, %xmm5
        mulsd   %xmm3, %xmm5
        movsd   %xmm5, 264(%r8)

        movsd   16(%r8,%r12), %xmm0
        mulsd   %xmm2, %xmm0
        divsd   %xmm4, %xmm0
        movsd   %xmm0, 272(%r8)

        movsd   24(%r8,%r12), %xmm0
        mulsd   %xmm2, %xmm0
        divsd   %xmm4, %xmm0
        movsd   %xmm0, 280(%r8)

        movsd   32(%r8,%r12), %xmm0
        mulsd   %xmm2, %xmm0
        movsd   248(%r8), %xmm1
        mulsd   %xmm3, %xmm1
        addsd   %xmm1, %xmm0
        movsd   376(%r8), %xmm1
        movsd   368(%r8), %xmm5
        mulsd   %xmm5, %xmm1
        subsd   %xmm1, %xmm0
        divsd   %xmm4, %xmm0
        movsd   %xmm0, 288(%r8)

        movsd   352(%r8), %xmm6
        .irp I,0,1,2,3,4
        movsd   256+\I*8(%r8), %xmm0
        movsd   \I*8(%r8,%r12), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   %xmm6, %xmm0
        movsd   \I*8(%r8,%rdx), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 304+\I*8(%r8)
        .endr
        jmp     after_riemann

do_copyFL_jmp:
        jmp     do_copyFL

face_zero:
        .irp I,0,1,2,3,4
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 304+\I*8(%r8)
        .endr

after_riemann:
        movsd   24(%r8), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        je      visc_skip

        movsd   8(%r13,%rsi), %xmm2
        movsd   64(%r13,%rsi), %xmm3
        movsd   %xmm2, %xmm4
        subsd   %xmm3, %xmm4
        xorpd   %xmm5, %xmm5
        maxsd   %xmm5, %xmm4
        mulsd   %xmm0, %xmm4

        movsd   (%r13,%rsi), %xmm0
        movsd   56(%r13,%rsi), %xmm1
        movsd   %xmm0, %xmm2
        subsd   %xmm1, %xmm2
        mulsd   %xmm4, %xmm2
        addsd   304(%r8), %xmm2
        movsd   %xmm2, 304(%r8)

        movsd   (%r13,%rsi), %xmm0
        movsd   8(%r13,%rsi), %xmm1
        mulsd   %xmm1, %xmm0
        movsd   56(%r13,%rsi), %xmm1
        movsd   64(%r13,%rsi), %xmm5
        mulsd   %xmm5, %xmm1
        subsd   %xmm1, %xmm0
        mulsd   %xmm4, %xmm0
        addsd   312(%r8), %xmm0
        movsd   %xmm0, 312(%r8)

        movsd   (%r13,%rsi), %xmm0
        movsd   16(%r13,%rsi), %xmm1
        mulsd   %xmm1, %xmm0
        movsd   56(%r13,%rsi), %xmm1
        movsd   72(%r13,%rsi), %xmm5
        mulsd   %xmm5, %xmm1
        subsd   %xmm1, %xmm0
        mulsd   %xmm4, %xmm0
        addsd   320(%r8), %xmm0
        movsd   %xmm0, 320(%r8)

        movsd   (%r13,%rsi), %xmm0
        movsd   24(%r13,%rsi), %xmm1
        mulsd   %xmm1, %xmm0
        movsd   56(%r13,%rsi), %xmm1
        movsd   80(%r13,%rsi), %xmm5
        mulsd   %xmm5, %xmm1
        subsd   %xmm1, %xmm0
        mulsd   %xmm4, %xmm0
        addsd   328(%r8), %xmm0
        movsd   %xmm0, 328(%r8)

        movsd   8(%r13,%rsi), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%r13,%rsi), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%r13,%rsi), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   (%r13,%rsi), %xmm1
        mulsd   %xmm1, %xmm0
        movsd   c_050(%rip), %xmm1
        mulsd   %xmm1, %xmm0
        movsd   48(%r13,%rsi), %xmm1
        addsd   %xmm1, %xmm0

        movsd   64(%r13,%rsi), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   72(%r13,%rsi), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   80(%r13,%rsi), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   56(%r13,%rsi), %xmm2
        mulsd   %xmm2, %xmm1
        movsd   c_050(%rip), %xmm2
        mulsd   %xmm2, %xmm1
        movsd   104(%r13,%rsi), %xmm2
        addsd   %xmm2, %xmm1

        subsd   %xmm1, %xmm0
        mulsd   %xmm4, %xmm0
        addsd   336(%r8), %xmm0
        movsd   %xmm0, 336(%r8)

visc_skip:
        .irp I,0,1,2,3,4
        movsd   304+\I*8(%r8), %xmm0
        movsd   %xmm0, \I*8(%r15,%r9)
        .endr

        add     $56, %rax
        add     $56, %rsi
        add     $8, %rdi
        add     $40, %r9
        dec     %rcx
        jnz     face_loop

        mov     %rbp, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
