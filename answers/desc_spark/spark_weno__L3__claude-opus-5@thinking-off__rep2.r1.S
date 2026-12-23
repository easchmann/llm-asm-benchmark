    .section .rodata
    .align 8
.LC13_12:   .double 1.0833333333333333333333333
.LC0_25:    .double 0.25
.LCeps:     .double 1e-36
.LCone:     .double 1.0
.LC0_1:     .double 0.1
.LC0_6:     .double 0.6
.LC0_3:     .double 0.3
.LCsixth:   .double 0.16666666666666666666667
.LCtwo:     .double 2.0
.LCthree:   .double 3.0
.LCfour:    .double 4.0
.LCfive:    .double 5.0
.LCseven:   .double 7.0
.LCeleven:  .double 11.0
    .align 16
.LCabs:     .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff

    .text
    .globl spark_weno
    .type spark_weno, @function

/* void spark_weno(long n, const double *q, const double *flat,
                   double smalldens, double smallpres,
                   double *qm, double *qp)

   rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
   rcx = qm, r8 = qp

   q points at cell -2 var 0, so s0 of cell i (= cell i-2) is at q + 56*i.

   Integer registers (leaf function, no calls, nothing saved needed):
     r9  = n
     r10 = &q[7*i]
     r11 = &qm[7*i]
     rax = &qp[7*i]
     rsi = &flat[i]
     rdi = i
     rcx = v
   Stack (red zone, leaf function => safe):
     -8(%rsp)  = smalldens
     -16(%rsp) = smallpres
*/
spark_weno:
    test    %rdi, %rdi
    jle     .Ldone

    movsd   %xmm0, -8(%rsp)         /* smalldens */
    movsd   %xmm1, -16(%rsp)        /* smallpres */

    mov     %rdi, %r9               /* n */
    mov     %rsi, %r10              /* q */
    mov     %rdx, %rsi              /* flat */
    mov     %rcx, %r11              /* qm */
    mov     %r8,  %rax              /* qp */
    xor     %rdi, %rdi              /* i = 0 */

.Lcell_loop:
    movsd   (%rsi), %xmm15          /* f = flat[i] */
    xor     %rcx, %rcx              /* v = 0 */

.Lvar_loop:
    movsd     0(%r10,%rcx,8), %xmm2 /* s0 */
    movsd    56(%r10,%rcx,8), %xmm3 /* s1 */
    movsd   112(%r10,%rcx,8), %xmm4 /* s2 */
    movsd   168(%r10,%rcx,8), %xmm5 /* s3 */
    movsd   224(%r10,%rcx,8), %xmm6 /* s4 */

    /* ---- b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 ---- */
    movapd  %xmm2, %xmm7
    movapd  %xmm3, %xmm8
    addsd   %xmm8, %xmm8
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .LC13_12(%rip), %xmm7

    movapd  %xmm2, %xmm8
    movapd  %xmm3, %xmm9
    mulsd   .LCfour(%rip), %xmm9
    subsd   %xmm9, %xmm8
    movapd  %xmm4, %xmm9
    mulsd   .LCthree(%rip), %xmm9
    addsd   %xmm9, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .LC0_25(%rip), %xmm8
    addsd   %xmm8, %xmm7            /* b1 */

    /* ---- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 ---- */
    movapd  %xmm3, %xmm8
    movapd  %xmm4, %xmm9
    addsd   %xmm9, %xmm9
    subsd   %xmm9, %xmm8
    addsd   %xmm5, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .LC13_12(%rip), %xmm8

    movapd  %xmm3, %xmm9
    subsd   %xmm5, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   .LC0_25(%rip), %xmm9
    addsd   %xmm9, %xmm8            /* b2 */

    /* ---- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 ---- */
    movapd  %xmm4, %xmm9
    movapd  %xmm5, %xmm10
    addsd   %xmm10, %xmm10
    subsd   %xmm10, %xmm9
    addsd   %xmm6, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   .LC13_12(%rip), %xmm9

    movapd  %xmm4, %xmm10
    mulsd   .LCthree(%rip), %xmm10
    movapd  %xmm5, %xmm11
    mulsd   .LCfour(%rip), %xmm11
    subsd   %xmm11, %xmm10
    addsd   %xmm6, %xmm10
    mulsd   %xmm10, %xmm10
    mulsd   .LC0_25(%rip), %xmm10
    addsd   %xmm10, %xmm9           /* b3 */

    /* tau = |b1 - b3| */
    movapd  %xmm7, %xmm10
    subsd   %xmm9, %xmm10
    andpd   .LCabs(%rip), %xmm10    /* tau */

    /* c_k = 1 + tau/(b_k + 1e-36) */
    movsd   .LCeps(%rip), %xmm11
    addsd   %xmm11, %xmm7
    addsd   %xmm11, %xmm8
    addsd   %xmm11, %xmm9
    movsd   .LCone(%rip), %xmm11

    movapd  %xmm10, %xmm12
    divsd   %xmm7, %xmm12
    addsd   %xmm11, %xmm12          /* c1 */
    movapd  %xmm10, %xmm13
    divsd   %xmm8, %xmm13
    addsd   %xmm11, %xmm13          /* c2 */
    divsd   %xmm9, %xmm10
    addsd   %xmm11, %xmm10          /* c3 */

    /* ================= right face (weights 0.1 c1, 0.6 c2, 0.3 c3) ========= */
    movapd  %xmm12, %xmm7
    mulsd   .LC0_1(%rip), %xmm7
    movapd  %xmm13, %xmm8
    mulsd   .LC0_6(%rip), %xmm8
    movapd  %xmm10, %xmm9
    mulsd   .LC0_3(%rip), %xmm9

    movapd  %xmm7, %xmm11
    addsd   %xmm8, %xmm11
    addsd   %xmm9, %xmm11           /* sum */

    /* 6*p1 = 2 s0 - 7 s1 + 11 s2 */
    movapd  %xmm2, %xmm14
    mulsd   .LCtwo(%rip), %xmm14
    movapd  %xmm3, %xmm0
    mulsd   .LCseven(%rip), %xmm0
    subsd   %xmm0, %xmm14
    movapd  %xmm4, %xmm0
    mulsd   .LCeleven(%rip), %xmm0
    addsd   %xmm0, %xmm14
    mulsd   %xmm7, %xmm14           /* accumulator */

    /* 6*p2 = -s1 + 5 s2 + 2 s3 */
    movapd  %xmm4, %xmm0
    mulsd   .LCfive(%rip), %xmm0
    subsd   %xmm3, %xmm0
    movapd  %xmm5, %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm8, %xmm0
    addsd   %xmm0, %xmm14

    /* 6*p3 = 2 s2 + 5 s3 - s4 */
    movapd  %xmm4, %xmm0
    addsd   %xmm0, %xmm0
    movapd  %xmm5, %xmm1
    mulsd   .LCfive(%rip), %xmm1
    addsd   %xmm1, %xmm0
    subsd   %xmm6, %xmm0
    mulsd   %xmm9, %xmm0
    addsd   %xmm0, %xmm14

    divsd   %xmm11, %xmm14
    mulsd   .LCsixth(%rip), %xmm14  /* xmm14 = right face */

    /* ================= left face (weights 0.3 c1, 0.6 c2, 0.1 c3) ========== */
    movapd  %xmm12, %xmm7
    mulsd   .LC0_3(%rip), %xmm7
    movapd  %xmm13, %xmm8
    mulsd   .LC0_6(%rip), %xmm8
    movapd  %xmm10, %xmm9
    mulsd   .LC0_1(%rip), %xmm9

    movapd  %xmm7, %xmm11
    addsd   %xmm8, %xmm11
    addsd   %xmm9, %xmm11           /* sum */

    /* 6*p1 = -s0 + 5 s1 + 2 s2 */
    movapd  %xmm3, %xmm13
    mulsd   .LCfive(%rip), %xmm13
    subsd   %xmm2, %xmm13
    movapd  %xmm4, %xmm0
    addsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm13
    mulsd   %xmm7, %xmm13           /* accumulator */

    /* 6*p2 = 2 s1 + 5 s2 - s3 */
    movapd  %xmm3, %xmm0
    addsd   %xmm0, %xmm0
    movapd  %xmm4, %xmm1
    mulsd   .LCfive(%rip), %xmm1
    addsd   %xmm1, %xmm0
    subsd   %xmm5, %xmm0
    mulsd   %xmm8, %xmm0
    addsd   %xmm0, %xmm13

    /* 6*p3 = 11 s2 - 7 s3 + 2 s4 */
    movapd  %xmm4, %xmm0
    mulsd   .LCeleven(%rip), %xmm0
    movapd  %xmm5, %xmm1
    mulsd   .LCseven(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm6, %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm9, %xmm0
    addsd   %xmm0, %xmm13

    divsd   %xmm11, %xmm13
    mulsd   .LCsixth(%rip), %xmm13  /* xmm13 = left face */

    /* ---------- flattening: face = f*face + (1-f)*s2 ---------- */
    movsd   .LCone(%rip), %xmm0
    subsd   %xmm15, %xmm0           /* 1 - f */
    mulsd   %xmm4, %xmm0            /* (1-f)*s2 */

    mulsd   %xmm15, %xmm14
    addsd   %xmm0, %xmm14           /* right */
    mulsd   %xmm15, %xmm13
    addsd   %xmm0, %xmm13           /* left */

    /* ---------- (right-s2)*(s2-left) <= 0  ->  both = s2 ---------- */
    movapd  %xmm14, %xmm7
    subsd   %xmm4, %xmm7
    movapd  %xmm4, %xmm8
    subsd   %xmm13, %xmm8
    mulsd   %xmm8, %xmm7            /* product */

    xorpd   %xmm9, %xmm9
    cmplesd %xmm9, %xmm7            /* mask = (product <= 0) ? all ones : 0 */

    movapd  %xmm7, %xmm8
    andpd   %xmm4, %xmm8            /* mask & s2 */

    movapd  %xmm7, %xmm9
    andnpd  %xmm14, %xmm9
    orpd    %xmm8, %xmm9            /* right final */

    andnpd  %xmm13, %xmm7
    orpd    %xmm8, %xmm7            /* left final */

    movsd   %xmm7, (%r11,%rcx,8)    /* qm[7*i+v] = left  */
    movsd   %xmm9, (%rax,%rcx,8)    /* qp[7*i+v] = right */

    inc     %rcx
    cmp     $7, %rcx
    jl      .Lvar_loop

    /* ---------- floors: density (v=0), pressure (v=4) ---------- */
    movsd   -8(%rsp),  %xmm0        /* smalldens */
    movsd   -16(%rsp), %xmm1        /* smallpres */

    movsd    0(%r11), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2,  0(%r11)
    movsd   32(%r11), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%r11)

    movsd    0(%rax), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2,  0(%rax)
    movsd   32(%rax), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%rax)

    add     $56, %r10
    add     $56, %r11
    add     $56, %rax
    add     $8,  %rsi
    inc     %rdi
    cmp     %r9, %rdi
    jl      .Lcell_loop

.Ldone:
    ret
    .size spark_weno, .-spark_weno
    .section .note.GNU-stack,"",@progbits
