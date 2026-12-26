/* spark_weno: 5th-order WENO-Z reconstruction, x86-64 SysV, AT&T syntax */

        .section .rodata
        .align 8
CONST_ONE:      .double 1.0
CONST_TWO:      .double 2.0
CONST_THREE:    .double 3.0
CONST_FOUR:     .double 4.0
CONST_FIVE:     .double 5.0
CONST_SIX:      .double 6.0
CONST_SEVEN:    .double 7.0
CONST_ELEVEN:   .double 11.0
CONST_QUARTER:  .double 0.25
CONST_13_12:    .double 1.0833333333333333
CONST_EPS:      .double 1e-36
CONST_01:       .double 0.1
CONST_06:       .double 0.6
CONST_03:       .double 0.3
        .align 16
ABS_MASK:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff

        .text
        .globl spark_weno
        .type spark_weno,@function

/*
 * Register map inside the per-variable macro:
 *   xmm0..xmm4  = s0,s1,s2,s3,s4   (s2 kept alive the whole macro)
 *   xmm5,6,7    = b1,b2,b3  -> later c1,c2,c3
 *   xmm8        = tau, later right_raw
 *   xmm9,10,11  = R1,R2,R3 (then scratch), L1 consumer scratch etc.
 *   xmm12,13,14 = L1,L2,L3 (then scratch)
 *   xmm15       = scratch
 *   r10 = q_ptr, r11 = qm_ptr, r8 = qp_ptr, r14 = flat base, rax = i
 */
        .macro do_var off
        movsd   \off(%r10), %xmm0
        movsd   56+\off(%r10), %xmm1
        movsd   112+\off(%r10), %xmm2
        movsd   168+\off(%r10), %xmm3
        movsd   224+\off(%r10), %xmm4

        /* ---- b1 -> xmm5 ---- */
        movapd  %xmm1, %xmm15
        addsd   %xmm1, %xmm15            /* 2*s1 */
        movapd  %xmm0, %xmm9
        subsd   %xmm15, %xmm9
        addsd   %xmm2, %xmm9             /* t1 */
        mulsd   %xmm9, %xmm9             /* t1^2 */

        movapd  %xmm1, %xmm15
        mulsd   CONST_FOUR(%rip), %xmm15 /* 4*s1 */
        movapd  %xmm0, %xmm5
        subsd   %xmm15, %xmm5
        movapd  %xmm2, %xmm15
        mulsd   CONST_THREE(%rip), %xmm15 /* 3*s2 */
        addsd   %xmm15, %xmm5            /* t2 */
        mulsd   %xmm5, %xmm5             /* t2^2 */

        mulsd   CONST_13_12(%rip), %xmm9
        mulsd   CONST_QUARTER(%rip), %xmm5
        addsd   %xmm9, %xmm5             /* b1 */

        /* ---- b2 -> xmm6 ---- */
        movapd  %xmm2, %xmm15
        addsd   %xmm2, %xmm15            /* 2*s2 */
        movapd  %xmm1, %xmm9
        subsd   %xmm15, %xmm9
        addsd   %xmm3, %xmm9             /* t3 */
        mulsd   %xmm9, %xmm9

        movapd  %xmm1, %xmm6
        subsd   %xmm3, %xmm6             /* t4 */
        mulsd   %xmm6, %xmm6

        mulsd   CONST_13_12(%rip), %xmm9
        mulsd   CONST_QUARTER(%rip), %xmm6
        addsd   %xmm9, %xmm6             /* b2 */

        /* ---- b3 -> xmm7 ---- */
        movapd  %xmm3, %xmm15
        addsd   %xmm3, %xmm15            /* 2*s3 */
        movapd  %xmm2, %xmm9
        subsd   %xmm15, %xmm9
        addsd   %xmm4, %xmm9             /* t5 */
        mulsd   %xmm9, %xmm9

        movapd  %xmm2, %xmm7
        mulsd   CONST_THREE(%rip), %xmm7 /* 3*s2 */
        movapd  %xmm3, %xmm15
        mulsd   CONST_FOUR(%rip), %xmm15 /* 4*s3 */
        subsd   %xmm15, %xmm7
        addsd   %xmm4, %xmm7             /* t6 */
        mulsd   %xmm7, %xmm7

        mulsd   CONST_13_12(%rip), %xmm9
        mulsd   CONST_QUARTER(%rip), %xmm7
        addsd   %xmm9, %xmm7             /* b3 */

        /* ---- tau -> xmm8 ---- */
        movapd  %xmm5, %xmm8
        subsd   %xmm7, %xmm8
        andpd   ABS_MASK(%rip), %xmm8

        /* ---- c1 -> xmm5 ---- */
        movapd  %xmm5, %xmm15
        addsd   CONST_EPS(%rip), %xmm15
        movapd  %xmm8, %xmm9
        divsd   %xmm15, %xmm9
        addsd   CONST_ONE(%rip), %xmm9
        movapd  %xmm9, %xmm5

        /* ---- c2 -> xmm6 ---- */
        movapd  %xmm6, %xmm15
        addsd   CONST_EPS(%rip), %xmm15
        movapd  %xmm8, %xmm9
        divsd   %xmm15, %xmm9
        addsd   CONST_ONE(%rip), %xmm9
        movapd  %xmm9, %xmm6

        /* ---- c3 -> xmm7 ---- */
        movapd  %xmm7, %xmm15
        addsd   CONST_EPS(%rip), %xmm15
        movapd  %xmm8, %xmm9
        divsd   %xmm15, %xmm9
        addsd   CONST_ONE(%rip), %xmm9
        movapd  %xmm9, %xmm7

        /* ---- R1,R2,R3 -> xmm9,10,11 ---- */
        movapd  %xmm0, %xmm9
        mulsd   CONST_TWO(%rip), %xmm9
        movapd  %xmm1, %xmm15
        mulsd   CONST_SEVEN(%rip), %xmm15
        subsd   %xmm15, %xmm9
        movapd  %xmm2, %xmm15
        mulsd   CONST_ELEVEN(%rip), %xmm15
        addsd   %xmm15, %xmm9             /* R1 */

        movapd  %xmm2, %xmm10
        mulsd   CONST_FIVE(%rip), %xmm10
        subsd   %xmm1, %xmm10
        movapd  %xmm3, %xmm15
        mulsd   CONST_TWO(%rip), %xmm15
        addsd   %xmm15, %xmm10             /* R2 */

        movapd  %xmm2, %xmm11
        mulsd   CONST_TWO(%rip), %xmm11
        movapd  %xmm3, %xmm15
        mulsd   CONST_FIVE(%rip), %xmm15
        addsd   %xmm15, %xmm11
        subsd   %xmm4, %xmm11              /* R3 */

        /* ---- L1,L2,L3 -> xmm12,13,14 ---- */
        movapd  %xmm1, %xmm12
        mulsd   CONST_FIVE(%rip), %xmm12
        subsd   %xmm0, %xmm12
        movapd  %xmm2, %xmm15
        mulsd   CONST_TWO(%rip), %xmm15
        addsd   %xmm15, %xmm12              /* L1 */

        movapd  %xmm1, %xmm13
        mulsd   CONST_TWO(%rip), %xmm13
        movapd  %xmm2, %xmm15
        mulsd   CONST_FIVE(%rip), %xmm15
        addsd   %xmm15, %xmm13
        subsd   %xmm3, %xmm13               /* L2 */

        movapd  %xmm2, %xmm14
        mulsd   CONST_ELEVEN(%rip), %xmm14
        movapd  %xmm3, %xmm15
        mulsd   CONST_SEVEN(%rip), %xmm15
        subsd   %xmm15, %xmm14
        movapd  %xmm4, %xmm15
        mulsd   CONST_TWO(%rip), %xmm15
        addsd   %xmm15, %xmm14               /* L3 */

        /* ---- right weighted sum -> xmm8 (raw right) ---- */
        movapd  %xmm5, %xmm8
        mulsd   CONST_01(%rip), %xmm8        /* wr1 */
        movapd  %xmm8, %xmm15                /* denR */
        mulsd   %xmm9, %xmm8                 /* wr1*R1 -> numR */

        movapd  %xmm6, %xmm9
        mulsd   CONST_06(%rip), %xmm9        /* wr2 */
        addsd   %xmm9, %xmm15
        mulsd   %xmm10, %xmm9
        addsd   %xmm9, %xmm8

        movapd  %xmm7, %xmm10
        mulsd   CONST_03(%rip), %xmm10       /* wr3 */
        addsd   %xmm10, %xmm15
        mulsd   %xmm11, %xmm10
        addsd   %xmm10, %xmm8

        mulsd   CONST_SIX(%rip), %xmm15
        divsd   %xmm15, %xmm8                /* right_raw */

        /* ---- left weighted sum -> xmm0 (raw left) ---- */
        movapd  %xmm5, %xmm9
        mulsd   CONST_03(%rip), %xmm9        /* wl1 */
        movapd  %xmm9, %xmm15                /* denL */
        mulsd   %xmm12, %xmm9
        movapd  %xmm9, %xmm0                 /* numL */

        movapd  %xmm6, %xmm10
        mulsd   CONST_06(%rip), %xmm10       /* wl2 */
        addsd   %xmm10, %xmm15
        mulsd   %xmm13, %xmm10
        addsd   %xmm10, %xmm0

        movapd  %xmm7, %xmm11
        mulsd   CONST_01(%rip), %xmm11       /* wl3 */
        addsd   %xmm11, %xmm15
        mulsd   %xmm14, %xmm11
        addsd   %xmm11, %xmm0

        mulsd   CONST_SIX(%rip), %xmm15
        divsd   %xmm15, %xmm0                /* left_raw */

        /* ---- mix with flat ---- */
        movsd   (%r14,%rax,8), %xmm1         /* flat_i */

        movapd  %xmm8, %xmm9
        subsd   %xmm2, %xmm9
        mulsd   %xmm1, %xmm9
        movapd  %xmm2, %xmm10
        addsd   %xmm9, %xmm10                /* right_mixed */

        movapd  %xmm0, %xmm11
        subsd   %xmm2, %xmm11
        mulsd   %xmm1, %xmm11
        movapd  %xmm2, %xmm3
        addsd   %xmm11, %xmm3                /* left_mixed */

        /* ---- monotonicity reset ---- */
        movapd  %xmm10, %xmm4
        subsd   %xmm2, %xmm4
        movapd  %xmm2, %xmm12
        subsd   %xmm3, %xmm12
        mulsd   %xmm12, %xmm4
        pxor    %xmm13, %xmm13
        comisd  %xmm13, %xmm4
        ja      .Lskip\@
        movapd  %xmm2, %xmm10
        movapd  %xmm2, %xmm3
.Lskip\@:

        movsd   %xmm3, \off(%r11)
        movsd   %xmm10, \off(%r8)
        .endm

spark_weno:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $16, %rsp

        movsd   %xmm0, (%rsp)     /* smalldens */
        movsd   %xmm1, 8(%rsp)    /* smallpres */

        mov     %rdi, %r12        /* n */
        mov     %rsi, %r13        /* q */
        mov     %rdx, %r14        /* flat */
        mov     %rcx, %r15        /* qm */
        mov     %r8,  %rbx        /* qp */

        xor     %rax, %rax
.Lloop:
        cmp     %r12, %rax
        jge     .Ldone

        imul    $56, %rax, %r9
        lea     (%r13,%r9,1), %r10   /* q_ptr  */
        lea     (%r15,%r9,1), %r11   /* qm_ptr */
        lea     (%rbx,%r9,1), %r8    /* qp_ptr */

        do_var  0
        do_var  8
        do_var  16
        do_var  24
        do_var  32
        do_var  40
        do_var  48

        movsd   (%rsp), %xmm0
        movsd   (%r11), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, (%r11)

        movsd   (%r8), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, (%r8)

        movsd   8(%rsp), %xmm0
        movsd   32(%r11), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 32(%r11)

        movsd   32(%r8), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 32(%r8)

        inc     %rax
        jmp     .Lloop

.Ldone:
        add     $16, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size spark_weno, .-spark_weno
