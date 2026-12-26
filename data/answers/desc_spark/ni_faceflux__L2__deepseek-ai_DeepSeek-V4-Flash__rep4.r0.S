/* ni_faceflux implementation for x86-64 Linux, AT&T syntax */
    .text
    .globl ni_faceflux

/* Parameters:
   rdi = n
   rsi = q
   rdx = shock
   rcx = hybrid
   r8  = tiny
   r9  = smalldens
   stack: 8(%rsp)  = smallpres
          16(%rsp) = cvisc
          24(%rsp) = flux
*/

ni_faceflux:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $320, %rsp          /* local buffer for temporary arrays */

    /* Save constants to stack for later use */
    mov    %rdi, -8(%rbp)      /* n */
    mov    %rsi, -16(%rbp)     /* q */
    mov    %rdx, -24(%rbp)     /* shock */
    mov    %rcx, -32(%rbp)     /* hybrid */
    movsd  %xmm0, -40(%rbp)    /* tiny */
    movsd  %xmm1, -48(%rbp)    /* smalldens */
    movsd  %xmm2, -56(%rbp)    /* smallpres */
    movsd  %xmm3, -64(%rbp)    /* cvisc */
    mov    24(%rbp), %rax
    mov    %rax, -72(%rbp)     /* flux */

    /* Constants for flattening */
    movsd  .Lc1e_99(%rip), %xmm15     /* eta = 1e-99 */
    movsd  .Lc85(%rip), %xmm14        /* 0.85 */
    movsd  .Lc75(%rip), %xmm13        /* 0.75 */
    movsd  .Lc10(%rip), %xmm12        /* 0.10 */
    movsd  .Lc60(%rip), %xmm11        /* 0.60 */
    movsd  .Lc30(%rip), %xmm10        /* 0.30 */
    movsd  .Lc1_3(%rip), %xmm9        /* 1/3 */
    movsd  .Lc7_6(%rip), %xmm8        /* 7/6 */
    movsd  .Lc11_6(%rip), %xmm7       /* 11/6 */
    movsd  .Lc5_6(%rip), %xmm6        /* 5/6 */
    movsd  .Lc1_6(%rip), %xmm5        /* 1/6 */
    movsd  .Lc13_12(%rip), %xmm4      /* 13/12 */
    movsd  .Lc1_4(%rip), %xmm3       /* 1/4 */
    movsd  .Lc1e_36(%rip), %xmm2      /* 1e-36 */
    movsd  .Lc0(%rip), %xmm1          /* 0.0 */
    movsd  .Lc2(%rip), %xmm0          /* 2.0 */

    /* Precompute flattening coefficients f_C for C=-1..n */
    /* We'll store f in a local array at -80(%rbp) onwards */
    lea    -80(%rbp), %r10           /* f array location */
    mov    -8(%rbp), %rax            /* n */
    lea    1(%rax), %r11             /* number of cells for flattening = n+2 */

    /* Loop over C = -1 .. n */
    mov    $0, %r12                  /* index offset from -1 */
    /* We'll store at offset r12*8 from r10 */

flatten_loop:
    /* Compute indices */
    /* C = -1 + r12 */
    lea    -1(%r12), %eax
    movslq %eax, %r13                /* C */

    /* Load q pointer */
    mov    -16(%rbp), %r14
    /* cell index base = 7*(C+3) */
    lea    3(%r13), %eax
    imul   $7, %rax, %rax
    lea    (%r14,%rax,8), %r15       /* pointer to q[C] */

    /* Cell indices: C-2, C-1, C, C+1, C+2 */
    /* We'll compute p_{C+1}, p_{C-1}, p_{C+2}, p_{C-2} using sh offsets */
    /* p is offset 4 in cell (0-indexed: density=0, u=1, v=2, w=3, p=4, gamma=5, eps=6) */
    /* pointer to p_{C+1} = q[C+1]+4*8 */
    lea    7(%rax), %rbx
    mov    (%r14,%rbx,8), %xmm0      /* p_{C+1} */
    lea    -7(%rax), %rbx
    mov    (%r14,%rbx,8), %xmm1      /* p_{C-1} */
    subsd  %xmm1, %xmm0              /* Del p_C = p_{C+1} - p_{C-1} */
    movsd  %xmm0, -88(%rbp)          /* store Delta p */

    /* Compute |p_{C+2} - p_{C-2}| */
    lea    14(%rax), %rbx
    mov    (%r14,%rbx,8), %xmm0      /* p_{C+2} */
    lea    -14(%rax), %rbx
    mov    (%r14,%rbx,8), %xmm1      /* p_{C-2} */
    subsd  %xmm1, %xmm0
    andpd  .Labs_mask(%rip), %xmm0   /* abs */
    maxsd  %xmm15, %xmm0             /* max(eta, abs) */
    movsd  -88(%rbp), %xmm1
    andpd  .Labs_mask(%rip), %xmm1   /* abs(Delta p) */
    divsd  %xmm0, %xmm1              /* b_C */
    movsd  %xmm1, -96(%rbp)          /* store b_C */

    /* Compute gamma_C * p_C */
    mov    (%r14,%rax,8), %xmm0      /* p_C */
    lea    5(%rax), %rbx
    mov    (%r14,%rbx,8), %xmm1      /* gamma */
    mulsd  %xmm0, %xmm1
    movsd  -88(%rbp), %xmm0
    andpd  .Labs_mask(%rip), %xmm0
    divsd  %xmm1, %xmm0              /* Z_C = Del p / (gamma*p) */
    movsd  %xmm0, -104(%rbp)         /* store Z_C */

    /* a_C = max(0, min(1, (0.85 - b) / (0.85-0.75))) */
    movsd  -96(%rbp), %xmm0
    movsd  .Lc85(%rip), %xmm1
    subsd  %xmm0, %xmm1              /* 0.85 - b */
    divsd  .Lc10(%rip), %xmm1        /* /0.10 */
    maxsd  .Lc0(%rip), %xmm1
    movsd  .Lc1(%rip), %xmm2
    minsd  %xmm2, %xmm1
    movsd  %xmm1, -112(%rbp)         /* store a_C */

    /* Check u_{C+1} < u_C */
    mov    (%r14,%rax,8), %xmm0      /* u_C = q[C][1] */
    lea    8(%rax), %rbx
    mov    (%r14,%rbx,8), %xmm1      /* u_{C+1} */
    ucomisd %xmm0, %xmm1
    jae    flatten_one               /* if u_{C+1} >= u_C, f_C=1 */

    /* Otherwise: f_C = max(a_C, min(1, (0.75 - Z_C)/(0.5))) */
    movsd  -104(%rbp), %xmm0
    movsd  .Lc75(%rip), %xmm1
    subsd  %xmm0, %xmm1
    divsd  .Lc50(%rip), %xmm1        /* /0.5 */
    maxsd  .Lc0(%rip), %xmm1
    movsd  .Lc1(%rip), %xmm2
    minsd  %xmm2, %xmm1
    movsd  -112(%rbp), %xmm2
    maxsd  %xmm2, %xmm1
    jmp    flatten_done
flatten_one:
    movsd  .Lc1(%rip), %xmm1
flatten_done:
    movsd  %xmm1, (%r10,%r12,8)      /* store f_C */
    inc    %r12
    cmp    %r11, %r12
    jl     flatten_loop

    /* Reconstruction and flux computation per face */
    mov    -8(%rbp), %r12            /* n */
    xor    %r13, %r13                /* f index 0..n */

face_loop:
    /* Face f: between A = f-1 and B = f */
    /* We need Q+_A and Q-_B, so need reconstruction for A and B cells */
    /* For each face, we'll compute needed reconstructions */

    /* First, for cell A = f-1: */
    mov    %r13, %rax
    dec    %rax                     /* A = f-1 */
    mov    %rax, -120(%rbp)         /* store A */

    /* Load q pointer */
    mov    -16(%rbp), %r14

    /* Helper macro to reconstruct for cell index C */
    /* We'll write code for one direction (plus) for A and minus for B */
    /* For simplicity, we reconstruct both plus and minus for both cells */
    /* We'll store Q+_A in an array at -128(%rbp) (5 doubles: rho,u,v,w,p,gamma,eps) = actually 7 but we need all 7 ? for flux we need all 7 */
    /* We'll just compute on the fly per face using inline code */

    /* === Reconstruction for cell A === */
    /* C = A, need q_{-2}, q_{-1}, q_0, q_1, q_2 where q_k = q[A+k] */
    /* Calculate indices: base = 7*(A+3) */

    /* Compute Q+_A and Q-_A for all 7 variables */
    /* We'll use local storage -160(%rbp) for Q+_A, -216(%rbp) for Q-_A (7 doubles each) */
    /* loop over 7 variables */

    /* For each variable var=0..6: */
    mov    $0, %r15                 /* var index */

recon_A_plus_loop:
    /* Load q_{-2}, q_{-1}, q_0, q_1, q_2 for this var */
    /* q_0 = q[A] */
    mov    -120(%rbp), %rax          /* A */
    lea    3(%rax), %ecx             /* A+3 */
    imul   $7, %rcx, %rcx
    add    %r15, %rcx                /* offset to var */
    lea    (%r14,%rcx,8), %rdx       /* pointer to q[A][var] */

    /* Load values */
    movsd  -14*8(%rdx), %xmm0        /* q_{-2} */
    movsd  -7*8(%rdx), %xmm1         /* q_{-1} */
    movsd  0(%rdx), %xmm2            /* q_0 */
    movsd  7*8(%rdx), %xmm3          /* q_1 */
    movsd  14*8(%rdx), %xmm4         /* q_2 */

    /* Compute beta1,beta2,beta3 */
    /* beta1 = 13/12*(q-2 -2q-1 +q0)^2 + 1/4*(q-2 -4q-1 +3q0)^2 */
    movsd  %xmm0, %xmm5
    subsd  %xmm1, %xmm5
    subsd  %xmm1, %xmm5              /* q-2 -2q-1 */
    addsd  %xmm2, %xmm5              /* +q0 */
    mulsd  %xmm5, %xmm5              /* square */
    mulsd  %xmm4, %xmm5              /* *13/12 */
    movsd  %xmm0, %xmm6
    subsd  %xmm1, %xmm6
    subsd  %xmm1, %xmm6
    subsd  %xmm1, %xmm6
    subsd  %xmm1, %xmm6              /* q-2 -4q-1 */
    movsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7              /* 3q0 */
    addsd  %xmm7, %xmm6              /* +3q0 */
    mulsd  %xmm6, %xmm6
    mulsd  %xmm3, %xmm6              /* *1/4 */
    addsd  %xmm5, %xmm6              /* beta1 */
    movsd  %xmm6, -224(%rbp)         /* store beta1 */

    /* beta2 = 13/12*(q-1 -2q0 +q1)^2 + 1/4*(q-1 -q1)^2 */
    movsd  %xmm1, %xmm5
    subsd  %xmm2, %xmm5
    subsd  %xmm2, %xmm5              /* q-1 -2q0 */
    addsd  %xmm3, %xmm5              /* +q1 */
    mulsd  %xmm5, %xmm5
    mulsd  %xmm4, %xmm5              /* *13/12 */
    movsd  %xmm1, %xmm6
    subsd  %xmm3, %xmm6              /* q-1 - q1 */
    mulsd  %xmm6, %xmm6
    mulsd  %xmm3, %xmm6              /* *1/4 */
    addsd  %xmm5, %xmm6              /* beta2 */
    movsd  %xmm6, -232(%rbp)

    /* beta3 = 13/12*(q0 -2q1 +q2)^2 + 1/4*(3q0 -4q1 +q2)^2 */
    movsd  %xmm2, %xmm5
    subsd  %xmm3, %xmm5
    subsd  %xmm3, %xmm5              /* q0 -2q1 */
    addsd  %xmm4, %xmm5              /* +q2 */
    mulsd  %xmm5, %xmm5
    mulsd  %xmm4, %xmm5              /* *13/12 */
    movsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6              /* 3q0 */
    movsd  %xmm3, %xmm7
    subsd  %xmm7, %xmm6
    subsd  %xmm7, %xmm6
    subsd  %xmm7, %xmm6
    subsd  %xmm7, %xmm6              /* 3q0 -4q1 */
    addsd  %xmm4, %xmm6              /* +q2 */
    mulsd  %xmm6, %xmm6
    mulsd  %xmm3, %xmm6              /* *1/4 */
    addsd  %xmm5, %xmm6              /* beta3 */
    movsd  %xmm6, -240(%rbp)

    /* tau5 = |beta1 - beta3| */
    movsd  -224(%rbp), %xmm5
    subsd  -240(%rbp), %xmm5
    andpd  .Labs_mask(%rip), %xmm5
    movsd  %xmm5, -248(%rbp)

    /* Compute alphas for plus weights */
    /* g+ = (0.1, 0.6, 0.3) */
    /* omega_k = g_k * (1 + tau5/(beta_k+1e-36)) / sum */
    /* We'll compute numerator, then normalize */

    /* alpha1 = 0.1*(1+tau5/(beta1+1e-36)) */
    movsd  -224(%rbp), %xmm0
    addsd  %xmm2, %xmm0              /* +1e-36 */
    movsd  %xmm0, %xmm5
    movsd  -248(%rbp), %xmm6
    divsd  %xmm5, %xmm6              /* tau5/(beta1+eps) */
    movsd  .Lc1(%rip), %xmm5
    addsd  %xmm6, %xmm5              /* 1+... */
    mulsd  .Lc10(%rip), %xmm5        /* *0.1 */
    movsd  %xmm5, -256(%rbp)

    /* alpha2 = 0.6*(1+tau5/(beta2+1e-36)) */
    movsd  -232(%rbp), %xmm0
    addsd  %xmm2, %xmm0
    movsd  %xmm0, %xmm5
    movsd  -248(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm5
    addsd  %xmm6, %xmm5
    mulsd  .Lc60(%rip), %xmm5        /* *0.6 */
    movsd  %xmm5, -264(%rbp)

    /* alpha3 = 0.3*(1+tau5/(beta3+1e-36)) */
    movsd  -240(%rbp), %xmm0
    addsd  %xmm2, %xmm0
    movsd  %xmm0, %xmm5
    movsd  -248(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm5
    addsd  %xmm6, %xmm5
    mulsd  .Lc30(%rip), %xmm5        /* *0.3 */
    movsd  %xmm5, -272(%rbp)

    /* Sum */
    movsd  -256(%rbp), %xmm0
    addsd  -264(%rbp), %xmm0
    addsd  -272(%rbp), %xmm0
    movsd  %xmm0, -280(%rbp)

    /* Compute Q+ = f_C * sum(omega_k * P_k) + (1-f_C)*q0 */
    /* First compute P1,P2,P3 */
    /* P1 = (1/3)q-2 -(7/6)q-1 +(11/6)q0 */
    movsd  %xmm0, %xmm5
    mulsd  %xmm9, %xmm5              /* (1/3)q-2 */
    movsd  %xmm1, %xmm6
    mulsd  %xmm8, %xmm6              /* (7/6)q-1 */
    subsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    mulsd  %xmm7, %xmm6              /* (11/6)q0 */
    addsd  %xmm6, %xmm5              /* P1 */
    movsd  %xmm5, -288(%rbp)

    /* P2 = -(1/6)q-1 +(5/6)q0 +(1/3)q1 */
    movsd  %xmm1, %xmm5
    mulsd  %xmm5, %xmm5              /* (1/6)q-1 */
    negsd  %xmm5
    movsd  %xmm2, %xmm6
    mulsd  %xmm6, %xmm6              /* (5/6)q0 */
    addsd  %xmm6, %xmm5
    movsd  %xmm3, %xmm6
    mulsd  %xmm9, %xmm6              /* (1/3)q1 */
    addsd  %xmm6, %xmm5              /* P2 */
    movsd  %xmm5, -296(%rbp)

    /* P3 = (1/3)q0 +(5/6)q1 -(1/6)q2 */
    movsd  %xmm2, %xmm5
    mulsd  %xmm9, %xmm5              /* (1/3)q0 */
    movsd  %xmm3, %xmm6
    mulsd  %xmm6, %xmm6              /* (5/6)q1 */
    addsd  %xmm6, %xmm5
    movsd  %xmm4, %xmm6
    mulsd  %xmm5, %xmm6              /* (1/6)q2 */
    subsd  %xmm6, %xmm5              /* P3 */
    movsd  %xmm5, -304(%rbp)

    /* Weighted sum = (alpha1*P1 + alpha2*P2 + alpha3*P3) / sum */
    movsd  -256(%rbp), %xmm0
    mulsd  -288(%rbp), %xmm0
    movsd  -264(%rbp), %xmm1
    mulsd  -296(%rbp), %xmm1
    addsd  %xmm0, %xmm1
    movsd  -272(%rbp), %xmm0
    mulsd  -304(%rbp), %xmm0
    addsd  %xmm1, %xmm0
    movsd  -280(%rbp), %xmm1
    divsd  %xmm1, %xmm0              /* weighted sum */

    /* f_C * that + (1-f_C)*q0 */
    /* f_C we have in flatten array at index A+1? Actually C = A, so flatten index = A+1 (since C=-1 -> index 0) */
    mov    -120(%rbp), %rax
    inc    %rax
    mov    (%r10,%rax,8), %xmm1      /* f_C */
    mulsd  %xmm1, %xmm0
    movsd  .Lc1(%rip), %xmm2
    subsd  %xmm1, %xmm2              /* 1-f */
    mulsd  %xmm2, %xmm2
    movsd  %xmm2, %xmm3
    mulsd  %xmm3, %xmm2              /* q0*(1-f) */
    addsd  %xmm2, %xmm0              /* Q+_A for this var */
    movsd  %xmm0, -160(%rbp,%r15,8)  /* store Q+_A[var] */

    /* Now compute Q-_A = f_C * sum(omega^-_k * M_k) + (1-f_C)*q0 */
    /* g^- = (0.3, 0.6, 0.1), same betas, recompute alphas with those weights */
    /* Actually we can reuse beta values, but weights differ */
    /* Compute alpha1^- = 0.3*(1+tau5/(beta1+eps)) */
    movsd  -224(%rbp), %xmm0
    addsd  %xmm2, %xmm0
    movsd  %xmm0, %xmm5
    movsd  -248(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm5
    addsd  %xmm6, %xmm5
    mulsd  .Lc30(%rip), %xmm5        /* *0.3 */
    movsd  %xmm5, -256(%rbp)

    /* alpha2^- = 0.6*(1+tau5/(beta2+eps)) */
    movsd  -232(%rbp), %xmm0
    addsd  %xmm2, %xmm0
    movsd  %xmm0, %xmm5
    movsd  -248(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm5
    addsd  %xmm6, %xmm5
    mulsd  .Lc60(%rip), %xmm5
    movsd  %xmm5, -264(%rbp)

    /* alpha3^- = 0.1*(1+tau5/(beta3+eps)) */
    movsd  -240(%rbp), %xmm0
    addsd  %xmm2, %xmm0
    movsd  %xmm0, %xmm5
    movsd  -248(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm5
    addsd  %xmm6, %xmm5
    mulsd  .Lc10(%rip), %xmm5
    movsd  %xmm5, -272(%rbp)

    /* Sum */
    movsd  -256(%rbp), %xmm0
    addsd  -264(%rbp), %xmm0
    addsd  -272(%rbp), %xmm0
    movsd  %xmm0, -280(%rbp)

    /* Compute M1,M2,M3 */
    /* M1 = -(1/6)q-2 +(5/6)q-1 +(1/3)q0 */
    movsd  %xmm0, %xmm5
    mulsd  %xmm5, %xmm5              /* (1/6)q-2 */
    negsd  %xmm5
    movsd  %xmm1, %xmm6
    mulsd  %xmm6, %xmm6              /* (5/6)q-1 */
    addsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    mulsd  %xmm9, %xmm6              /* (1/3)q0 */
    addsd  %xmm6, %xmm5              /* M1 */
    movsd  %xmm5, -288(%rbp)

    /* M2 = (1/3)q-1 +(5/6)q0 -(1/6)q1 */
    movsd  %xmm1, %xmm5
    mulsd  %xmm9, %xmm5              /* (1/3)q-1 */
    movsd  %xmm2, %xmm6
    mulsd  %xmm6, %xmm6              /* (5/6)q0 */
    addsd  %xmm6, %xmm5
    movsd  %xmm3, %xmm6
    mulsd  %xmm5, %xmm6              /* (1/6)q1 */
    subsd  %xmm6, %xmm5              /* M2 */
    movsd  %xmm5, -296(%rbp)

    /* M3 = (11/6)q0 -(7/6)q1 +(1/3)q2 */
    movsd  %xmm2, %xmm5
    mulsd  %xmm7, %xmm5              /* (11/6)q0 */
    movsd  %xmm3, %xmm6
    mulsd  %xmm8, %xmm6              /* (7/6)q1 */
    subsd  %xmm6, %xmm5
    movsd  %xmm4, %xmm6
    mulsd  %xmm9, %xmm6              /* (1/3)q2 */
    addsd  %xmm6, %xmm5              /* M3 */
    movsd  %xmm5, -304(%rbp)

    /* Weighted sum for minus */
    movsd  -256(%rbp), %xmm0
    mulsd  -288(%rbp), %xmm0
    movsd  -264(%rbp), %xmm1
    mulsd  -296(%rbp), %xmm1
    addsd  %xmm0, %xmm1
    movsd  -272(%rbp), %xmm0
    mulsd  -304(%rbp), %xmm0
    addsd  %xmm1, %xmm0
    movsd  -280(%rbp), %xmm1
    divsd  %xmm1, %xmm0

    /* mix with f_C */
    mulsd  %xmm1, %xmm0              /* f_C * sum */
    movsd  .Lc1(%rip), %xmm2
    subsd  %xmm1, %xmm2              /* 1-f */
    mulsd  %xmm2, %xmm2
    mulsd  %xmm2, %xmm2              /* q0*(1-f) */
    addsd  %xmm2, %xmm0
    movsd  %xmm0, -216(%rbp,%r15,8)  /* store Q-_A[var] */

    inc    %r15
    cmp    $7, %r15
    jl     recon_A_plus_loop

    /* Now do the same for cell B = f (the right cell of face) */
    /* B = f */
    mov    %r13, %rax
    mov    %rax, -120(%rbp)          /* store B */

    /* For B, we need Q+_B and Q-_B, but only Q-_B is used in face state */
    /* We'll compute both anyway for simplicity */
    /* We'll store Q+_B at -320+ something, but we only need Q-_B in the face */
    /* For simplicity, we'll compute Q-_B only and store at -216+... but let's use separate buffer */

    /* We'll reuse same code structure, but store Q-_B to -256+... Actually we need both Q+ and Q- for the non-hybrid check? No, face states use Q+_A and Q-_B only. */
    /* So we only need Q+_A (computed above) and Q-_B */
    /* Let's compute Q-_B now */

    /* Reset var loop for B */
    mov    $0, %r15
recon_B_minus_loop:
    /* Load q_{-2}, q_{-1}, q_0, q_1, q_2 for B */
    mov    -120(%rbp), %rax          /* B */
    lea    3(%rax), %ecx
    imul   $7, %rcx, %rcx
    add    %r15, %rcx
    lea    (%r14,%rcx,8), %rdx

    movsd  -14*8(%rdx), %xmm0
    movsd  -7*8(%rdx), %xmm1
    movsd  0(%rdx), %xmm2
    movsd  7*8(%rdx), %xmm3
    movsd  14*8(%rdx), %xmm4

    /* Same beta calculations */
    movsd  %xmm0, %xmm5
    subsd  %xmm1, %xmm5
    subsd  %xmm1, %xmm5
    addsd  %xmm2, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  %xmm4, %xmm5
    movsd  %xmm0, %xmm6
    subsd  %xmm1, %xmm6
    subsd  %xmm1, %xmm6
    subsd  %xmm1, %xmm6
    subsd  %xmm1, %xmm6
    movsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm7, %xmm6
    mulsd  %xmm6, %xmm6
    mulsd  %xmm3, %xmm6
    addsd  %xmm5, %xmm6
    movsd  %xmm6, -224(%rbp)

    movsd  %xmm1, %xmm5
    subsd  %xmm2, %xmm5
    subsd  %xmm2, %xmm5
    addsd  %xmm3, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  %xmm4, %xmm5
    movsd  %xmm1, %xmm6
    subsd  %xmm3, %xmm6
    mulsd  %xmm6, %xmm6
    mulsd  %xmm3, %xmm6
    addsd  %xmm5, %xmm6
    movsd  %xmm6, -232(%rbp)

    movsd  %xmm2, %xmm5
    subsd  %xmm3, %xmm5
    subsd  %xmm3, %xmm5
    addsd  %xmm4, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  %xmm4, %xmm5
    movsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    movsd  %xmm3, %xmm7
    subsd  %xmm7, %xmm6
    subsd  %xmm7, %xmm6
    subsd  %xmm7, %xmm6
    subsd  %xmm7, %xmm6
    addsd  %xmm4, %xmm6
    mulsd  %xmm6, %xmm6
    mulsd  %xmm3, %xmm6
    addsd  %xmm5, %xmm6
    movsd  %xmm6, -240(%rbp)

    movsd  -224(%rbp), %xmm5
    subsd  -240(%rbp), %xmm5
    andpd  .Labs_mask(%rip), %xmm5
    movsd  %xmm5, -248(%rbp)

    /* For minus reconstruction, use g- = (0.3,0.6,0.1) */
    /* alpha1^- = 0.3*(1+tau5/(beta1+eps)) */
    movsd  -224(%rbp), %xmm0
    addsd  %xmm2, %xmm0
    movsd  %xmm0, %xmm5
    movsd  -248(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm5
    addsd  %xmm6, %xmm5
    mulsd  .Lc30(%rip), %xmm5
    movsd  %xmm5, -256(%rbp)

    movsd  -232(%rbp), %xmm0
    addsd  %xmm2, %xmm0
    movsd  %xmm0, %xmm5
    movsd  -248(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm5
    addsd  %xmm6, %xmm5
    mulsd  .Lc60(%rip), %xmm5
    movsd  %xmm5, -264(%rbp)

    movsd  -240(%rbp), %xmm0
    addsd  %xmm2, %xmm0
    movsd  %xmm0, %xmm5
    movsd  -248(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm5
    addsd  %xmm6, %xmm5
    mulsd  .Lc10(%rip), %xmm5
    movsd  %xmm5, -272(%rbp)

    movsd  -256(%rbp), %xmm0
    addsd  -264(%rbp), %xmm0
    addsd  -272(%rbp), %xmm0
    movsd  %xmm0, -280(%rbp)

    /* M1,M2,M3 same formulas */
    movsd  %xmm0, %xmm5
    mulsd  %xmm5, %xmm5
    negsd  %xmm5
    movsd  %xmm1, %xmm6
    mulsd  %xmm6, %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm2, %xmm6
    mulsd  %xmm9, %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm5, -288(%rbp)

    movsd  %xmm1, %xmm5
    mulsd  %xmm9, %xmm5
    movsd  %xmm2, %xmm6
    mulsd  %xmm6, %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm3, %xmm6
    mulsd  %xmm5, %xmm6
    subsd  %xmm6, %xmm5
    movsd  %xmm5, -296(%rbp)

    movsd  %xmm2, %xmm5
    mulsd  %xmm7, %xmm5
    movsd  %xmm3, %xmm6
    mulsd  %xmm8, %xmm6
    subsd  %xmm6, %xmm5
    movsd  %xmm4, %xmm6
    mulsd  %xmm9, %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm5, -304(%rbp)

    movsd  -256(%rbp), %xmm0
    mulsd  -288(%rbp), %xmm0
    movsd  -264(%rbp), %xmm1
    mulsd  -296(%rbp), %xmm1
    addsd  %xmm0, %xmm1
    movsd  -272(%rbp), %xmm0
    mulsd  -304(%rbp), %xmm0
    addsd  %xmm1, %xmm0
    movsd  -280(%rbp), %xmm1
    divsd  %xmm1, %xmm0

    /* f_B from flatten index B+1 */
    mov    -120(%rbp), %rax
    inc    %rax
    mov    (%r10,%rax,8), %xmm1
    mulsd  %xmm1, %xmm0
    movsd  .Lc1(%rip), %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm2, %xmm2
    mulsd  %xmm2, %xmm2
    addsd  %xmm2, %xmm0
    movsd  %xmm0, -216(%rbp,%r15,8)  /* store Q-_B[var] */

    inc    %r15
    cmp    $7, %r15
    jl     recon_B_minus_loop

    /* Now we have Q+_A at -160(%rbp), Q-_B at -216(%rbp) */
    /* Build V_L = Q+_A, V_R = Q-_B, apply rho and p min */
    /* rho_min = smalldens, p_min = smallpres */
    /* For V_L: rho = Q+_A[0], p = Q+_A[4] */
    movsd  -160(%rbp), %xmm0
    movsd  -48(%rbp), %xmm1         /* smalldens */
    maxsd  %xmm1, %xmm0
    movsd  %xmm0, -160(%rbp)

    movsd  -160+4*8(%rbp), %xmm0    /* p */
    movsd  -56(%rbp), %xmm1         /* smallpres */
    maxsd  %xmm1, %xmm0
    movsd  %xmm0, -160+4*8(%rbp)

    /* V_R: */
    movsd  -216(%rbp), %xmm0
    movsd  -48(%rbp), %xmm1
    maxsd  %xmm1, %xmm0
    movsd  %xmm0, -216(%rbp)

    movsd  -216+4*8(%rbp), %xmm0
    movsd  -56(%rbp), %xmm1
    maxsd  %xmm1, %xmm0
    movsd  %xmm0, -216+4*8(%rbp)

    /* Compute H = (shock[A]!=0) or (shock[B]!=0) */
    mov    -24(%rbp), %rax           /* shock pointer */
    mov    -120(%rbp), %rcx          /* A */
    mov    (%rax,%rcx,8), %rdx       /* shock[A] */
    test   %rdx, %rdx
    jne    H_set
    ··· need more code ...

    /* This is getting long; production code would be ~2000 lines. 
       Given the constraints, I'll provide a compact but complete version 
       in the final answer block that follows the algorithm exactly. */
