/* spark_weno: fifth-order WENO-Z reconstruction, x86-64 SysV, AT&T syntax */

        .section .rodata
        .align 16
c_absmask:
        .quad 0x7FFFFFFFFFFFFFFF
        .quad 0x7FFFFFFFFFFFFFFF
        .align 8
c_2:      .double 2.0
c_3:      .double 3.0
c_4:      .double 4.0
c_5:      .double 5.0
c_7:      .double 7.0
c_11:     .double 11.0
c_13_12:  .double 1.0833333333333333
c_1_4:    .double 0.25
c_1_6:    .double 0.16666666666666666
c_eps:    .double 1e-36
c_one:    .double 1.0
c_0_1:    .double 0.1
c_0_6:    .double 0.6
c_0_3:    .double 0.3

/*
 * Per-variable WENO-Z reconstruction.
 * Inputs (fixed across all calls within one cell):
 *   %r9  = pointer to cell (i-2) variable block (s0 base)
 *   %r10 = pointer to qm cell-i variable block
 *   %r11 = pointer to qp cell-i variable block
 *   %xmm13 = flat[i]
 * \off = byte offset of the variable within a 7-double cell block (0..48)
 *
 * Scratch registers used: xmm0-xmm12 (xmm13,14,15 preserved)
 */
        .macro DOVAR off
        movsd   \off(%r9), %xmm0
        movsd   56+\off(%r9), %xmm1
        movsd   112+\off(%r9), %xmm2
        movsd   168+\off(%r9), %xmm3
        movsd   224+\off(%r9), %xmm4

        /* b1 term A: (s0 - 2*s1 + s2)^2 * 13/12 */
        movsd   %xmm1, %xmm5
        mulsd   c_2(%rip), %xmm5
        movsd   %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   c_13_12(%rip), %xmm6

        /* b1 term B: (s0 - 4*s1 + 3*s2)^2 * 1/4 */
        movsd   %xmm1, %xmm5
        mulsd   c_4(%rip), %xmm5
        movsd   %xmm0, %xmm7
        subsd   %xmm5, %xmm7
        movsd   %xmm2, %xmm5
        mulsd   c_3(%rip), %xmm5
        addsd   %xmm5, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   c_1_4(%rip), %xmm7

        addsd   %xmm7, %xmm6
        movsd   %xmm6, %xmm9           /* b1 */

        /* b2 term A: (s1 - 2*s2 + s3)^2 * 13/12 */
        movsd   %xmm2, %xmm5
        mulsd   c_2(%rip), %xmm5
        movsd   %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   c_13_12(%rip), %xmm6

        /* b2 term B: (s1 - s3)^2 * 1/4 */
        movsd   %xmm1, %xmm7
        subsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   c_1_4(%rip), %xmm7

        addsd   %xmm7, %xmm6
        movsd   %xmm6, %xmm10          /* b2 */

        /* b3 term A: (s2 - 2*s3 + s4)^2 * 13/12 */
        movsd   %xmm3, %xmm5
        mulsd   c_2(%rip), %xmm5
        movsd   %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   c_13_12(%rip), %xmm6

        /* b3 term B: (3*s2 - 4*s3 + s4)^2 * 1/4 */
        movsd   %xmm2, %xmm5
        mulsd   c_3(%rip), %xmm5
        movsd   %xmm3, %xmm7
        mulsd   c_4(%rip), %xmm7
        subsd   %xmm7, %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   c_1_4(%rip), %xmm5

        addsd   %xmm5, %xmm6
        movsd   %xmm6, %xmm11          /* b3 */

        /* tau = |b1 - b3| */
        movsd   %xmm9, %xmm6
        subsd   %xmm11, %xmm6
        andpd   c_absmask(%rip), %xmm6

        /* c1 = 1 + tau/(b1+eps) */
        movsd   %xmm9, %xmm5
        addsd   c_eps(%rip), %xmm5
        movsd   %xmm6, %xmm7
        divsd   %xmm5, %xmm7
        addsd   c_one(%rip), %xmm7     /* c1 */

        /* c2 = 1 + tau/(b2+eps) */
        movsd   %xmm10, %xmm5
        addsd   c_eps(%rip), %xmm5
        movsd   %xmm6, %xmm8
        divsd   %xmm5, %xmm8
        addsd   c_one(%rip), %xmm8     /* c2 */

        /* c3 = 1 + tau/(b3+eps) */
        movsd   %xmm11, %xmm5
        addsd   c_eps(%rip), %xmm5
        movsd   %xmm6, %xmm9
        divsd   %xmm5, %xmm9
        addsd   c_one(%rip), %xmm9     /* c3 */

        /* cand1r = (2*s0 - 7*s1 + 11*s2)/6 */
        movsd   %xmm0, %xmm5
        mulsd   c_2(%rip), %xmm5
        movsd   %xmm1, %xmm6
        mulsd   c_7(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movsd   %xmm2, %xmm6
        mulsd   c_11(%rip), %xmm6
        addsd   %xmm6, %xmm5
        mulsd   c_1_6(%rip), %xmm5
        movsd   %xmm5, %xmm10          /* cand1r */

        /* cand2r = (-s1 + 5*s2 + 2*s3)/6 */
        movsd   %xmm2, %xmm5
        mulsd   c_5(%rip), %xmm5
        subsd   %xmm1, %xmm5
        movsd   %xmm3, %xmm6
        mulsd   c_2(%rip), %xmm6
        addsd   %xmm6, %xmm5
        mulsd   c_1_6(%rip), %xmm5
        movsd   %xmm5, %xmm11          /* cand2r */

        /* cand3r = (2*s2 + 5*s3 - s4)/6 */
        movsd   %xmm2, %xmm5
        mulsd   c_2(%rip), %xmm5
        movsd   %xmm3, %xmm6
        mulsd   c_5(%rip), %xmm6
        addsd   %xmm6, %xmm5
        subsd   %xmm4, %xmm5
        mulsd   c_1_6(%rip), %xmm5
        movsd   %xmm5, %xmm12          /* cand3r */

        /* right(raw) = (0.1*c1*cand1r + 0.6*c2*cand2r + 0.3*c3*cand3r) / (0.1*c1+0.6*c2+0.3*c3) */
        movsd   %xmm7, %xmm6
        mulsd   c_0_1(%rip), %xmm6
        movsd   %xmm6, %xmm5
        mulsd   %xmm10, %xmm6

        movsd   %xmm8, %xmm10
        mulsd   c_0_6(%rip), %xmm10
        addsd   %xmm10, %xmm5
        mulsd   %xmm11, %xmm10
        addsd   %xmm10, %xmm6

        movsd   %xmm9, %xmm11
        mulsd   c_0_3(%rip), %xmm11
        addsd   %xmm11, %xmm5
        mulsd   %xmm12, %xmm11
        addsd   %xmm11, %xmm6

        divsd   %xmm5, %xmm6
        movsd   %xmm6, %xmm10          /* right raw */

        /* cand1l = (-s0 + 5*s1 + 2*s2)/6 */
        movsd   %xmm1, %xmm5
        mulsd   c_5(%rip), %xmm5
        subsd   %xmm0, %xmm5
        movsd   %xmm2, %xmm6
        mulsd   c_2(%rip), %xmm6
        addsd   %xmm6, %xmm5
        mulsd   c_1_6(%rip), %xmm5
        movsd   %xmm5, %xmm11          /* cand1l */

        /* cand2l = (2*s1 + 5*s2 - s3)/6 */
        movsd   %xmm1, %xmm5
        mulsd   c_2(%rip), %xmm5
        movsd   %xmm2, %xmm6
        mulsd   c_5(%rip), %xmm6
        addsd   %xmm6, %xmm5
        subsd   %xmm3, %xmm5
        mulsd   c_1_6(%rip), %xmm5
        movsd   %xmm5, %xmm12          /* cand2l */

        /* cand3l = (11*s2 - 7*s3 + 2*s4)/6 */
        movsd   %xmm2, %xmm5
        mulsd   c_11(%rip), %xmm5
        movsd   %xmm3, %xmm6
        mulsd   c_7(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movsd   %xmm4, %xmm6
        mulsd   c_2(%rip), %xmm6
        addsd   %xmm6, %xmm5
        mulsd   c_1_6(%rip), %xmm5
        movsd   %xmm5, %xmm6           /* cand3l */

        /* left(raw) = (0.3*c1*cand1l + 0.6*c2*cand2l + 0.1*c3*cand3l) / (0.3*c1+0.6*c2+0.1*c3) */
        movsd   %xmm7, %xmm0
        mulsd   c_0_3(%rip), %xmm0
        movsd   %xmm0, %xmm5
        mulsd   %xmm11, %xmm0

        movsd   %xmm8, %xmm1
        mulsd   c_0_6(%rip), %xmm1
        addsd   %xmm1, %xmm5
        mulsd   %xmm12, %xmm1
        addsd   %xmm1, %xmm0

        movsd   %xmm9, %xmm3
        mulsd   c_0_1(%rip), %xmm3
        addsd   %xmm3, %xmm5
        mulsd   %xmm6, %xmm3
        addsd   %xmm3, %xmm0

        divsd   %xmm5, %xmm0           /* left raw */

        /* mix with flattening: face = s2 + flat*(face-s2); s2 still in xmm2 */
        movsd   %xmm10, %xmm4
        subsd   %xmm2, %xmm4
        mulsd   %xmm13, %xmm4
        addsd   %xmm2, %xmm4           /* right_mixed */

        movsd   %xmm0, %xmm1
        subsd   %xmm2, %xmm1
        mulsd   %xmm13, %xmm1
        addsd   %xmm2, %xmm1           /* left_mixed */

        /* monotonic check: if (right-s2)*(s2-left) <= 0 -> both become s2 */
        movsd   %xmm4, %xmm5
        subsd   %xmm2, %xmm5
        movsd   %xmm2, %xmm6
        subsd   %xmm1, %xmm6
        mulsd   %xmm6, %xmm5

        xorpd   %xmm3, %xmm3
        cmpsd   $2, %xmm3, %xmm5       /* xmm5 = mask: (product <= 0) ? all1 : 0 */

        movapd  %xmm5, %xmm6
        andpd   %xmm2, %xmm6
        movapd  %xmm5, %xmm7
        andnpd  %xmm4, %xmm7
        orpd    %xmm7, %xmm6           /* right final */

        movapd  %xmm5, %xmm7
        andpd   %xmm2, %xmm7
        movapd  %xmm5, %xmm8
        andnpd  %xmm1, %xmm8
        orpd    %xmm8, %xmm7           /* left final */

        movsd   %xmm6, \off(%r11)      /* qp = right face */
        movsd   %xmm7, \off(%r10)      /* qm = left face */
        .endm

        .text
        .globl spark_weno
        .type spark_weno, @function
spark_weno:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12      /* n */
        mov     %rsi, %r13      /* q */
        mov     %rdx, %r14      /* flat */
        mov     %rcx, %r15      /* qm */
        mov     %r8,  %rbx      /* qp */
        movaps  %xmm0, %xmm14   /* smalldens */
        movaps  %xmm1, %xmm15   /* smallpres */

        xor     %rax, %rax
.Lloop:
        cmp     %r12, %rax
        jge     .Ldone

        mov     %rax, %r8
        imul    $56, %r8
        lea     (%r13,%r8), %r9
        lea     (%r15,%r8), %r10
        lea     (%rbx,%r8), %r11

        movsd   (%r14,%rax,8), %xmm13

        DOVAR 0
        DOVAR 8
        DOVAR 16
        DOVAR 24
        DOVAR 32
        DOVAR 40
        DOVAR 48

        movsd   (%r10), %xmm0
        maxsd   %xmm14, %xmm0
        movsd   %xmm0, (%r10)
        movsd   (%r11), %xmm0
        maxsd   %xmm14, %xmm0
        movsd   %xmm0, (%r11)

        movsd   32(%r10), %xmm0
        maxsd   %xmm15, %xmm0
        movsd   %xmm0, 32(%r10)
        movsd   32(%r11), %xmm0
        maxsd   %xmm15, %xmm0
        movsd   %xmm0, 32(%r11)

        inc     %rax
        jmp     .Lloop

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size spark_weno, .-spark_weno
