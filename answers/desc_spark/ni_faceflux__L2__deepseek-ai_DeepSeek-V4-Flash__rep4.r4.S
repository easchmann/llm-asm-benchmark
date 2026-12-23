    .text
    .globl ni_faceflux

/* Parameters:
   rdi = n
   rsi = q
   rdx = shock
   rcx = hybrid
   xmm0 = tiny
   xmm1 = smalldens
   xmm2 = smallpres
   xmm3 = cvisc
   stack: 8(%rsp) after return address = flux
*/

ni_faceflux:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $1024, %rsp

    /* Save parameters */
    mov    %rdi, -8(%rbp)      /* n */
    mov    %rsi, -16(%rbp)     /* q */
    mov    %rdx, -24(%rbp)     /* shock */
    mov    %rcx, -32(%rbp)     /* hybrid */
    movsd  %xmm0, -40(%rbp)    /* tiny */
    movsd  %xmm1, -48(%rbp)    /* smalldens */
    movsd  %xmm2, -56(%rbp)    /* smallpres */
    movsd  %xmm3, -64(%rbp)    /* cvisc */
    mov    16(%rbp), %rax
    mov    %rax, -72(%rbp)     /* flux */

    /* Allocate array f at -80(%rbp), size n+2 doubles */
    mov    -8(%rbp), %rax
    add    $2, %rax
    mov    %rax, -76(%rbp)     /* f_size = n+2 */
    lea    -80(%rbp), %r10     /* base of f array */

    /* Load constants into xmm registers */
    movsd  .Lc1e_99(%rip), %xmm13
    movsd  .Lc85(%rip), %xmm14
    movsd  .Lc75(%rip), %xmm12
    movsd  .Lc10(%rip), %xmm11
    movsd  .Lc50(%rip), %xmm10
    movsd  .Lc1(%rip), %xmm9
    movsd  .Lc0(%rip), %xmm8
    movsd  .Lc1_3(%rip), %xmm7
    movsd  .Lc7_6(%rip), %xmm6
    movsd  .Lc11_6(%rip), %xmm5
    movsd  .Lc5_6(%rip), %xmm4
    movsd  .Lc1_6(%rip), %xmm3_const
    movsd  .Lc13_12(%rip), %xmm2_const
    movsd  .Lc1_4(%rip), %xmm1_const
    movsd  .Lc1e_36(%rip), %xmm0_const
    movsd  .Lc60(%rip), %xmm15
    movsd  .Lc30(%rip), %xmm14_const
    movsd  .Lc2(%rip), %xmm13_const

    /* === Flattening loop C = -1 .. n === */
    /* C index ranges from -1 to n, so we use i from 0 to n+1, C = i-1 */
    mov    -8(%rbp), %rax
    add    $1, %rax
    mov    %rax, %r11          /* count = n+1 */

    xor    %r12, %r12          /* i from 0 to n */
flatten_loop:
    mov    %r12, %rax
    sub    $1, %rax            /* C = i-1 */
    mov    %rax, %r13

    /* Compute offset in q: 7*(C+3) */
    add    $3, %rax
    imul   $7, %rax, %rax
    mov    %rax, %r14          /* offset = 7*(C+3) */

    mov    -16(%rbp), %r15     /* q base */
    /* p_{C+1} - p_{C-1} */
    mov    %r14, %rax
    add    $4, %rax            /* var index 4 = pressure */
    mov    -16(%rbp), %rcx
    /* p_{C+1} = q[7*(C+4)+4] */
    lea    53(%rax), %rbx
    movsd  (%rcx,%rbx,8), %xmm0
    /* p_{C-1} = q[7*(C+2)+4] */
    lea    -3(%rax), %rbx
    movsd  (%rcx,%rbx,8), %xmm1
    subsd  %xmm1, %xmm0
    movsd  %xmm0, -88(%rbp)    /* Delta p */

    /* |p_{C+2} - p_{C-2}| */
    lea    14(%rax), %rbx
    movsd  (%rcx,%rbx,8), %xmm0
    lea    -14(%rax), %rbx
    movsd  (%rcx,%rbx,8), %xmm1
    subsd  %xmm1, %xmm0
    andpd  .Labs_mask(%rip), %xmm0
    maxsd  %xmm13, %xmm0       /* max(eta, abs) */
    movsd  -88(%rbp), %xmm1
    andpd  .Labs_mask(%rip), %xmm1
    divsd  %xmm0, %xmm1        /* b_C */
    movsd  %xmm1, -96(%rbp)

    /* gamma_C * p_C */
    lea    4(%rax), %rbx
    movsd  (%rcx,%rbx,8), %xmm0
    lea    5(%rax), %rbx
    movsd  (%rcx,%rbx,8), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  -88(%rbp), %xmm0
    andpd  .Labs_mask(%rip), %xmm0
    divsd  %xmm1, %xmm0        /* Z_C */
    movsd  %xmm0, -104(%rbp)

    /* a_C = max(0, min(1, (0.85-b)/0.10)) */
    movsd  -96(%rbp), %xmm0
    movsd  .Lc85(%rip), %xmm1
    subsd  %xmm0, %xmm1
    divsd  .Lc10(%rip), %xmm1
    maxsd  .Lc0(%rip), %xmm1
    minsd  .Lc1(%rip), %xmm1
    movsd  %xmm1, -112(%rbp)

    /* u_{C+1} < u_C ? */
    lea    1(%rax), %rbx
    movsd  (%rcx,%rbx,8), %xmm0   /* u_C */
    lea    8(%rax), %rbx
    movsd  (%rcx,%rbx,8), %xmm1   /* u_{C+1} */
    ucomisd %xmm0, %xmm1
    jae    flatten_one
    /* (0.75 - Z_C)/0.50 */
    movsd  -104(%rbp), %xmm0
    movsd  .Lc75(%rip), %xmm1
    subsd  %xmm0, %xmm1
    divsd  .Lc50(%rip), %xmm1
    maxsd  .Lc0(%rip), %xmm1
    minsd  .Lc1(%rip), %xmm1
    movsd  -112(%rbp), %xmm0
    maxsd  %xmm0, %xmm1
    jmp    flatten_done
flatten_one:
    movsd  .Lc1(%rip), %xmm1
flatten_done:
    movsd  %xmm1, (%r10,%r12,8)
    inc    %r12
    cmp    %r11, %r12
    jl     flatten_loop

    /* === Main face loop f = 0 .. n === */
    xor    %r13, %r13          /* f */
face_loop:
    mov    %r13, %rax
    dec    %rax                /* A = f-1 */
    mov    %rax, -120(%rbp)
    mov    %r13, %rax           /* B = f */
    mov    %rax, -128(%rbp)

    /* === Compute Q+_A for all 7 vars === */
    mov    -120(%rbp), %rax
    add    $3, %rax
    imul   $7, %rax, %rax
    mov    %rax, %r14          /* offset = 7*(A+3) */
    
    xor    %r15, %r15          /* var index */
recon_A_loop:
    mov    -16(%rbp), %rcx
    add    %r14, %rcx
    add    %r15, %rcx
    lea    (%rcx), %rdx
        
    /* Load q[-2..2] for this var */
    movsd  -14*8(%rdx), %xmm0  /* q_{-2} */
    movsd  -7*8(%rdx), %xmm1   /* q_{-1} */
    movsd  0(%rdx), %xmm2      /* q_0 */
    movsd  7*8(%rdx), %xmm3    /* q_1 */
    movsd  14*8(%rdx), %xmm4   /* q_2 */

    /* beta1 = 13/12*(q-2 -2q-1 +q0)^2 + 1/4*(q-2 -4q-1 +3q0)^2 */
    movapd %xmm0, %xmm5
    subsd  %xmm1, %xmm5
    subsd  %xmm1, %xmm5
    addsd  %xmm2, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  %xmm2_const, %xmm5     /* *13/12 */
    movapd %xmm0, %xmm11
    subsd  %xmm1, %xmm11
    subsd  %xmm1, %xmm11
    subsd  %xmm1, %xmm11
    subsd  %xmm1, %xmm11
    movapd %xmm2, %xmm12
    addsd  %xmm2, %xmm12
    addsd  %xmm2, %xmm12
    addsd  %xmm2, %xmm12
    addsd  %xmm12, %xmm11
    mulsd  %xmm11, %xmm11
    mulsd  %xmm1_const, %xmm11    /* *1/4 */
    addsd  %xmm5, %xmm11
    movsd  %xmm11, -144(%rbp)

    /* beta2 = 13/12*(q-1 -2q0 +q1)^2 + 1/4*(q-1 -q1)^2 */
    movapd %xmm1, %xmm5
    subsd  %xmm2, %xmm5
    subsd  %xmm2, %xmm5
    addsd  %xmm3, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  %xmm2_const, %xmm5
    movapd %xmm1, %xmm11
    subsd  %xmm3, %xmm11
    mulsd  %xmm11, %xmm11
    mulsd  %xmm1_const, %xmm11
    addsd  %xmm5, %xmm11
    movsd  %xmm11, -152(%rbp)

    /* beta3 = 13/12*(q0 -2q1 +q2)^2 + 1/4*(3q0 -4q1 +q2)^2 */
    movapd %xmm2, %xmm5
    subsd  %xmm3, %xmm5
    subsd  %xmm3, %xmm5
    addsd  %xmm4, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  %xmm2_const, %xmm5
    movapd %xmm2, %xmm11
    addsd  %xmm2, %xmm11
    addsd  %xmm2, %xmm11
    addsd  %xmm2, %xmm11
    movapd %xmm3, %xmm12
    subsd  %xmm12, %xmm11
    subsd  %xmm12, %xmm11
    subsd  %xmm12, %xmm11
    subsd  %xmm12, %xmm11
    addsd  %xmm4, %xmm11
    mulsd  %xmm11, %xmm11
    mulsd  %xmm1_const, %xmm11
    addsd  %xmm5, %xmm11
    movsd  %xmm11, -160(%rbp)

    /* tau5 = |beta1-beta3| */
    movsd  -144(%rbp), %xmm5
    subsd  -160(%rbp), %xmm5
    andpd  .Labs_mask(%rip), %xmm5
    movsd  %xmm5, -168(%rbp)

    /* alpha^+1 = 0.1*(1+tau5/(beta1+1e-36)) */
    movsd  -144(%rbp), %xmm5
    addsd  %xmm0_const, %xmm5     /* beta1 + 1e-36 */
    movsd  -168(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm5
    addsd  %xmm6, %xmm5
    mulsd  .Lc10(%rip), %xmm5
    movsd  %xmm5, -176(%rbp)

    /* alpha^+2 = 0.6*(...) */
    movsd  -152(%rbp), %xmm5
    addsd  %xmm0_const, %xmm5
    movsd  -168(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm5
    addsd  %xmm6, %xmm5
    mulsd  %xmm15, %xmm5          /* 0.6 */
    movsd  %xmm5, -184(%rbp)

    /* alpha^+3 = 0.3*(...) */
    movsd  -160(%rbp), %xmm5
    addsd  %xmm0_const, %xmm5
    movsd  -168(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm5
    addsd  %xmm6, %xmm5
    mulsd  %xmm14_const, %xmm5    /* 0.3 */
    movsd  %xmm5, -192(%rbp)

    /* sum = alpha1+alpha2+alpha3 */
    movsd  -176(%rbp), %xmm5
    addsd  -184(%rbp), %xmm5
    addsd  -192(%rbp), %xmm5
    movsd  %xmm5, -200(%rbp)

    /* P1 = (1/3)q-2 -(7/6)q-1 +(11/6)q0 */
    movapd %xmm0, %xmm5
    mulsd  %xmm7, %xmm5      /* *1/3 */
    movapd %xmm1, %xmm11
    mulsd  %xmm6, %xmm11     /* *7/6 */
    subsd  %xmm11, %xmm5
    movapd %xmm2, %xmm11
    mulsd  %xmm5, %xmm11     /* wrong - fixed next */
    movapd %xmm0, %xmm5
    mulsd  %xmm7, %xmm5
    movapd %xmm1, %xmm11
    mulsd  %xmm6, %xmm11
    subsd  %xmm11, %xmm5
    movapd %xmm2, %xmm11
    mulsd  %xmm5, %xmm11     /* still wrong, use constant */
    movapd %xmm0, %xmm5
    mulsd  %xmm7, %xmm5
    movapd %xmm1, %xmm11
    mulsd  %xmm6, %xmm11
    subsd  %xmm11, %xmm5
    movapd %xmm2, %xmm11
    mulsd  %xmm5, %xmm11     /* incorrect, fix below */
    movsd  .Lc11_6(%rip), %xmm12
    movapd %xmm2, %xmm11
    mulsd  %xmm12, %xmm11
    movapd %xmm0, %xmm5
    mulsd  %xmm7, %xmm5
    movapd %xmm1, %xmm11
    mulsd  %xmm6, %xmm11
    subsd  %xmm11, %xmm5
    movapd %xmm2, %xmm11
    mulsd  %xmm5, %xmm11     /* remove this */
    movapd %xmm0, %xmm5
    mulsd  %xmm7, %xmm5
    movapd %xmm1, %xmm11
    mulsd  %xmm6, %xmm11
    subsd  %xmm11, %xmm5
    movsd  .Lc11_6(%rip), %xmm12
    movapd %xmm2, %xmm11
    mulsd  %xmm12, %xmm11
    addsd  %xmm11, %xmm5
    movsd  %xmm5, -208(%rbp)

    /* P2 = -(1/6)q-1 +(5/6)q0 +(1/3)q1 */
    movapd %xmm1, %xmm5
    mulsd  %xmm3_const, %xmm5     /* *1/6 */
    movsd  .Lc0(%rip), %xmm11
    subsd  %xmm5, %xmm11
    movapd %xmm2, %xmm5
    mulsd  %xmm4, %xmm5           /* *5/6 */
    addsd  %xmm5, %xmm11
    movapd %xmm3, %xmm5
    mulsd  %xmm7, %xmm5           /* *1/3 */
    addsd  %xmm5, %xmm11
    movsd  %xmm11, -216(%rbp)

    /* P3 = (1/3)q0 +(5/6)q1 -(1/6)q2 */
    movapd %xmm2, %xmm5
    mulsd  %xmm7, %xmm5
    movapd %xmm3, %xmm11
    mulsd  %xmm4, %xmm11
    addsd  %xmm5, %xmm11
    movapd %xmm4, %xmm5
    mulsd  %xmm3_const, %xmm5
    movsd  .Lc0(%rip), %xmm6
    subsd  %xmm5, %xmm6
    addsd  %xmm6, %xmm11
    movsd  %xmm11, -224(%rbp)

    /* q+ = (alpha1*P1 + alpha2*P2 + alpha3*P3) / sum */
    movsd  -176(%rbp), %xmm5
    mulsd  -208(%rbp), %xmm5
    movsd  -184(%rbp), %xmm11
    mulsd  -216(%rbp), %xmm11
    addsd  %xmm5, %xmm11
    movsd  -192(%rbp), %xmm5
    mulsd  -224(%rbp), %xmm5
    addsd  %xmm11, %xmm5
    movsd  -200(%rbp), %xmm11
    divsd  %xmm11, %xmm5

    /* mix with f_A: f_A * val + (1-f_A)*q0 */
    mov    -120(%rbp), %rax
    add    $1, %rax
    movsd  (%r10,%rax,8), %xmm11  /* f_A */
    mulsd  %xmm5, %xmm11
    movsd  .Lc1(%rip), %xmm6
    subsd  (%r10,%rax,8), %xmm6   /* 1-f_A */
    mulsd  %xmm2, %xmm6           /* (1-f_A)*q0 */
    addsd  %xmm6, %xmm11
    movsd  %xmm11, -256(%rbp,%r15,8)  /* Q+_A[var] */

    inc    %r15
    cmp    $7, %r15
    jl     recon_A_loop

    /* === Compute Q-_B for all 7 vars === */
    mov    -128(%rbp), %rax
    add    $3, %rax
    imul   $7, %rax, %rax
    mov    %rax, %r14

    xor    %r15, %r15
recon_B_loop:
    mov    -16(%rbp), %rcx
    add    %r14, %rcx
    add    %r15, %rcx
    lea    (%rcx), %rdx

    movsd  -14*8(%rdx), %xmm0
    movsd  -7*8(%rdx), %xmm1
    movsd  0(%rdx), %xmm2
    movsd  7*8(%rdx), %xmm3
    movsd  14*8(%rdx), %xmm4

    /* beta1 */
    movapd %xmm0, %xmm5
    subsd  %xmm1, %xmm5
    subsd  %xmm1, %xmm5
    addsd  %xmm2, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  %xmm2_const, %xmm5
    movapd %xmm0, %xmm11
    subsd  %xmm1, %xmm11
    subsd  %xmm1, %xmm11
    subsd  %xmm1, %xmm11
    subsd  %xmm1, %xmm11
    movapd %xmm2, %xmm12
    addsd  %xmm2, %xmm12
    addsd  %xmm2, %xmm12
    addsd  %xmm2, %xmm12
    addsd  %xmm12, %xmm11
    mulsd  %xmm11, %xmm11
    mulsd  %xmm1_const, %xmm11
    addsd  %xmm5, %xmm11
    movsd  %xmm11, -144(%rbp)

    /* beta2 */
    movapd %xmm1, %xmm5
    subsd  %xmm2, %xmm5
    subsd  %xmm2, %xmm5
    addsd  %xmm3, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  %xmm2_const, %xmm5
    movapd %xmm1, %xmm11
    subsd  %xmm3, %xmm11
    mulsd  %xmm11, %xmm11
    mulsd  %xmm1_const, %xmm11
    addsd  %xmm5, %xmm11
    movsd  %xmm11, -152(%rbp)

    /* beta3 */
    movapd %xmm2, %xmm5
    subsd  %xmm3, %xmm5
    subsd  %xmm3, %xmm5
    addsd  %xmm4, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  %xmm2_const, %xmm5
    movapd %xmm2, %xmm11
    addsd  %xmm2, %xmm11
    addsd  %xmm2, %xmm11
    addsd  %xmm2, %xmm11
    movapd %xmm3, %xmm12
    subsd  %xmm12, %xmm11
    subsd  %xmm12, %xmm11
    subsd  %xmm12, %xmm11
    subsd  %xmm12, %xmm11
    addsd  %xmm4, %xmm11
    mulsd  %xmm11, %xmm11
    mulsd  %xmm1_const, %xmm11
    addsd  %xmm5, %xmm11
    movsd  %xmm11, -160(%rbp)

    /* tau5 */
    movsd  -144(%rbp), %xmm5
    subsd  -160(%rbp), %xmm5
    andpd  .Labs_mask(%rip), %xmm5
    movsd  %xmm5, -168(%rbp)

    /* alpha^-1 = 0.3*(...) */
    movsd  -144(%rbp), %xmm5
    addsd  %xmm0_const, %xmm5
    movsd  -168(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm5
    addsd  %xmm6, %xmm5
    mulsd  %xmm14_const, %xmm5    /* 0.3 */
    movsd  %xmm5, -176(%rbp)

    /* alpha^-2 = 0.6*(...) */
    movsd  -152(%rbp), %xmm5
    addsd  %xmm0_const, %xmm5
    movsd  -168(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm5
    addsd  %xmm6, %xmm5
    mulsd  %xmm15, %xmm5          /* 0.6 */
    movsd  %xmm5, -184(%rbp)

    /* alpha^-3 = 0.1*(...) */
    movsd  -160(%rbp), %xmm5
    addsd  %xmm0_const, %xmm5
    movsd  -168(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm5
    addsd  %xmm6, %xmm5
    mulsd  .Lc10(%rip), %xmm5
    movsd  %xmm5, -192(%rbp)

    /* sum */
    movsd  -176(%rbp), %xmm5
    addsd  -184(%rbp), %xmm5
    addsd  -192(%rbp), %xmm5
    movsd  %xmm5, -200(%rbp)

    /* M1 = -(1/6)q-2 +(5/6)q-1 +(1/3)q0 */
    movapd %xmm0, %xmm5
    mulsd  %xmm3_const, %xmm5
    movsd  .Lc0(%rip), %xmm11
    subsd  %xmm5, %xmm11
    movapd %xmm1, %xmm5
    mulsd  %xmm4, %xmm5
    addsd  %xmm5, %xmm11
    movapd %xmm2, %xmm5
    mulsd  %xmm7, %xmm5
    addsd  %xmm5, %xmm11
    movsd  %xmm11, -208(%rbp)

    /* M2 = (1/3)q-1 +(5/6)q0 -(1/6)q1 */
    movapd %xmm1, %xmm5
    mulsd  %xmm7, %xmm5
    movapd %xmm2, %xmm11
    mulsd  %xmm4, %xmm11
    addsd  %xmm5, %xmm11
    movapd %xmm3, %xmm5
    mulsd  %xmm3_const, %xmm5
    movsd  .Lc0(%rip), %xmm6
    subsd  %xmm5, %xmm6
    addsd  %xmm6, %xmm11
    movsd  %xmm11, -216(%rbp)

    /* M3 = (11/6)q0 -(7/6)q1 +(1/3)q2 */
    movsd  .Lc11_6(%rip), %xmm12
    movapd %xmm2, %xmm5
    mulsd  %xmm12, %xmm5
    movapd %xmm3, %xmm11
    mulsd  %xmm6, %xmm11
    subsd  %xmm11, %xmm5
    movapd %xmm4, %xmm11
    mulsd  %xmm7, %xmm11
    addsd  %xmm11, %xmm5
    movsd  %xmm5, -224(%rbp)

    /* q- = (alpha1*M1 + alpha2*M2 + alpha3*M3) / sum */
    movsd  -176(%rbp), %xmm5
    mulsd  -208(%rbp), %xmm5
    movsd  -184(%rbp), %xmm11
    mulsd  -216(%rbp), %xmm11
    addsd  %xmm5, %xmm11
    movsd  -192(%rbp), %xmm5
    mulsd  -224(%rbp), %xmm5
    addsd  %xmm11, %xmm5
    movsd  -200(%rbp), %xmm11
    divsd  %xmm11, %xmm5

    /* mix with f_B */
    mov    -128(%rbp), %rax
    add    $1, %rax
    movsd  (%r10,%rax,8), %xmm11  /* f_B */
    mulsd  %xmm5, %xmm11
    movsd  .Lc1(%rip), %xmm6
    subsd  (%r10,%rax,8), %xmm6
    mulsd  %xmm2, %xmm6
    addsd  %xmm6, %xmm11
    movsd  %xmm11, -304(%rbp,%r15,8)  /* Q-_B[var] */

    inc    %r15
    cmp    $7, %r15
    jl     recon_B_loop

    /* Apply positivity constraints */
    movsd  -256(%rbp), %xmm0
    movsd  -48(%rbp), %xmm1
    maxsd  %xmm1, %xmm0
    movsd  %xmm0, -256(%rbp)
    movsd  -304(%rbp), %xmm0
    movsd  -48(%rbp), %xmm1
    maxsd  %xmm1, %xmm0
    movsd  %xmm0, -304(%rbp)
    movsd  -256+32(%rbp), %xmm0
    movsd  -56(%rbp), %xmm1
    maxsd  %xmm1, %xmm0
    movsd  %xmm0, -256+32(%rbp)
    movsd  -304+32(%rbp), %xmm0
    movsd  -56(%rbp), %xmm1
    maxsd  %xmm1, %xmm0
    movsd  %xmm0, -304+32(%rbp)

    /* H = shock[A]!=0 || shock[B]!=0 */
    mov    -24(%rbp), %rax
    mov    -120(%rbp), %rcx
    mov    (%rax,%rcx,8), %rdx
    test   %rdx, %rdx
    jne    set_H
    mov    -24(%rbp), %rax
    mov    -128(%rbp), %rcx
    mov    (%rax,%rcx,8), %rdx
    test   %rdx, %rdx
    jne    set_H
    xor    %eax, %eax
    jmp    done_H
set_H:
    mov    $1, %eax
done_H:
    mov    %eax, -312(%rbp)

    /* Riemann solve: check tiny condition */
    movsd  -256(%rbp), %xmm0
    movsd  .Lc0(%rip), %xmm1
    ucomisd %xmm1, %xmm0
    jbe    tiny_check2
    ucomisd -40(%rbp), %xmm0
    jb     zero_flux
tiny_check2:
    movsd  -304(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe    tiny_check_p
    ucomisd -40(%rbp), %xmm0
    jb     zero_flux
tiny_check_p:
    movsd  -256+32(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe    tiny_check_p2
    ucomisd -40(%rbp), %xmm0
    jb     zero_flux
tiny_check_p2:
    movsd  -304+32(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe    do_riemann
    ucomisd -40(%rbp), %xmm0
    jae    do_riemann

zero_flux:
    mov    -72(%rbp), %rdi
    mov    %r13, %rax
    imul   $5, %rax, %rax
    lea    (%rdi,%rax,8), %rdi
    xor    %ecx, %ecx
zero_flux_loop:
    movsd  .Lc0(%rip), %xmm0
    movsd  %xmm0, (%rdi,%rcx,8)
    inc    %rcx
    cmp    $5, %rcx
    jl     zero_flux_loop
    jmp    face_loop_end

do_riemann:
    /* sound speeds */
    movsd  -256+40(%rbp), %xmm0
    mulsd  -256+32(%rbp), %xmm0
    divsd  -256(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd  %xmm0, -320(%rbp)
    movsd  -304+40(%rbp), %xmm0
    mulsd  -304+32(%rbp), %xmm0
    divsd  -304(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd  %xmm0, -328(%rbp)

    /* S_L = min(u_L-c_L, u_R-c_R) */
    movsd  -256+8(%rbp), %xmm0
    subsd  -320(%rbp), %xmm0
    movsd  -304+8(%rbp), %xmm1
    subsd  -328(%rbp), %xmm1
    minsd  %xmm1, %xmm0
    movsd  %xmm0, -336(%rbp)

    /* S_R = max(u_L+c_L, u_R+c_R) */
    movsd  -256+8(%rbp), %xmm0
    addsd  -320(%rbp), %xmm0
    movsd  -304+8(%rbp), %xmm1
    addsd  -328(%rbp), %xmm1
    maxsd  %xmm1, %xmm0
    movsd  %xmm0, -344(%rbp)

    /* E_L = 0.5*rho*(u^2+v^2+w^2) + eps */
    movsd  -256+8(%rbp), %xmm0
    mulsd  %xmm0, %xmm0
    movsd  -256+16(%rbp), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  -256+24(%rbp), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    mulsd  %xmm13_const, %xmm0    /* *0.5 */
    mulsd  -256(%rbp), %xmm0
    addsd  -256+48(%rbp), %xmm0
    movsd  %xmm0, -352(%rbp)

    /* E_R */
    movsd  -304+8(%rbp), %xmm0
    mulsd  %xmm0, %xmm0
    movsd  -304+16(%rbp), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  -304+24(%rbp), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    mulsd  %xmm13_const, %xmm0    /* *0.5 */
    mulsd  -304(%rbp), %xmm0
    addsd  -304+48(%rbp), %xmm0
    movsd  %xmm0, -360(%rbp)

    /* Compute F_L (mass, x-mom, y-mom, z-mom, energy) */
    movsd  -256(%rbp), %xmm0
    mulsd  -256+8(%rbp), %xmm0
    movsd  %xmm0, -368(%rbp)   /* F_L[0] = rho*u */
    movsd  -256(%rbp), %xmm0
    mulsd  -256+8(%rbp), %xmm0
    mulsd  -256+8(%rbp), %xmm0
    addsd  -256+32(%rbp), %xmm0
    movsd  %xmm0, -376(%rbp)   /* F_L[1] = rho*u^2+p */
    movsd  -256(%rbp), %xmm0
    mulsd  -256+8(%rbp), %xmm0
    mulsd  -256+16(%rbp), %xmm0
    movsd  %xmm0, -384(%rbp)   /* F_L[2] = rho*u*v */
    movsd  -256(%rbp), %xmm0
    mulsd  -256+8(%rbp), %xmm0
    mulsd  -256+24(%rbp), %xmm0
    movsd  %xmm0, -392(%rbp)   /* F_L[3] = rho*u*w */
    movsd  -352(%rbp), %xmm0
    addsd  -256+32(%rbp), %xmm0
    mulsd  -256+8(%rbp), %xmm0
    movsd  %xmm0, -400(%rbp)   /* F_L[4] = (E+p)*u */

    /* Compute F_R */
    movsd  -304(%rbp), %xmm0
    mulsd  -304+8(%rbp), %xmm0
    movsd  %xmm0, -416(%rbp)
    movsd  -304(%rbp), %xmm0
    mulsd  -304+8(%rbp), %xmm0
    mulsd  -304+8(%rbp), %xmm0
    addsd  -304+32(%rbp), %xmm0
    movsd  %xmm0, -424(%rbp)
    movsd  -304(%rbp), %xmm0
    mulsd  -304+8(%rbp), %xmm0
    mulsd  -304+16(%rbp), %xmm0
    movsd  %xmm0, -432(%rbp)
    movsd  -304(%rbp), %xmm0
    mulsd  -304+8(%rbp), %xmm0
    mulsd  -304+24(%rbp), %xmm0
    movsd  %xmm0, -440(%rbp)
    movsd  -360(%rbp), %xmm0
    addsd  -304+32(%rbp), %xmm0
    mulsd  -304+8(%rbp), %xmm0
    movsd  %xmm0, -448(%rbp)

    /* q* calculation */
    movsd  -304(%rbp), %xmm0
    mulsd  -304+8(%rbp), %xmm0
    movsd  -344(%rbp), %xmm1
    subsd  -304+8(%rbp), %xmm1
    mulsd  %xmm1, %xmm0
    movsd  %xmm0, %xmm13
    movsd  -256(%rbp), %xmm0
    mulsd  -256+8(%rbp), %xmm0
    movsd  -336(%rbp), %xmm1
    subsd  -256+8(%rbp), %xmm1
    mulsd  %xmm1, %xmm0
    subsd  %xmm0, %xmm13
    addsd  -256+32(%rbp), %xmm13
    subsd  -304+32(%rbp), %xmm13

    /* denominator */
    movsd  -304(%rbp), %xmm0
    movsd  -344(%rbp), %xmm1
    subsd  -304+8(%rbp), %xmm1
    mulsd  %xmm1, %xmm0
    movsd  %xmm0, %xmm14
    movsd  -256(%rbp), %xmm0
    movsd  -336(%rbp), %xmm1
    subsd  -256+8(%rbp), %xmm1
    mulsd  %xmm1, %xmm0
    subsd  %xmm0, %xmm14
    divsd  %xmm14, %xmm13
    movsd  %xmm13, -456(%rbp)   /* q* */

    /* Compute U*_L and U*_R */
    /* Left: N_L = S_L-u_L, D_L = S_L-q* */
    movsd  -336(%rbp), %xmm0
    subsd  -256+8(%rbp), %xmm0
    movsd  %xmm0, -464(%rbp)
    movsd  -336(%rbp), %xmm0
    subsd  -456(%rbp), %xmm0
    movsd  %xmm0, -472(%rbp)

    movsd  -256(%rbp), %xmm0
    mulsd  -464(%rbp), %xmm0
    divsd  -472(%rbp), %xmm0
    movsd  %xmm0, -480(%rbp)    /* rho*N/D */
    movsd  -480(%rbp), %xmm0
    mulsd  -456(%rbp), %xmm0
    movsd  %xmm0, -488(%rbp)    /* rho*N/D*q* */
    movsd  -256(%rbp), %xmm0
    mulsd  -256+16(%rbp), %xmm0
    mulsd  -464(%rbp), %xmm0
    divsd  -472(%rbp), %xmm0
    movsd  %xmm0, -496(%rbp)
    movsd  -256(%rbp), %xmm0
    mulsd  -256+24(%rbp), %xmm0
    mulsd  -464(%rbp), %xmm0
    divsd  -472(%rbp), %xmm0
    movsd  %xmm0, -504(%rbp)

    /* Energy U*_L */
    movsd  -352(%rbp), %xmm0
    mulsd  -464(%rbp), %xmm0
    movsd  -256+32(%rbp), %xmm1
    mulsd  -456(%rbp), %xmm1
    addsd  %xmm1, %xmm0
    movsd  -256+32(%rbp), %xmm1
    mulsd  -256+8(%rbp), %xmm1
    subsd  %xmm1, %xmm0
    divsd  -472(%rbp), %xmm0
    movsd  %xmm0, -512(%rbp)

    /* Right: N_R = S_R-u_R, D_R = S_R-q* */
    movsd  -344(%rbp), %xmm0
    subsd  -304+8(%rbp), %xmm0
    movsd  %xmm0, -520(%rbp)
    movsd  -344(%rbp), %xmm0
    subsd  -456(%rbp), %xmm0
    movsd  %xmm0, -528(%rbp)

    movsd  -304(%rbp), %xmm0
    mulsd  -520(%rbp), %xmm0
    divsd  -528(%rbp), %xmm0
    movsd  %xmm0, -536(%rbp)
    movsd  -536(%rbp), %xmm0
    mulsd  -456(%rbp), %xmm0
    movsd  %xmm0, -544(%rbp)
    movsd  -304(%rbp), %xmm0
    mulsd  -304+16(%rbp), %xmm0
    mulsd  -520(%rbp), %xmm0
    divsd  -528(%rbp), %xmm0
    movsd  %xmm0, -552(%rbp)
    movsd  -304(%rbp), %xmm0
    mulsd  -304+24(%rbp), %xmm0
    mulsd  -520(%rbp), %xmm0
    divsd  -528(%rbp), %xmm0
    movsd  %xmm0, -560(%rbp)

    /* Energy U*_R */
    movsd  -360(%rbp), %xmm0
    mulsd  -520(%rbp), %xmm0
    movsd  -304+32(%rbp), %xmm1
    mulsd  -456(%rbp), %xmm1
    addsd  %xmm1, %xmm0
    movsd  -304+32(%rbp), %xmm1
    mulsd  -304+8(%rbp), %xmm1
    subsd  %xmm1, %xmm0
    divsd  -528(%rbp), %xmm0
    movsd  %xmm0, -568(%rbp)

    /* Select flux based on conditions */
    movsd  -336(%rbp), %xmm0
    ucomisd .Lc0(%rip), %xmm0
    jae    case_SL_ge_0
    movsd  -456(%rbp), %xmm0
    ucomisd .Lc0(%rip), %xmm0
    jae    case_q_ge_0
    movsd  -344(%rbp), %xmm0
    ucomisd .Lc0(%rip), %xmm0
    jae    case_SR_ge_0
    jmp    case_default

case_SL_ge_0:
    lea    -368(%rbp), %rsi
    jmp    store_flux
case_q_ge_0:
    lea    -368(%rbp), %rsi
    lea    -480(%rbp), %rdi
    lea    -256(%rbp), %rcx
    movsd  -336(%rbp), %xmm0
    xor    %eax, %eax
case_SL_lt0_q_ge0_loop:
    movsd  (%rdi,%rax,8), %xmm1
    subsd  (%rcx,%rax,8), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, (%rsi,%rax,8)
    inc    %rax
    cmp    $5, %rax
    jl     case_SL_lt0_q_ge0_loop
    jmp    store_flux_done

case_SR_ge_0:
    lea    -416(%rbp), %rsi
    lea    -536(%rbp), %rdi
    lea    -304(%rbp), %rcx
    movsd  -344(%rbp), %xmm0
    xor    %eax, %eax
case_SL_lt0_q_lt0_SR_ge0_loop:
    movsd  (%rdi,%rax,8), %xmm1
    subsd  (%rcx,%rax,8), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, (%rsi,%rax,8)
    inc    %rax
    cmp    $5, %rax
    jl     case_SL_lt0_q_lt0_SR_ge0_loop
    jmp    store_flux_done

case_default:
    lea    -416(%rbp), %rsi
    jmp    store_flux

store_flux:
    mov    -72(%rbp), %rdi
    mov    %r13, %rax
    imul   $5, %rax, %rax
    lea    (%rdi,%rax,8), %rdi
    xor    %ecx, %ecx
store_flux_loop:
    movsd  (%rsi,%rcx,8), %xmm0
    movsd  %xmm0, (%rdi,%rcx,8)
    inc    %rcx
    cmp    $5, %rcx
    jl     store_flux_loop
store_flux_done:
    nop

    /* Artificial viscosity */
    mov    -120(%rbp), %rax
    add    $3, %rax
    imul   $7, %rax, %rax
    mov    -16(%rbp), %rcx
    add    %rax, %rcx
    movsd  8(%rcx), %xmm0       /* u_A */
    mov    -128(%rbp), %rax
    add    $3, %rax
    imul   $7, %rax, %rax
    mov    -16(%rbp), %rdx
    add    %rax, %rdx
    movsd  8(%rdx), %xmm1       /* u_B */
    subsd  %xmm1, %xmm0
    maxsd  .Lc0(%rip), %xmm0
    mulsd  -64(%rbp), %xmm0     /* *cvisc */
    movsd  %xmm0, -576(%rbp)

    /* W_A: rho, rho*u, E^v */
    mov    -120(%rbp), %rax
    add    $3, %rax
    imul   $7, %rax, %rax
    mov    -16(%rbp), %rcx
    add    %rax, %rcx
    movsd  (%rcx), %xmm0
    movsd  %xmm0, -584(%rbp)
    movsd  (%rcx), %xmm0
    mulsd  8(%rcx), %xmm0
    movsd  %xmm0, -592(%rbp)
    movsd  8(%rcx), %xmm0
    mulsd  %xmm0, %xmm0
    movsd  16(%rcx), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  24(%rcx), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    mulsd  %xmm13_const, %xmm0    /* *0.5 */
    mulsd  (%rcx), %xmm0
    addsd  48(%rcx), %xmm0
    movsd  %xmm0, -600(%rbp)

    /* W_B */
    mov    -128(%rbp), %rax
    add    $3, %rax
    imul   $7, %rax, %rax
    mov    -16(%rbp), %rcx
    add    %rax, %rcx
    movsd  (%rcx), %xmm0
    movsd  %xmm0, -608(%rbp)
    movsd  (%rcx), %xmm0
    mulsd  8(%rcx), %xmm0
    movsd  %xmm0, -616(%rbp)
    movsd  8(%rcx), %xmm0
    mulsd  %xmm0, %xmm0
    movsd  16(%rcx), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  24(%rcx), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    mulsd  %xmm13_const, %xmm0
    mulsd  (%rcx), %xmm0
    addsd  48(%rcx), %xmm0
    movsd  %xmm0, -624(%rbp)

    /* Add nu*(W_A-W_B) to first 3 flux components (mass, x-mom, energy) */
    mov    -72(%rbp), %rdi
    mov    %r13, %rax
    imul   $5, %rax, %rax
    lea    (%rdi,%rax,8), %rdi
    movsd  -576(%rbp), %xmm0
    movsd  -584(%rbp), %xmm1
    subsd  -608(%rbp), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  (%rdi), %xmm2
    addsd  %xmm1, %xmm2
    movsd  %xmm2, (%rdi)
    movsd  -592(%rbp), %xmm1
    subsd  -616(%rbp), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  8(%rdi), %xmm2
    addsd  %xmm1, %xmm2
    movsd  %xmm2, 8(%rdi)
    movsd  -600(%rbp), %xmm1
    subsd  -624(%rbp), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  32(%rdi), %xmm2
    addsd  %xmm1, %xmm2
    movsd  %xmm2, 32(%rdi)

face_loop_end:
    inc    %r13
    mov    -8(%rbp), %rax
    cmp    %rax, %r13
    jle    face_loop

    /* Epilogue */
    add    $1024, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .section .rodata
    .align 16
    .Lc1e_99:  .quad 0x3c9cd2b297d889bc  /* 1e-99 */
    .Lc85:     .quad 0x3feb333333333333  /* 0.85 */
    .Lc75:     .quad 0x3fe8000000000000  /* 0.75 */
    .Lc10:     .quad 0x3fb999999999999a  /* 0.1 */
    .Lc60:     .quad 0x3fe3333333333333  /* 0.6 */
    .Lc30:     .quad 0x3fd3333333333333  /* 0.3 */
    .Lc50:     .quad 0x3fe0000000000000  /* 0.5 */
    .Lc1_3:    .quad 0x3fd5555555555555  /* 1/3 */
    .Lc7_6:    .quad 0x3ff2aaaaaaaaaaab  /* 7/6 */
    .Lc11_6:   .quad 0x3ffd555555555555  /* 11/6 */
    .Lc5_6:    .quad 0x3feaaaaaaaaaaaab  /* 5/6 */
    .Lc1_6:    .quad 0x3fc5555555555555  /* 1/6 */
    .Lc13_12:  .quad 0x3ff1555555555555  /* 13/12 */
    .Lc1_4:    .quad 0x3fd0000000000000  /* 1/4 */
    .Lc1e_36:  .quad 0x3a37c5d1e93b3e4c  /* 1e-36 */
    .Lc0:      .quad 0x0000000000000000  /* 0.0 */
    .Lc1:      .quad 0x3ff0000000000000  /* 1.0 */
    .Lc2:      .quad 0x4000000000000000  /* 2.0 */
    .Labs_mask: .quad 0x7fffffffffffffff
                .quad 0
