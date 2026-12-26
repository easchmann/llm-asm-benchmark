    .section .rodata
    .p2align 4
.LC_abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .p2align 3
.LC_one:
    .double 1.0
.LC_three:
    .double 3.0
.LC_four:
    .double 4.0
.LC_five:
    .double 5.0
.LC_six:
    .double 6.0
.LC_seven:
    .double 7.0
.LC_eleven:
    .double 11.0
.LC_thirteen_twelfths:
    .double 1.083333333333333333333333333333
.LC_quarter:
    .double 0.25
.LC_eps:
    .double 1.0e-36
.LC_weight_01:
    .double 0.1
.LC_weight_03:
    .double 0.3
.LC_weight_06:
    .double 0.6

    .text
    .p2align 4
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    /*
     * Stack slots:
     *   0..32   s0..s4
     *   40..56  b1..b3
     *   64      tau
     *   72..88  c1..c3
     *   96      right-face value
     *   104     left-face value
     *   160     smalldens
     *   168     smallpres
     *   176     flat[i]
     */
    subq $192, %rsp
    movsd %xmm0, 160(%rsp)
    movsd %xmm1, 168(%rsp)

    movq %rdi, %r9              /* remaining cell count */
    movq %rsi, %r10             /* s0, variable 0, for current cell */
    movq %rcx, %r11             /* current qm cell */
                                /* r8 is current qp cell */

.Lcell_loop:
    movsd (%rdx), %xmm0
    movsd %xmm0, 176(%rsp)
    xorl %edi, %edi             /* variable byte offset: 0,8,...,48 */

.Lvariable_loop:
    /* Load the five stencil values. */
    movsd 0(%r10,%rdi), %xmm0
    movsd %xmm0, 0(%rsp)
    movsd 56(%r10,%rdi), %xmm0
    movsd %xmm0, 8(%rsp)
    movsd 112(%r10,%rdi), %xmm0
    movsd %xmm0, 16(%rsp)
    movsd 168(%r10,%rdi), %xmm0
    movsd %xmm0, 24(%rsp)
    movsd 224(%r10,%rdi), %xmm0
    movsd %xmm0, 32(%rsp)

    /* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
    movsd 0(%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    addsd 16(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd .LC_thirteen_twelfths(%rip), %xmm0

    movsd 0(%rsp), %xmm1
    movsd 8(%rsp), %xmm2
    mulsd .LC_four(%rip), %xmm2
    subsd %xmm2, %xmm1
    movsd 16(%rsp), %xmm2
    mulsd .LC_three(%rip), %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm1, %xmm1
    mulsd .LC_quarter(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 40(%rsp)

    /* b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd 8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    addsd 24(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd .LC_thirteen_twelfths(%rip), %xmm0

    movsd 8(%rsp), %xmm1
    subsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    mulsd .LC_quarter(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 48(%rsp)

    /* b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
    movsd 16(%rsp), %xmm0
    movsd 24(%rsp), %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    addsd 32(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd .LC_thirteen_twelfths(%rip), %xmm0

    movsd 16(%rsp), %xmm1
    mulsd .LC_three(%rip), %xmm1
    movsd 24(%rsp), %xmm2
    mulsd .LC_four(%rip), %xmm2
    subsd %xmm2, %xmm1
    addsd 32(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    mulsd .LC_quarter(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 56(%rsp)

    /* tau = abs(b1-b3). */
    movsd 40(%rsp), %xmm0
    subsd 56(%rsp), %xmm0
    andpd .LC_abs_mask(%rip), %xmm0
    movsd %xmm0, 64(%rsp)

    /* c_k = 1 + tau/(b_k + 1e-36). */
    movsd 64(%rsp), %xmm0
    movsd 40(%rsp), %xmm1
    addsd .LC_eps(%rip), %xmm1
    divsd %xmm1, %xmm0
    addsd .LC_one(%rip), %xmm0
    movsd %xmm0, 72(%rsp)

    movsd 64(%rsp), %xmm0
    movsd 48(%rsp), %xmm1
    addsd .LC_eps(%rip), %xmm1
    divsd %xmm1, %xmm0
    addsd .LC_one(%rip), %xmm0
    movsd %xmm0, 80(%rsp)

    movsd 64(%rsp), %xmm0
    movsd 56(%rsp), %xmm1
    addsd .LC_eps(%rip), %xmm1
    divsd %xmm1, %xmm0
    addsd .LC_one(%rip), %xmm0
    movsd %xmm0, 88(%rsp)

    /*
     * Right face.
     *
     * Candidates are initially evaluated without their common factor 1/6.
     * xmm0 accumulates the weighted numerator and xmm1 the weight sum.
     * The final division is by 6 times the weight sum.
     */

    /* w1 = 0.1*c1; p1 = 2*s0 - 7*s1 + 11*s2. */
    movsd .LC_weight_01(%rip), %xmm2
    mulsd 72(%rsp), %xmm2
    movsd %xmm2, %xmm1

    movsd 0(%rsp), %xmm3
    addsd %xmm3, %xmm3
    movsd 8(%rsp), %xmm4
    mulsd .LC_seven(%rip), %xmm4
    subsd %xmm4, %xmm3
    movsd 16(%rsp), %xmm4
    mulsd .LC_eleven(%rip), %xmm4
    addsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, %xmm0

    /* w2 = 0.6*c2; p2 = -s1 + 5*s2 + 2*s3. */
    movsd .LC_weight_06(%rip), %xmm2
    mulsd 80(%rsp), %xmm2
    addsd %xmm2, %xmm1

    movsd 16(%rsp), %xmm3
    mulsd .LC_five(%rip), %xmm3
    movsd 24(%rsp), %xmm4
    addsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    subsd 8(%rsp), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0

    /* w3 = 0.3*c3; p3 = 2*s2 + 5*s3 - s4. */
    movsd .LC_weight_03(%rip), %xmm2
    mulsd 88(%rsp), %xmm2
    addsd %xmm2, %xmm1

    movsd 16(%rsp), %xmm3
    addsd %xmm3, %xmm3
    movsd 24(%rsp), %xmm4
    mulsd .LC_five(%rip), %xmm4
    addsd %xmm4, %xmm3
    subsd 32(%rsp), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0

    mulsd .LC_six(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 96(%rsp)

    /* Left face: weights 0.3*c1, 0.6*c2, 0.1*c3. */

    /* p1 = -s0 + 5*s1 + 2*s2. */
    movsd .LC_weight_03(%rip), %xmm2
    mulsd 72(%rsp), %xmm2
    movsd %xmm2, %xmm1

    movsd 8(%rsp), %xmm3
    mulsd .LC_five(%rip), %xmm3
    movsd 16(%rsp), %xmm4
    addsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    subsd 0(%rsp), %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, %xmm0

    /* p2 = 2*s1 + 5*s2 - s3. */
    movsd .LC_weight_06(%rip), %xmm2
    mulsd 80(%rsp), %xmm2
    addsd %xmm2, %xmm1

    movsd 8(%rsp), %xmm3
    addsd %xmm3, %xmm3
    movsd 16(%rsp), %xmm4
    mulsd .LC_five(%rip), %xmm4
    addsd %xmm4, %xmm3
    subsd 24(%rsp), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0

    /* p3 = 11*s2 - 7*s3 + 2*s4. */
    movsd .LC_weight_01(%rip), %xmm2
    mulsd 88(%rsp), %xmm2
    addsd %xmm2, %xmm1

    movsd 16(%rsp), %xmm3
    mulsd .LC_eleven(%rip), %xmm3
    movsd 24(%rsp), %xmm4
    mulsd .LC_seven(%rip), %xmm4
    subsd %xmm4, %xmm3
    movsd 32(%rsp), %xmm4
    addsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0

    mulsd .LC_six(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 104(%rsp)

    /* Mix both faces with the cell-centred value using flat[i]. */
    movsd 176(%rsp), %xmm6       /* f */
    movsd .LC_one(%rip), %xmm7
    subsd %xmm6, %xmm7           /* 1-f */

    movsd 96(%rsp), %xmm0
    mulsd %xmm6, %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0           /* mixed right face */

    movsd 104(%rsp), %xmm2
    mulsd %xmm6, %xmm2
    movsd 16(%rsp), %xmm3
    mulsd %xmm7, %xmm3
    addsd %xmm3, %xmm2           /* mixed left face */

    /* Test (right-s2)*(s2-left) <= 0. */
    movsd %xmm0, %xmm4
    subsd 16(%rsp), %xmm4
    movsd 16(%rsp), %xmm5
    subsd %xmm2, %xmm5
    mulsd %xmm5, %xmm4
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm4
    jp .Lstore_faces             /* unordered: comparison is false */
    ja .Lstore_faces             /* strictly positive: retain faces */

    movsd 16(%rsp), %xmm0
    movsd %xmm0, %xmm2

.Lstore_faces:
    movsd %xmm2, 0(%r11,%rdi)    /* qm: left face */
    movsd %xmm0, 0(%r8,%rdi)     /* qp: right face */

    addq $8, %rdi
    cmpq $56, %rdi
    jb .Lvariable_loop

    /* Apply the density and pressure floors after all seven variables. */
    movsd 0(%r11), %xmm0
    maxsd 160(%rsp), %xmm0
    movsd %xmm0, 0(%r11)
    movsd 0(%r8), %xmm0
    maxsd 160(%rsp), %xmm0
    movsd %xmm0, 0(%r8)

    movsd 32(%r11), %xmm0
    maxsd 168(%rsp), %xmm0
    movsd %xmm0, 32(%r11)
    movsd 32(%r8), %xmm0
    maxsd 168(%rsp), %xmm0
    movsd %xmm0, 32(%r8)

    addq $56, %r10
    addq $56, %r11
    addq $56, %r8
    addq $8, %rdx
    decq %r9
    jnz .Lcell_loop

    addq $192, %rsp
    ret
    .size spark_weno, .-spark_weno

    .section .note.GNU-stack,"",@progbits
