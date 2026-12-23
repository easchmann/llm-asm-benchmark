    .equ ST_DEN,     0
    .equ ST_PRES,    8
    .equ ST_FLAT,   16
    .equ ST_B1,     24
    .equ ST_B2,     32
    .equ ST_B3,     40
    .equ ST_TAU,    48
    .equ ST_A1,     56
    .equ ST_A2,     64
    .equ ST_A3,     72
    .equ ST_P1,     80
    .equ ST_P2,     88
    .equ ST_P3,     96
    .equ ST_M1,    104
    .equ ST_M2,    112
    .equ ST_M3,    120
    .equ ST_UPLUS, 128
    .equ ST_UMINUS,136

    .section .rodata
    .p2align 4
C_ABSMASK:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
C_1_3:
    .double 0.333333333333333333333333333333
C_M1_6:
    .double -0.166666666666666666666666666667
C_5_6:
    .double 0.833333333333333333333333333333
C_M7_6:
    .double -1.166666666666666666666666666667
C_11_6:
    .double 1.833333333333333333333333333333
C_13_12:
    .double 1.083333333333333333333333333333
C_QUARTER:
    .double 0.25
C_ONE:
    .double 1.0
C_TWO:
    .double 2.0
C_THREE:
    .double 3.0
C_FOUR:
    .double 4.0
C_EPS:
    .double 1.0e-36
C_G01:
    .double 0.1
C_G03:
    .double 0.3
C_G06:
    .double 0.6

    .text
    .p2align 4
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $160, %rsp

    movsd   %xmm0, ST_DEN(%rsp)
    movsd   %xmm1, ST_PRES(%rsp)

    movq    %rdi, %rbx              /* remaining cells */
    leaq    112(%rsi), %r12         /* q for cell i, initially cell 0 */
    movq    %rcx, %r13              /* current qm cell */
    movq    %r8, %r14               /* current qp cell */
    movq    %rdx, %r15              /* current flat element */

.Lcell_loop:
    movsd   (%r15), %xmm0
    movsd   %xmm0, ST_FLAT(%rsp)
    xorl    %r10d, %r10d            /* byte offset of variable in a cell */

.Lvariable_loop:
    /*
     * Stencil locations relative to r12 + r10:
     *   a = q(i-2): -112, b = q(i-1): -56, c = q(i): 0,
     *   d = q(i+1): 56,   e = q(i+2): 112.
     */

    /* P1 = a/3 - 7*b/6 + 11*c/6 */
    movsd   -112(%r12,%r10), %xmm0
    mulsd   C_1_3(%rip), %xmm0
    movsd   -56(%r12,%r10), %xmm1
    mulsd   C_M7_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   0(%r12,%r10), %xmm1
    mulsd   C_11_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, ST_P1(%rsp)

    /* P2 = -b/6 + 5*c/6 + d/3 */
    movsd   -56(%r12,%r10), %xmm0
    mulsd   C_M1_6(%rip), %xmm0
    movsd   0(%r12,%r10), %xmm1
    mulsd   C_5_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   56(%r12,%r10), %xmm1
    mulsd   C_1_3(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, ST_P2(%rsp)

    /* P3 = c/3 + 5*d/6 - e/6 */
    movsd   0(%r12,%r10), %xmm0
    mulsd   C_1_3(%rip), %xmm0
    movsd   56(%r12,%r10), %xmm1
    mulsd   C_5_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   112(%r12,%r10), %xmm1
    mulsd   C_M1_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, ST_P3(%rsp)

    /* M1 = -a/6 + 5*b/6 + c/3 */
    movsd   -112(%r12,%r10), %xmm0
    mulsd   C_M1_6(%rip), %xmm0
    movsd   -56(%r12,%r10), %xmm1
    mulsd   C_5_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   0(%r12,%r10), %xmm1
    mulsd   C_1_3(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, ST_M1(%rsp)

    /* M2 = b/3 + 5*c/6 - d/6 */
    movsd   -56(%r12,%r10), %xmm0
    mulsd   C_1_3(%rip), %xmm0
    movsd   0(%r12,%r10), %xmm1
    mulsd   C_5_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   56(%r12,%r10), %xmm1
    mulsd   C_M1_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, ST_M2(%rsp)

    /* M3 = 11*c/6 - 7*d/6 + e/3 */
    movsd   0(%r12,%r10), %xmm0
    mulsd   C_11_6(%rip), %xmm0
    movsd   56(%r12,%r10), %xmm1
    mulsd   C_M7_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   112(%r12,%r10), %xmm1
    mulsd   C_1_3(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, ST_M3(%rsp)

    /* beta1 */
    movsd   -112(%r12,%r10), %xmm0  /* a - 2*b + c */
    movsd   -56(%r12,%r10), %xmm1
    mulsd   C_TWO(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   0(%r12,%r10), %xmm0

    movsd   -112(%r12,%r10), %xmm1  /* a - 4*b + 3*c */
    movsd   -56(%r12,%r10), %xmm2
    mulsd   C_FOUR(%rip), %xmm2
    subsd   %xmm2, %xmm1
    movsd   0(%r12,%r10), %xmm2
    mulsd   C_THREE(%rip), %xmm2
    addsd   %xmm2, %xmm1

    mulsd   %xmm0, %xmm0
    mulsd   C_13_12(%rip), %xmm0
    mulsd   %xmm1, %xmm1
    mulsd   C_QUARTER(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, ST_B1(%rsp)

    /* beta2 */
    movsd   -56(%r12,%r10), %xmm0   /* b - 2*c + d */
    movsd   0(%r12,%r10), %xmm1
    mulsd   C_TWO(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   56(%r12,%r10), %xmm0

    movsd   -56(%r12,%r10), %xmm1   /* b - d */
    subsd   56(%r12,%r10), %xmm1

    mulsd   %xmm0, %xmm0
    mulsd   C_13_12(%rip), %xmm0
    mulsd   %xmm1, %xmm1
    mulsd   C_QUARTER(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, ST_B2(%rsp)

    /* beta3 */
    movsd   0(%r12,%r10), %xmm0     /* c - 2*d + e */
    movsd   56(%r12,%r10), %xmm1
    mulsd   C_TWO(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   112(%r12,%r10), %xmm0

    movsd   0(%r12,%r10), %xmm1     /* 3*c - 4*d + e */
    mulsd   C_THREE(%rip), %xmm1
    movsd   56(%r12,%r10), %xmm2
    mulsd   C_FOUR(%rip), %xmm2
    subsd   %xmm2, %xmm1
    addsd   112(%r12,%r10), %xmm1

    mulsd   %xmm0, %xmm0
    mulsd   C_13_12(%rip), %xmm0
    mulsd   %xmm1, %xmm1
    mulsd   C_QUARTER(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, ST_B3(%rsp)

    /* tau5 = abs(beta1 - beta3) */
    movsd   ST_B1(%rsp), %xmm0
    subsd   ST_B3(%rsp), %xmm0
    andpd   C_ABSMASK(%rip), %xmm0
    movsd   %xmm0, ST_TAU(%rsp)

    /* Right-face alpha values: linear weights 0.1, 0.6, 0.3. */
    movsd   ST_TAU(%rsp), %xmm0
    movsd   ST_B1(%rsp), %xmm1
    addsd   C_EPS(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   C_ONE(%rip), %xmm0
    mulsd   C_G01(%rip), %xmm0
    movsd   %xmm0, ST_A1(%rsp)

    movsd   ST_TAU(%rsp), %xmm0
    movsd   ST_B2(%rsp), %xmm1
    addsd   C_EPS(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   C_ONE(%rip), %xmm0
    mulsd   C_G06(%rip), %xmm0
    movsd   %xmm0, ST_A2(%rsp)

    movsd   ST_TAU(%rsp), %xmm0
    movsd   ST_B3(%rsp), %xmm1
    addsd   C_EPS(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   C_ONE(%rip), %xmm0
    mulsd   C_G03(%rip), %xmm0
    movsd   %xmm0, ST_A3(%rsp)

    movsd   ST_A1(%rsp), %xmm15
    addsd   ST_A2(%rsp), %xmm15
    addsd   ST_A3(%rsp), %xmm15

    /* sum_k omega^+_k P_k */
    movsd   ST_A1(%rsp), %xmm0
    divsd   %xmm15, %xmm0
    mulsd   ST_P1(%rsp), %xmm0

    movsd   ST_A2(%rsp), %xmm1
    divsd   %xmm15, %xmm1
    mulsd   ST_P2(%rsp), %xmm1
    addsd   %xmm1, %xmm0

    movsd   ST_A3(%rsp), %xmm1
    divsd   %xmm15, %xmm1
    mulsd   ST_P3(%rsp), %xmm1
    addsd   %xmm1, %xmm0

    /* u+ = flat * reconstruction + (1-flat) * q_i */
    movsd   ST_FLAT(%rsp), %xmm2
    movapd  %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   C_ONE(%rip), %xmm3
    subsd   %xmm2, %xmm3
    mulsd   0(%r12,%r10), %xmm3
    addsd   %xmm3, %xmm1
    movsd   %xmm1, ST_UPLUS(%rsp)

    /* Left-face alpha values: linear weights 0.3, 0.6, 0.1. */
    movsd   ST_TAU(%rsp), %xmm0
    movsd   ST_B1(%rsp), %xmm1
    addsd   C_EPS(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   C_ONE(%rip), %xmm0
    mulsd   C_G03(%rip), %xmm0
    movsd   %xmm0, ST_A1(%rsp)

    movsd   ST_TAU(%rsp), %xmm0
    movsd   ST_B2(%rsp), %xmm1
    addsd   C_EPS(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   C_ONE(%rip), %xmm0
    mulsd   C_G06(%rip), %xmm0
    movsd   %xmm0, ST_A2(%rsp)

    movsd   ST_TAU(%rsp), %xmm0
    movsd   ST_B3(%rsp), %xmm1
    addsd   C_EPS(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   C_ONE(%rip), %xmm0
    mulsd   C_G01(%rip), %xmm0
    movsd   %xmm0, ST_A3(%rsp)

    movsd   ST_A1(%rsp), %xmm15
    addsd   ST_A2(%rsp), %xmm15
    addsd   ST_A3(%rsp), %xmm15

    /* sum_k omega^-_k M_k */
    movsd   ST_A1(%rsp), %xmm0
    divsd   %xmm15, %xmm0
    mulsd   ST_M1(%rsp), %xmm0

    movsd   ST_A2(%rsp), %xmm1
    divsd   %xmm15, %xmm1
    mulsd   ST_M2(%rsp), %xmm1
    addsd   %xmm1, %xmm0

    movsd   ST_A3(%rsp), %xmm1
    divsd   %xmm15, %xmm1
    mulsd   ST_M3(%rsp), %xmm1
    addsd   %xmm1, %xmm0

    /* u- = flat * reconstruction + (1-flat) * q_i */
    movsd   ST_FLAT(%rsp), %xmm2
    movapd  %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   C_ONE(%rip), %xmm3
    subsd   %xmm2, %xmm3
    mulsd   0(%r12,%r10), %xmm3
    addsd   %xmm3, %xmm1
    movsd   %xmm1, ST_UMINUS(%rsp)

    /* Monotonicity limiter. */
    movsd   ST_UPLUS(%rsp), %xmm0
    subsd   0(%r12,%r10), %xmm0
    movsd   0(%r12,%r10), %xmm1
    subsd   ST_UMINUS(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp      .Lkeep_reconstruction   /* An unordered comparison is false in C. */
    jbe     .Llimit_to_qi

.Lkeep_reconstruction:
    movsd   ST_UPLUS(%rsp), %xmm0
    movsd   %xmm0, (%r14,%r10)
    movsd   ST_UMINUS(%rsp), %xmm0
    movsd   %xmm0, (%r13,%r10)
    jmp     .Lvalue_stored

.Llimit_to_qi:
    movsd   0(%r12,%r10), %xmm0
    movsd   %xmm0, (%r14,%r10)
    movsd   %xmm0, (%r13,%r10)

.Lvalue_stored:
    addq    $8, %r10
    cmpq    $56, %r10
    jb      .Lvariable_loop

    /* Density floor for qm and qp. */
    movsd   0(%r13), %xmm0
    maxsd   ST_DEN(%rsp), %xmm0
    movsd   %xmm0, 0(%r13)
    movsd   0(%r14), %xmm0
    maxsd   ST_DEN(%rsp), %xmm0
    movsd   %xmm0, 0(%r14)

    /* Pressure floor for qm and qp. */
    movsd   32(%r13), %xmm0
    maxsd   ST_PRES(%rsp), %xmm0
    movsd   %xmm0, 32(%r13)
    movsd   32(%r14), %xmm0
    maxsd   ST_PRES(%rsp), %xmm0
    movsd   %xmm0, 32(%r14)

    addq    $56, %r12
    addq    $56, %r13
    addq    $56, %r14
    addq    $8, %r15
    decq    %rbx
    jnz     .Lcell_loop

    addq    $160, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size spark_weno, .-spark_weno

    .section .note.GNU-stack,"",@progbits
