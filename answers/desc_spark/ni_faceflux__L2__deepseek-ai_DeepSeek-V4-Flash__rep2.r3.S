    .text
    .globl ni_faceflux

/* Constants used throughout */
    .section .rodata
    .align 16
.Lc0:      .double 0.0
.Lc1:      .double 1.0
.Lc2:      .double 2.0
.Lc3:      .double 3.0
.Lc4:      .double 4.0
.Lc5:      .double 5.0
.Lc6:      .double 6.0
.Lc7:      .double 7.0
.Lc0_1:    .double 0.1
.Lc0_3:    .double 0.3
.Lc0_5:    .double 0.5
.Lc0_6:    .double 0.6
.Lc0_75:   .double 0.75
.Lc0_85:   .double 0.85
.Lc1_3:    .double 0.3333333333333333
.Lc1_6:    .double 0.1666666666666667
.Lc5_6:    .double 0.8333333333333334
.Lc7_6:    .double 1.1666666666666667
.Lc11_6:   .double 1.8333333333333333
.Lc13_12:  .double 1.0833333333333333
.Lc1_4:    .double 0.25
.Lc1e36:   .double 1e-36
.Lc1e99:   .double 1e-99
.Labsmask: .quad 0x7fffffffffffffff
    .text

ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $2000, %rsp

    /* Save arguments */
    movq %rdi, %r15          /* n */
    movq %rsi, %r12          /* q */
    movq %rdx, %r13          /* shock */
    movq %rcx, %r14          /* hybrid */
    movq %r8, %r10           /* flux */
    movsd %xmm0, 0(%rsp)     /* tiny */
    movsd %xmm1, 8(%rsp)     /* smalldens */
    movsd %xmm2, 16(%rsp)    /* smallpres */
    movsd %xmm3, 24(%rsp)    /* cvisc */

    /* Stack layout:
       0: tiny
       8: smalldens
       16: smallpres
       24: cvisc
       32-<32+8*(n+2)>: f array (cells -1..n)
       then qplus (7*(n+2) doubles)
       then qminus (7*(n+2) doubles)
       then workspace for face computation
    */

    /* Allocate space for f array, qplus, qminus */
    movq %r15, %rax
    addq $2, %rax
    imulq $8, %rax
    movq %rax, 2008(%rsp)    /* f size */
    
    movq %r15, %rcx
    addq $2, %rcx
    imulq $7, %rcx
    imulq $8, %rcx
    movq %rcx, 2016(%rsp)    /* qplus/qminus size */

    /* Set base pointers */
    leaq 32(%rsp), %rbx
    addq 2008(%rsp), %rbx
    movq %rbx, 2024(%rsp)    /* qplus_base */
    addq 2016(%rsp), %rbx
    movq %rbx, 2032(%rsp)    /* qminus_base */

    /* ---------- PASS 1: compute flattening f for cells -1..n ---------- */
    leaq 32(%rsp), %rsi      /* f_base */
    movq $-1, %r9

.Lflatten_loop:
    cmpq %r15, %r9
    jg .Lflatten_done

    /* Delta p_C = |p_{C+1} - p_{C-1}| */
    movq %r9, %rax
    addq $1, %rax
    imulq $7, %rax
    addq $4, %rax
    movsd (%r12,%rax,8), %xmm0
    movq %r9, %rax
    subq $1, %rax
    imulq $7, %rax
    addq $4, %rax
    movsd (%r12,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    movq .Labsmask(%rip), %rdx
    movq %rdx, %xmm2
    andpd %xmm2, %xmm0
    movsd %xmm0, 64(%rsp)    /* Delta p */

    /* b = Delta p / max(eta, |p_{C+2} - p_{C-2}|) */
    movq %r9, %rax
    addq $2, %rax
    imulq $7, %rax
    addq $4, %rax
    movsd (%r12,%rax,8), %xmm1
    movq %r9, %rax
    subq $2, %rax
    imulq $7, %rax
    addq $4, %rax
    movsd (%r12,%rax,8), %xmm2
    subsd %xmm2, %xmm1
    movq .Labsmask(%rip), %rdx
    movq %rdx, %xmm3
    andpd %xmm3, %xmm1
    movsd .Lc1e99(%rip), %xmm2
    maxsd %xmm2, %xmm1
    movsd 64(%rsp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 72(%rsp)    /* b */

    /* Z = Delta p / (gamma_C * p_C) */
    movq %r9, %rax
    imulq $7, %rax
    addq $5, %rax
    movsd (%r12,%rax,8), %xmm0
    movq %r9, %rax
    imulq $7, %rax
    addq $4, %rax
    movsd (%r12,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd 64(%rsp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 80(%rsp)    /* Z */

    /* a = max(0, min(1, (0.85-b)/0.1)) */
    movsd .Lc0_85(%rip), %xmm0
    subsd 72(%rsp), %xmm0
    movsd .Lc0_1(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd .Lc1(%rip), %xmm1
    minsd %xmm1, %xmm0
    xorps %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 88(%rsp)    /* a */

    /* Check u_{C+1} < u_C */
    movq %r9, %rax
    addq $1, %rax
    imulq $7, %rax
    addq $1, %rax
    movsd (%r12,%rax,8), %xmm1
    movq %r9, %rax
    imulq $7, %rax
    addq $1, %rax
    movsd (%r12,%rax,8), %xmm2
    comisd %xmm1, %xmm2
    jbe .Lf_one

    /* f = max(a, min(1,(0.75-Z)/0.5)) */
    movsd .Lc0_75(%rip), %xmm0
    subsd 80(%rsp), %xmm0
    movsd .Lc0_5(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd .Lc1(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    jmp .Lf_store

.Lf_one:
    movsd .Lc1(%rip), %xmm0

.Lf_store:
    movq %r9, %rax
    addq $1, %rax
    movsd %xmm0, (%rsi,%rax,8)

    incq %r9
    jmp .Lflatten_loop

.Lflatten_done:

    /* ---------- PASS 2: compute Q+ and Q- for each cell C=-1..n ---------- */
    movq $-1, %r8

.Lrecon_cell_loop:
    cmpq %r15, %r8
    jg .Lrecon_done

    /* Compute indices for stencil cells (C-2, C-1, C, C+1, C+2) */
    movq %r8, %rax
    subq $2, %rax
    imulq $7, %rax
    leaq (%r12,%rax,8), %r9    /* q_{C-2} */
    
    movq %r8, %rax
    subq $1, %rax
    imulq $7, %rax
    leaq (%r12,%rax,8), %r10   /* q_{C-1} */
    
    movq %r8, %rax
    imulq $7, %rax
    leaq (%r12,%rax,8), %r11   /* q_C */
    
    movq %r8, %rax
    addq $1, %rax
    imulq $7, %rax
    leaq (%r12,%rax,8), %rbx   /* q_{C+1} */
    
    movq %r8, %rax
    addq $2, %rax
    imulq $7, %rax
    leaq (%r12,%rax,8), %r13   /* q_{C+2} */

    /* Load f for this cell (index C+1 in f array) */
    movq %r8, %rax
    addq $1, %rax
    movsd (%rsi,%rax,8), %xmm14   /* f */

    /* For each variable v = 0..6 */
    movq $0, %rcx

.Lvar_loop:
    cmpq $7, %rcx
    jge .Lnext_cell

    /* Load q_{C+k}[v] for k=-2..2 */
    movsd (%r9,%rcx,8), %xmm0     /* q-2 */
    movsd (%r10,%rcx,8), %xmm1    /* q-1 */
    movsd (%r11,%rcx,8), %xmm2    /* q0 */
    movsd (%rbx,%rcx,8), %xmm3    /* q1 */
    movsd (%r13,%rcx,8), %xmm4    /* q2 */

    /* Compute beta1 */
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd .Lc2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5          /* d1 = q-2 -2q-1 +q0 */
    mulsd %xmm5, %xmm5
    mulsd .Lc13_12(%rip), %xmm5

    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd .Lc4(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd .Lc3(%rip), %xmm7
    addsd %xmm7, %xmm6          /* d2 = q-2 -4q-1 +3q0 */
    mulsd %xmm6, %xmm6
    mulsd .Lc1_4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 96(%rsp)       /* beta1 */

    /* Compute beta2 */
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5          /* q-1 -2q0 +q1 */
    mulsd %xmm5, %xmm5
    mulsd .Lc13_12(%rip), %xmm5

    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6          /* q-1 - q1 */
    mulsd %xmm6, %xmm6
    mulsd .Lc1_4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 104(%rsp)      /* beta2 */

    /* Compute beta3 */
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5          /* q0 -2q1 +q2 */
    mulsd %xmm5, %xmm5
    mulsd .Lc13_12(%rip), %xmm5

    movsd %xmm2, %xmm6
    mulsd .Lc3(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd .Lc4(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6          /* 3q0 -4q1 +q2 */
    mulsd %xmm6, %xmm6
    mulsd .Lc1_4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 112(%rsp)      /* beta3 */

    /* tau5 = |beta1 - beta3| */
    movsd 96(%rsp), %xmm5
    movsd 112(%rsp), %xmm6
    subsd %xmm6, %xmm5
    movq .Labsmask(%rip), %rdx
    movq %rdx, %xmm7
    andpd %xmm7, %xmm5
    movsd %xmm5, 120(%rsp)      /* tau5 */

    /* Compute omega+ coefficients */
    /* alpha^+_k = g^+_k * (1 + tau5/(beta_k + 1e-36)) */
    movsd .Lc1e36(%rip), %xmm8
    movsd 120(%rsp), %xmm5
    movsd 96(%rsp), %xmm6
    addsd %xmm8, %xmm6
    divsd %xmm6, %xmm5
    addsd .Lc1(%rip), %xmm5
    mulsd .Lc0_1(%rip), %xmm5
    movsd %xmm5, 128(%rsp)      /* alpha1+ */

    movsd 120(%rsp), %xmm5
    movsd 104(%rsp), %xmm6
    addsd %xmm8, %xmm6
    divsd %xmm6, %xmm5
    addsd .Lc1(%rip), %xmm5
    mulsd .Lc0_6(%rip), %xmm5
    movsd %xmm5, 136(%rsp)      /* alpha2+ */

    movsd 120(%rsp), %xmm5
    movsd 112(%rsp), %xmm6
    addsd %xmm8, %xmm6
    divsd %xmm6, %xmm5
    addsd .Lc1(%rip), %xmm5
    mulsd .Lc0_3(%rip), %xmm5
    movsd %xmm5, 144(%rsp)      /* alpha3+ */

    /* sum alpha+ */
    movsd 128(%rsp), %xmm5
    addsd 136(%rsp), %xmm5
    addsd 144(%rsp), %xmm5
    movsd %xmm5, 152(%rsp)

    /* omega+ = alpha+ / sum */
    movsd 128(%rsp), %xmm5
    divsd 152(%rsp), %xmm5
    movsd %xmm5, 128(%rsp)
    movsd 136(%rsp), %xmm5
    divsd 152(%rsp), %xmm5
    movsd %xmm5, 136(%rsp)
    movsd 144(%rsp), %xmm5
    divsd 152(%rsp), %xmm5
    movsd %xmm5, 144(%rsp)

    /* Compute P1, P2, P3 */
    /* P1 = 1/3 q-2 - 7/6 q-1 + 11/6 q0 */
    movsd %xmm0, %xmm5
    mulsd .Lc1_3(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .Lc7_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc11_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 160(%rsp)      /* P1 */

    /* P2 = -1/6 q-1 + 5/6 q0 + 1/3 q1 */
    movsd %xmm1, %xmm5
    mulsd .Lc1_6(%rip), %xmm5
    xorps %xmm7, %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm2, %xmm5
    mulsd .Lc5_6(%rip), %xmm5
    addsd %xmm5, %xmm7
    movsd %xmm3, %xmm5
    mulsd .Lc1_3(%rip), %xmm5
    addsd %xmm5, %xmm7
    movsd %xmm7, 168(%rsp)      /* P2 */

    /* P3 = 1/3 q0 + 5/6 q1 - 1/6 q2 */
    movsd %xmm2, %xmm5
    mulsd .Lc1_3(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc5_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd .Lc1_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, 176(%rsp)      /* P3 */

    /* qplus = f*(omega1*P1 + omega2*P2 + omega3*P3) + (1-f)*q0 */
    movsd 128(%rsp), %xmm5
    mulsd 160(%rsp), %xmm5
    movsd 136(%rsp), %xmm6
    mulsd 168(%rsp), %xmm6
    addsd %xmm6, %xmm5
    movsd 144(%rsp), %xmm6
    mulsd 176(%rsp), %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm14, %xmm5
    movsd .Lc1(%rip), %xmm6
    subsd %xmm14, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5

    /* Store qplus
       index = (C+1)*7 + v */
    movq 2024(%rsp), %rax
    movq %r8, %rdx
    addq $1, %rdx
    imulq $7, %rdx
    addq %rcx, %rdx
    imulq $8, %rdx
    movsd %xmm5, (%rax,%rdx)

    /* Compute omega- coefficients (g = 0.3, 0.6, 0.1) */
    movsd .Lc1e36(%rip), %xmm8
    movsd 120(%rsp), %xmm5
    movsd 96(%rsp), %xmm6
    addsd %xmm8, %xmm6
    divsd %xmm6, %xmm5
    addsd .Lc1(%rip), %xmm5
    mulsd .Lc0_3(%rip), %xmm5
    movsd %xmm5, 128(%rsp)

    movsd 120(%rsp), %xmm5
    movsd 104(%rsp), %xmm6
    addsd %xmm8, %xmm6
    divsd %xmm6, %xmm5
    addsd .Lc1(%rip), %xmm5
    mulsd .Lc0_6(%rip), %xmm5
    movsd %xmm5, 136(%rsp)

    movsd 120(%rsp), %xmm5
    movsd 112(%rsp), %xmm6
    addsd %xmm8, %xmm6
    divsd %xmm6, %xmm5
    addsd .Lc1(%rip), %xmm5
    mulsd .Lc0_1(%rip), %xmm5
    movsd %xmm5, 144(%rsp)

    /* sum alpha- */
    movsd 128(%rsp), %xmm5
    addsd 136(%rsp), %xmm5
    addsd 144(%rsp), %xmm5
    movsd %xmm5, 152(%rsp)

    /* omega- = alpha- / sum */
    movsd 128(%rsp), %xmm5
    divsd 152(%rsp), %xmm5
    movsd %xmm5, 128(%rsp)
    movsd 136(%rsp), %xmm5
    divsd 152(%rsp), %xmm5
    movsd %xmm5, 136(%rsp)
    movsd 144(%rsp), %xmm5
    divsd 152(%rsp), %xmm5
    movsd %xmm5, 144(%rsp)

    /* Compute M1, M2, M3 */
    /* M1 = -1/6 q-2 + 5/6 q-1 + 1/3 q0 */
    movsd %xmm0, %xmm5
    mulsd .Lc1_6(%rip), %xmm5
    xorps %xmm7, %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm1, %xmm5
    mulsd .Lc5_6(%rip), %xmm5
    addsd %xmm5, %xmm7
    movsd %xmm2, %xmm5
    mulsd .Lc1_3(%rip), %xmm5
    addsd %xmm5, %xmm7
    movsd %xmm7, 160(%rsp)   /* M1 */

    /* M2 = 1/3 q-1 + 5/6 q0 - 1/6 q1 */
    movsd %xmm1, %xmm5
    mulsd .Lc1_3(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc5_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc1_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, 168(%rsp)   /* M2 */

    /* M3 = 11/6 q0 - 7/6 q1 + 1/3 q2 */
    movsd %xmm2, %xmm5
    mulsd .Lc11_6(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc7_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd .Lc1_3(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 176(%rsp)   /* M3 */

    /* qminus = f*(omega1*M1+omega2*M2+omega3*M3) + (1-f)*q0 */
    movsd 128(%rsp), %xmm5
    mulsd 160(%rsp), %xmm5
    movsd 136(%rsp), %xmm6
    mulsd 168(%rsp), %xmm6
    addsd %xmm6, %xmm5
    movsd 144(%rsp), %xmm6
    mulsd 176(%rsp), %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm14, %xmm5
    movsd .Lc1(%rip), %xmm6
    subsd %xmm14, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5

    /* Store qminus */
    movq 2032(%rsp), %rax
    movq %r8, %rdx
    addq $1, %rdx
    imulq $7, %rdx
    addq %rcx, %rdx
    imulq $8, %rdx
    movsd %xmm5, (%rax,%rdx)

    incq %rcx
    jmp .Lvar_loop

.Lnext_cell:
    incq %r8
    jmp .Lrecon_cell_loop

.Lrecon_done:

    /* Apply the limiting condition: if (q+ - q0)(q0 - q-) <= 0, both = q0 */
    /* This must be done for each cell and each variable */
    movq $-1, %r8

.Llimit_cell_loop:
    cmpq %r15, %r8
    jg .Llimit_done

    /* Compute q0 base (original cell data) */
    movq %r8, %rax
    imulq $7, %rax
    leaq (%r12,%rax,8), %r9    /* q_C */

    /* qplus base for this cell */
    movq 2024(%rsp), %rax
    movq %r8, %rdx
    addq $1, %rdx
    imulq $7, %rdx
    imulq $8, %rdx
    leaq (%rax,%rdx), %r10     /* qplus_C */

    /* qminus base for this cell */
    movq 2032(%rsp), %rax
    movq %r8, %rdx
    addq $1, %rdx
    imulq $7, %rdx
    imulq $8, %rdx
    leaq (%rax,%rdx), %r11     /* qminus_C */

    movq $0, %rcx

.Llimit_var_loop:
    cmpq $7, %rcx
    jge .Llimit_next_cell

    movsd (%r9,%rcx,8), %xmm0    /* q0 */
    movsd (%r10,%rcx,8), %xmm1   /* q+ */
    movsd (%r11,%rcx,8), %xmm2   /* q- */

    /* (q+ - q0) */
    movsd %xmm1, %xmm3
    subsd %xmm0, %xmm3
    /* (q0 - q-) */
    movsd %xmm0, %xmm4
    subsd %xmm2, %xmm4
    /* product */
    mulsd %xmm4, %xmm3

    /* if product <= 0 */
    xorps %xmm5, %xmm5
    comisd %xmm5, %xmm3
    ja .Llimit_keep

    /* both = q0 */
    movsd %xmm0, (%r10,%rcx,8)
    movsd %xmm0, (%r11,%rcx,8)

.Llimit_keep:
    incq %rcx
    jmp .Llimit_var_loop

.Llimit_next_cell:
    incq %r8
    jmp .Llimit_cell_loop

.Llimit_done:

    /* ---------- PASS 3: compute face fluxes f=0..n ---------- */
    movq $0, %r8

.Lface_loop:
    cmpq %r15, %r8
    jg .Lface_done

    /* Face f between A=f-1 and B=f */
    movq %r8, %rax
    subq $1, %rax
    movq %rax, %r9          /* A */
    movq %r8, %rbx          /* B */

    /* Load V_L = Q+_A, V_R = Q-_B */
    movq 2024(%rsp), %rax
    movq %r9, %rdx
    addq $1, %rdx
    imulq $7, %rdx
    imulq $8, %rdx
    leaq (%rax,%rdx), %r11   /* base for V_L (qplus for A) */
    
    movq 2032(%rsp), %rax
    movq %rbx, %rdx
    addq $1, %rdx
    imulq $7, %rdx
    imulq $8, %rdx
    leaq (%rax,%rdx), %r12   /* base for V_R (qminus for B) */

    /* Load rho_L, rho_R */
    movsd (%r11), %xmm0      /* rho_L */
    movsd (%r12), %xmm1      /* rho_R */
    
    /* Apply rho_min = smalldens */
    movsd 8(%rsp), %xmm2
    maxsd %xmm2, %xmm0
    maxsd %xmm2, %xmm1
    movsd %xmm0, (%r11)
    movsd %xmm1, (%r12)

    /* Load p_L, p_R (offset 4) */
    movsd 32(%r11), %xmm3    /* p_L */
    movsd 32(%r12), %xmm4    /* p_R */
    
    /* Apply p_min = smallpres */
    movsd 16(%rsp), %xmm5
    maxsd %xmm5, %xmm3
    maxsd %xmm5, %xmm4
    movsd %xmm3, 32(%r11)
    movsd %xmm4, 32(%r12)

    /* Check tiny condition: if rho < tiny or p < tiny for either side */
    movsd 0(%rsp), %xmm11   /* tiny */
    
    comisd %xmm11, %xmm0
    jb .Lzero_flux
    comisd %xmm11, %xmm1
    jb .Lzero_flux
    comisd %xmm11, %xmm3
    jb .Lzero_flux
    comisd %xmm11, %xmm4
    jb .Lzero_flux

    /* Compute sound speeds */
    /* a_s^2 = gamma_s * p_s / rho_s */
    movsd 40(%r11), %xmm0   /* gamma_L */
    mulsd %xmm3, %xmm0
    divsd (%r11), %xmm0     /* a_L^2 */
    movsd 40(%r12), %xmm1
    mulsd %xmm4, %xmm1
    divsd (%r12), %xmm1     /* a_R^2 */
    sqrtpd %xmm0, %xmm0
    sqrtpd %xmm1, %xmm1     /* a_L, a_R */

    /* u_L, u_R */
    movsd 8(%r11), %xmm2    /* u_L */
    movsd 8(%r12), %xmm3    /* u_R */

    /* S_L = min(u_L-c_L, u_R-c_R) */
    movsd %xmm2, %xmm4
    subsd %xmm0, %xmm4      /* u_L - c_L */
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5      /* u_R - c_R */
    minsd %xmm5, %xmm4      /* S_L */
    movsd %xmm4, 184(%rsp)

    /* S_R = max(u_L+c_L, u_R+c_R) */
    movsd %xmm2, %xmm5
    addsd %xmm0, %xmm5      /* u_L + c_L */
    movsd %xmm3, %xmm6
    addsd %xmm1, %xmm6      /* u_R + c_R */
    maxsd %xmm6, %xmm5      /* S_R */
    movsd %xmm5, 192(%rsp)

    /* Compute E_s for L and R */
    /* E = 0.5*rho*|u|^2 + eps, |u|^2 = u^2+v^2+w^2 */
    movsd 8(%r11), %xmm0    /* u_L */
    mulsd %xmm0, %xmm0
    movsd 16(%r11), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r11), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0      /* |u_L|^2 */
    mulsd .Lc0_5(%rip), %xmm0
    mulsd (%r11), %xmm0     /* 0.5*rho_L*|u_L|^2 */
    addsd 48(%r11), %xmm0   /* + eps_L */
    movsd %xmm0, 200(%rsp)  /* E_L */

    movsd 8(%r12), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r12), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r12), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd .Lc0_5(%rip), %xmm0
    mulsd (%r12), %xmm0
    addsd 48(%r12), %xmm0
    movsd %xmm0, 208(%rsp)  /* E_R */

    /* Check hybrid condition and shock flag */
    cmpq $0, %r14
    je .Lnot_hybrid

    /* Check H = (shock_A != 0) or (shock_B != 0) */
    /* shock index for cell A: A >= -1, so shock[A+1] */
    movq %r9, %rax
    addq $1, %rax
    movq (%r13,%rax,8), %rax
    testq %rax, %rax
    jne .Lhybrid_H

    movq %rbx, %rax
    addq $1, %rax
    movq (%r13,%rax,8), %rax
    testq %rax, %rax
    jne .Lhybrid_H

    /* Not hybrid-H */
    jmp .Lnot_hybrid

.Lhybrid_H:
    /* Hybrid scheme: F_L if S_L > 0; F_R if S_R < 0; else (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L))/(S_R-S_L) */
    movsd 184(%rsp), %xmm0   /* S_L */
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Luse_FL

    movsd 192(%rsp), %xmm0   /* S_R */
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Luse_FR

    /* Need full HLL flux. For simplicity, use a more straightforward approach:
       Compute F_L and F_R, then combine. We'll store F_L and F_R temporarily. */
    
    /* Compute F_L and store at 300-355 */
    movsd (%r11), %xmm0    /* rho_L */
    movsd 8(%r11), %xmm1   /* u_L */
    movsd 16(%r11), %xmm2  /* v_L */
    movsd 24(%r11), %xmm3  /* w_L */
    movsd 200(%rsp), %xmm4 /* E_L */
    movsd 32(%r11), %xmm5  /* p_L */

    /* Flux[0] = rho_L*u_L */
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 300(%rsp)

    /* Flux[1] = rho_L*u_L^2 + p_L */
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, 308(%rsp)

    /* Flux[2] = rho_L*u_L*v_L */
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 316(%rsp)

    /* Flux[3] = rho_L*u_L*w_L */
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 324(%rsp)

    /* Flux[4] = (E_L + p_L)*u_L */
    movsd %xmm4, %xmm6
    addsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 332(%rsp)

    /* Compute F_R and store at 340-375 */
    movsd (%r12), %xmm0    /* rho_R */
    movsd 8(%r12), %xmm1   /* u_R */
    movsd 16(%r12), %xmm2  /* v_R */
    movsd 24(%r12), %xmm3  /* w_R */
    movsd 208(%rsp), %xmm4 /* E_R */
    movsd 32(%r12), %xmm5  /* p_R */

    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 340(%rsp)

    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, 348(%rsp)

    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 356(%rsp)

    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 364(%rsp)

    movsd %xmm4, %xmm6
    addsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 372(%rsp)

    /* Compute U_R - U_L for each state vector */
    /* U = (rho, rho*u, rho*v, rho*w, E) */
    movsd (%r12), %xmm0
    movsd (%r11), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 380(%rsp)

    movsd 8(%r12), %xmm0
    mulsd (%r12), %xmm0
    movsd 8(%r11), %xmm1
    mulsd (%r11), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 388(%rsp)

    movsd 16(%r12), %xmm0
    mulsd (%r12), %xmm0
    movsd 16(%r11), %xmm1
    mulsd (%r11), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 396(%rsp)

    movsd 24(%r12), %xmm0
    mulsd (%r12), %xmm0
    movsd 24(%r11), %xmm1
    mulsd (%r11), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 404(%rsp)

    movsd 208(%rsp), %xmm0
    movsd 200(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 412(%rsp)

    /* Compute final flux: (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L)) / (S_R-S_L) */
    movsd 184(%rsp), %xmm0  /* S_L */
    movsd 192(%rsp), %xmm1  /* S_R */
    movsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2      /* S_R*S_L */
    movsd %xmm1, %xmm3
    subsd %xmm0, %xmm3      /* denom = S_R-S_L */

    /* Flux component 0 */
    movsd 300(%rsp), %xmm4
    mulsd %xmm1, %xmm4      /* S_R*F_L0 */
    movsd 340(%rsp), %xmm5
    mulsd %xmm0, %xmm5      /* S_L*F_R0 */
    subsd %xmm5, %xmm4
    movsd 380(%rsp), %xmm5
    mulsd %xmm2, %xmm5      /* S_R*S_L*(U_R-U_L)_0 */
    addsd %xmm5, %xmm4
    divsd %xmm3, %xmm4
    movq %r8, %rax
    imulq $40, %rax
    addq %r10, %rax
    movsd %xmm4, 0(%rax)

    /* Flux component 1 */
    movsd 308(%rsp), %xmm4
    mulsd %xmm1, %xmm4      /* S_R*F_L1 */
    movsd 348(%rsp), %xmm5
    mulsd %xmm0, %xmm5      /* S_L*F_R1 */
    subsd %xmm5, %xmm4
    movsd 388(%rsp), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm4
    divsd %xmm3, %xmm4
    movsd %xmm4, 8(%rax)

    /* Flux component 2 */
    movsd 316(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    movsd 356(%rsp), %xmm5
    mulsd %xmm0, %xmm5
    subsd %xmm5, %xmm4
    movsd 396(%rsp), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm4
    divsd %xmm3, %xmm4
    movsd %xmm4, 16(%rax)

    /* Flux component 3 */
    movsd 324(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    movsd 364(%rsp), %xmm5
    mulsd %xmm0, %xmm5
    subsd %xmm5, %xmm4
    movsd 404(%rsp), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm4
    divsd %xmm3, %xmm4
    movsd %xmm4, 24(%rax)

    /* Flux component 4 */
    movsd 332(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    movsd 372(%rsp), %xmm5
    mulsd %xmm0, %xmm5
    subsd %xmm5, %xmm4
    movsd 412(%rsp), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm4
    divsd %xmm3, %xmm4
    movsd %xmm4, 32(%rax)
    jmp .Lafter_riemann

.Lnot_hybrid:
    /* Standard Riemann solver */

    /* Compute q* */
    /* numerator = rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R */
    movsd (%r12), %xmm0     /* rho_R */
    movsd 8(%r12), %xmm1    /* u_R */
    mulsd %xmm0, %xmm1      /* rho_R*u_R */
    movsd 192(%rsp), %xmm2
    subsd 8(%r12), %xmm2    /* S_R - u_R */
    mulsd %xmm2, %xmm1      /* rho_R*u_R*(S_R-u_R) */

    movsd (%r11), %xmm0
    movsd 8(%r11), %xmm2
    mulsd %xmm0, %xmm2      /* rho_L*u_L */
    movsd 184(%rsp), %xmm0
    subsd 8(%r11), %xmm0    /* S_L - u_L */
    mulsd %xmm0, %xmm2      /* rho_L*u_L*(S_L-u_L) */
    subsd %xmm2, %xmm1

    movsd 32(%r11), %xmm0
    subsd 32(%r12), %xmm0   /* p_L - p_R */
    addsd %xmm0, %xmm1      /* numerator */

    /* denominator = rho_R*(S_R-u_R) - rho_L*(S_L-u_L) */
    movsd (%r12), %xmm0
    movsd 192(%rsp), %xmm2
    subsd 8(%r12), %xmm2
    mulsd %xmm0, %xmm2

    movsd (%r11), %xmm0
    movsd 184(%rsp), %xmm3
    subsd 8(%r11), %xmm3
    mulsd %xmm0, %xmm3
    subsd %xmm3, %xmm2

    divsd %xmm2, %xmm1      /* q* */
    movsd %xmm1, 216(%rsp)

    /* Compute p* = rho_L*N_L*(q*-u_L) + p_L */
    movsd 184(%rsp), %xmm0  /* S_L */
    subsd 8(%r11), %xmm0    /* N_L */
    mulsd (%r11), %xmm0     /* rho_L*N_L */
    movsd 216(%rsp), %xmm1
    subsd 8(%r11), %xmm1    /* q*-u_L */
    mulsd %xmm0, %xmm1
    addsd 32(%r11), %xmm1   /* + p_L */
    movsd %xmm1, 224(%rsp)  /* p* */

    /* Determine branch */
    movsd 184(%rsp), %xmm0  /* S_L */
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Luse_FL           /* S_L >= 0 */

    movsd 216(%rsp), %xmm0  /* q* */
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Luse_SL           /* S_L < 0 and q* >= 0 */

    movsd 192(%rsp), %xmm0  /* S_R */
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Luse_FR            /* S_R < 0 */

    /* S_L < 0, q* < 0, S_R >= 0: use F_R + S_R*(U*_R - U_R) */
    /* Compute U*_R: U*_R = (rho_R*N_R/D_R, (rho_R*N_R/D_R)*q*, rho_R*v_R*N_R/D_R, rho_R*w_R*N_R/D_R, (E_R*N_R + p*q* - p_R*u_R)/D_R) */
    /* N_R = S_R - u_R, D_R = S_R - q* */
    movsd 192(%rsp), %xmm0
    subsd 8(%r12), %xmm0   /* N_R */
    movsd %xmm0, 420(%rsp)
    movsd 192(%rsp), %xmm1
    subsd 216(%rsp), %xmm1 /* D_R */
    movsd %xmm1, 428(%rsp)

    /* ratio = rho_R * N_R / D_R */
    movsd (%r12), %xmm0
    mulsd 420(%rsp), %xmm0
    divsd 428(%rsp), %xmm0
    movsd %xmm0, 436(%rsp)  /* ratio */

    /* U*_R components */
    movsd 436(%rsp), %xmm0
    movsd %xmm0, 440(%rsp)  /* rho* */

    movsd 436(%rsp), %xmm0
    mulsd 216(%rsp), %xmm0
    movsd %xmm0, 448(%rsp)  /* rho*u* */

    movsd 16(%r12), %xmm0
    mulsd 436(%rsp), %xmm0
    movsd %xmm0, 456(%rsp)  /* rho*v* */

    movsd 24(%r12), %xmm0
    mulsd 436(%rsp), %xmm0
    movsd %xmm0, 464(%rsp)  /* rho*w* */

    /* E*_R = (E_R*N_R + p*q* - p_R*u_R) / D_R */
    movsd 208(%rsp), %xmm0
    mulsd 420(%rsp), %xmm0
    movsd 224(%rsp), %xmm1
    mulsd 216(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%r12), %xmm1
    mulsd 8(%r12), %xmm1
    subsd %xmm1, %xmm0
    divsd 428(%rsp), %xmm0
    movsd %xmm0, 472(%rsp)  /* E*_R */

    /* Compute F_R + S_R*(U*_R - U_R) */
    /* U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R) */
    movsd 192(%rsp), %xmm0  /* S_R */

    /* Comp 0 */
    movsd 436(%rsp), %xmm1
    subsd (%r12), %xmm1
    mulsd %xmm0, %xmm1
    addsd 340(%rsp), %xmm1
    movq %r8, %rax
    imulq $40, %rax
    addq %r10, %rax
    movsd %xmm1, 0(%rax)

    /* Comp 1 */
    movsd 448(%rsp), %xmm1
    movsd 8(%r12), %xmm2
    mulsd (%r12), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 348(%rsp), %xmm1
    movsd %xmm1, 8(%rax)

    /* Comp 2 */
    movsd 456(%rsp), %xmm1
    movsd 16(%r12), %xmm2
    mulsd (%r12), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 356(%rsp), %xmm1
    movsd %xmm1, 16(%rax)

    /* Comp 3 */
    movsd 464(%rsp), %xmm1
    movsd 24(%r12), %xmm2
    mulsd (%r12), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 364(%rsp), %xmm1
    movsd %xmm1, 24(%rax)

    /* Comp 4 */
    movsd 472(%rsp), %xmm1
    subsd 208(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 372(%rsp), %xmm1
    movsd %xmm1, 32(%rax)
    jmp .Lafter_riemann

.Luse_SL:
    /* S_L < 0 and q* >= 0: use F_L + S_L*(U*_L - U_L) */
    /* Compute U*_L: U*_L = (rho_L*N_L/D_L, (rho_L*N_L/D_L)*q*, rho_L*v_L*N_L/D_L, rho_L*w_L*N_L/D_L, (E_L*N_L + p*q* - p_L*u_L)/D_L) */
    /* N_L = S_L - u_L, D_L = S_L - q* */
    movsd 184(%rsp), %xmm0
    subsd 8(%r11), %xmm0   /* N_L */
    movsd %xmm0, 420(%rsp)
    movsd 184(%rsp), %xmm1
    subsd 216(%rsp), %xmm1 /* D_L */
    movsd %xmm1, 428(%rsp)

    /* ratio = rho_L * N_L / D_L */
    movsd (%r11), %xmm0
    mulsd 420(%rsp), %xmm0
    divsd 428(%rsp), %xmm0
    movsd %xmm0, 436(%rsp)  /* ratio */

    /* U*_L components */
    movsd 436(%rsp), %xmm0
    movsd %xmm0, 440(%rsp)  /* rho* */

    movsd 436(%rsp), %xmm0
    mulsd 216(%rsp), %xmm0
    movsd %xmm0, 448(%rsp)  /* rho*u* */

    movsd 16(%r11), %xmm0
    mulsd 436(%rsp), %xmm0
    movsd %xmm0, 456(%rsp)  /* rho*v* */

    movsd 24(%r11), %xmm0
    mulsd 436(%rsp), %xmm0
    movsd %xmm0, 464(%rsp)  /* rho*w* */

    /* E*_L = (E_L*N_L + p*q* - p_L*u_L) / D_L */
    movsd 200(%rsp), %xmm0
    mulsd 420(%rsp), %xmm0
    movsd 224(%rsp), %xmm1
    mulsd 216(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%r11), %xmm1
    mulsd 8(%r11), %xmm1
    subsd %xmm1, %xmm0
    divsd 428(%rsp), %xmm0
    movsd %xmm0, 472(%rsp)  /* E*_L */

    /* Compute F_L + S_L*(U*_L - U_L) */
    movsd 184(%rsp), %xmm0  /* S_L */

    /* Comp 0 */
    movsd 436(%rsp), %xmm1
    subsd (%r11), %xmm1
    mulsd %xmm0, %xmm1
    addsd 300(%rsp), %xmm1
    movq %r8, %rax
    imulq $40, %rax
    addq %r10, %rax
    movsd %xmm1, 0(%rax)

    /* Comp 1 */
    movsd 448(%rsp), %xmm1
    movsd 8(%r11), %xmm2
    mulsd (%r11), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 308(%rsp), %xmm1
    movsd %xmm1, 8(%rax)

    /* Comp 2 */
    movsd 456(%rsp), %xmm1
    movsd 16(%r11), %xmm2
    mulsd (%r11), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 316(%rsp), %xmm1
    movsd %xmm1, 16(%rax)

    /* Comp 3 */
    movsd 464(%rsp), %xmm1
    movsd 24(%r11), %xmm2
    mulsd (%r11), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 324(%rsp), %xmm1
    movsd %xmm1, 24(%rax)

    /* Comp 4 */
    movsd 472(%rsp), %xmm1
    subsd 200(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 332(%rsp), %xmm1
    movsd %xmm1, 32(%rax)
    jmp .Lafter_riemann

.Luse_FL:
    /* Use F_L */
    movsd (%r11), %xmm0    /* rho_L */
    movsd 8(%r11), %xmm1   /* u_L */
    movsd 16(%r11), %xmm2  /* v_L */
    movsd 24(%r11), %xmm3  /* w_L */
    movsd 200(%rsp), %xmm4 /* E_L */
    movsd 32(%r11), %xmm5  /* p_L */

    movq %r8, %rax
    imulq $40, %rax
    addq %r10, %rax

    /* Flux[0] = rho_L*u_L */
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 0(%rax)

    /* Flux[1] = rho_L*u_L^2 + p_L */
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, 8(%rax)

    /* Flux[2] = rho_L*u_L*v_L */
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 16(%rax)

    /* Flux[3] = rho_L*u_L*w_L */
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 24(%rax)

    /* Flux[4] = (E_L + p_L)*u_L */
    movsd %xmm4, %xmm6
    addsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 32(%rax)
    jmp .Lafter_riemann

.Luse_FR:
    /* Use F_R */
    movsd (%r12), %xmm0    /* rho_R */
    movsd 8(%r12), %xmm1   /* u_R */
    movsd 16(%r12), %xmm2  /* v_R */
    movsd 24(%r12), %xmm3  /* w_R */
    movsd 208(%rsp), %xmm4 /* E_R */
    movsd 32(%r12), %xmm5  /* p_R */

    movq %r8, %rax
    imulq $40, %rax
    addq %r10, %rax

    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 0(%rax)

    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, 8(%rax)

    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 16(%rax)

    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 24(%rax)

    movsd %xmm4, %xmm6
    addsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 32(%rax)
    jmp .Lafter_riemann

.Lzero_flux:
    /* Zero out 5 flux components */
    movq %r8, %rax
    imulq $40, %rax
    addq %r10, %rax
    xorps %xmm0, %xmm0
    movsd %xmm0, 0(%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    jmp .Lface_next

.Lafter_riemann:
    /* Apply artificial viscosity: nu = cvisc * max(u_A - u_B, 0) */
    /* Get original u values from q array (cell A = f-1, B = f) */
    movq %r9, %rax
    addq $3, %rax
    imulq $7, %rax
    addq $1, %rax
    movsd (%r12,%rax,8), %xmm0   /* u_A */
    movq %rbx, %rax
    addq $3, %rax
    imulq $7, %rax
    addq $1, %rax
    movsd (%r12,%rax,8), %xmm1   /* u_B */
    subsd %xmm1, %xmm0
    xorps %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd 24(%rsp), %xmm0        /* *cvisc */
    movsd %xmm0, 232(%rsp)       /* nu */

    /* If nu is 0, skip viscosity */
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .Lface_next

    /* Compute W_A = (rho_A, rho_A*u_A, rho_A*v_A, rho_A*w_A, E_A) */
    /* E_A = 0.5*rho_A*|u_A|^2 + eps_A */
    movq %r9, %rax
    addq $3, %rax
    imulq $7, %rax
    movsd (%r12,%rax,8), %xmm0   /* rho_A */
    movsd 8(%r12,%rax,8), %xmm1  /* u_A */
    movsd 16(%r12,%rax,8), %xmm2 /* v_A */
    movsd 24(%r12,%rax,8), %xmm3 /* w_A */
    movsd 48(%r12,%rax,8), %xmm4 /* eps_A */

    /* |u_A|^2 */
    movsd 8(%r12,%rax,8), %xmm5
    mulsd %xmm5, %xmm5
    movsd 16(%r12,%rax,8), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd 24(%r12,%rax,8), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc0_5(%rip), %xmm5
    mulsd %xmm0, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, 240(%rsp)   /* E_A */

    /* W_A components */
    movsd %xmm0, 244(%rsp)   /* rho_A */
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 252(%rsp)   /* rho_A*u_A */
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 260(%rsp)   /* rho_A*v_A */
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 268(%rsp)   /* rho_A*w_A */

    /* Compute W_B */
    movq %rbx, %rax
    addq $3, %rax
    imulq $7, %rax
    movsd (%r12,%rax,8), %xmm0   /* rho_B */
    movsd 8(%r12,%rax,8), %xmm1  /* u_B */
    movsd 16(%r12,%rax,8), %xmm2 /* v_B */
    movsd 24(%r12,%rax,8), %xmm3 /* w_B */
    movsd 48(%r12,%rax,8), %xmm4 /* eps_B */

    movsd 8(%r12,%rax,8), %xmm5
    mulsd %xmm5, %xmm5
    movsd 16(%r12,%rax,8), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd 24(%r12,%rax,8), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc0_5(%rip), %xmm5
    mulsd %xmm0, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, 276(%rsp)   /* E_B */

    movsd %xmm0, 280(%rsp)   /* rho_B */
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 288(%rsp)   /* rho_B*u_B */
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 296(%rsp)   /* rho_B*v_B */
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 304(%rsp)   /* rho_B*w_B */

    /* Add nu*(W_A - W_B) to flux */
    movq %r8, %rax
    imulq $40, %rax
    addq %r10, %rax

    /* Flux[0] += nu*(rho_A - rho_B) */
    movsd 244(%rsp), %xmm0
    movsd 280(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd 232(%rsp), %xmm0
    movsd 0(%rax), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 0(%rax)

    /* Flux[1] += nu*(rho_A*u_A - rho_B*u_B) */
    movsd 252(%rsp), %xmm0
    movsd 288(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd 232(%rsp), %xmm0
    movsd 8(%rax), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 8(%rax)

    /* Flux[2] += nu*(rho_A*v_A - rho_B*v_B) */
    movsd 260(%rsp), %xmm0
    movsd 296(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd 232(%rsp), %xmm0
    movsd 16(%rax), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 16(%rax)

    /* Flux[3] += nu*(rho_A*w_A - rho_B*w_B) */
    movsd 268(%rsp), %xmm0
    movsd 304(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd 232(%rsp), %xmm0
    movsd 24(%rax), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 24(%rax)

    /* Flux[4] += nu*(E_A - E_B) */
    movsd 240(%rsp), %xmm0
    movsd 276(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd 232(%rsp), %xmm0
    movsd 32(%rax), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 32(%rax)

.Lface_next:
    incq %r8
    jmp .Lface_loop

.Lface_done:
    addq $2000, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
