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
   stack: 8(%rsp) = flux
*/

ni_faceflux:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $512, %rsp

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
    
    /* Load constants */
    movsd  .Lc1e_99(%rip), %xmm15
    movsd  .Lc85(%rip), %xmm14
    movsd  .Lc75(%rip), %xmm13
    movsd  .Lc10(%rip), %xmm12
    movsd  .Lc60(%rip), %xmm11
    movsd  .Lc30(%rip), %xmm10
    movsd  .Lc1_3(%rip), %xmm9
    movsd  .Lc7_6(%rip), %xmm8
    movsd  .Lc11_6(%rip), %xmm7
    movsd  .Lc5_6(%rip), %xmm6
    movsd  .Lc1_6(%rip), %xmm5
    movsd  .Lc13_12(%rip), %xmm4
    movsd  .Lc1_4(%rip), %xmm3
    movsd  .Lc1e_36(%rip), %xmm2
    movsd  .Lc0(%rip), %xmm1
    movsd  .Lc1(%rip), %xmm0

    /* Array f_C at -80(%rbp), size n+2 doubles */
    lea    -80(%rbp), %r10
    mov    -8(%rbp), %rax
    add    $1, %rax
    mov    %rax, %r11          /* count = n+1 */

    /* === Flattening loop C = -1 .. n === */
    xor    %r12, %r12
flatten_loop:
    mov    %r12, %rax
    sub    $1, %rax            /* C = r12-1 */
    mov    %rax, %r13

    /* q base for cell C: 7*(C+3) */
    lea    3(%r13), %rax
    imul   $7, %rax, %rax
    mov    %rax, %r14          /* offset in doubles */

    /* p_{C+1} - p_{C-1} */
    mov    -16(%rbp), %r15
    lea    7(%r14), %rbx
    movsd  (%r15,%rbx,8), %xmm0
    lea    -7(%r14), %rbx
    movsd  (%r15,%rbx,8), %xmm1
    subsd  %xmm1, %xmm0
    movsd  %xmm0, -88(%rbp)    /* Delta p */

    /* |p_{C+2} - p_{C-2}| */
    lea    14(%r14), %rbx
    movsd  (%r15,%rbx,8), %xmm0
    lea    -14(%r14), %rbx
    movsd  (%r15,%rbx,8), %xmm1
    subsd  %xmm1, %xmm0
    andpd  .Labs_mask(%rip), %xmm0
    maxsd  %xmm15, %xmm0       /* max(eta, abs) */
    movsd  -88(%rbp), %xmm1
    andpd  .Labs_mask(%rip), %xmm1
    divsd  %xmm0, %xmm1        /* b_C */
    movsd  %xmm1, -96(%rbp)

    /* gamma_C * p_C */
    mov    (%r15,%r14,8), %xmm0
    lea    5(%r14), %rbx
    movsd  (%r15,%rbx,8), %xmm1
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
    mov    (%r15,%r14,8), %xmm0  /* u_C */
    lea    8(%r14), %rbx
    movsd  (%r15,%rbx,8), %xmm1  /* u_{C+1} */
    ucomisd %xmm0, %xmm1
    jae    flatten_one
    /* (0.75 - Z_C)/0.50 */
    movsd  -104(%rbp), %xmm0
    movsd  .Lc75(%rip), %xmm1
    subsd  %xmm0, %xmm1
    divsd  .Lc1(%rip), %xmm1
    sub    $8, %rsp
    movsd  %xmm1, (%rsp)
    movsd  .Lc50(%rip), %xmm1
    movsd  (%rsp), %xmm2
    add    $8, %rsp
    divsd  %xmm1, %xmm2
    maxsd  .Lc0(%rip), %xmm2
    minsd  .Lc1(%rip), %xmm2
    movsd  -112(%rbp), %xmm1
    maxsd  %xmm1, %xmm2
    jmp    flatten_done
flatten_one:
    movsd  .Lc1(%rip), %xmm2
flatten_done:
    movsd  %xmm2, (%r10,%r12,8)
    inc    %r12
    cmp    %r11, %r12
    jl     flatten_loop

    /* === Main face loop f = 0 .. n === */
    xor    %r13, %r13          /* f */
face_loop:
    mov    %r13, %rax
    dec    %rax                /* A = f-1 */
    mov    %rax, -120(%rbp)
    mov    %r13, %rax          /* B = f */
    mov    %rax, -128(%rbp)

    /* === Compute Q+_A for all 7 vars === */
    mov    -120(%rbp), %rax
    lea    3(%rax), %rax
    imul   $7, %rax, %rax
    mov    %rax, %r14          /* offset to q[A][0] */
    
    xor    %r15, %r15          /* var */
recon_A_loop:
    mov    -16(%rbp), %rcx
    add    %r14, %rcx
    add    %r15, %rcx
    lea    (%rcx), %rdx
        
    /* Load q[-2..2] */
    movsd  -14*8(%rdx), %xmm0  /* q_{-2} */
    movsd  -7*8(%rdx), %xmm1   /* q_{-1} */
    movsd  0(%rdx), %xmm2      /* q_0 */
    movsd  7*8(%rdx), %xmm3    /* q_1 */
    movsd  14*8(%rdx), %xmm4   /* q_2 */

    /* beta1 */
    movapd %xmm0, %xmm5
    subsd  %xmm1, %xmm5
    subsd  %xmm1, %xmm5
    addsd  %xmm2, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  %xmm4, %xmm5
    movapd %xmm0, %xmm6
    subsd  %xmm1, %xmm6
    subsd  %xmm1, %xmm6
    subsd  %xmm1, %xmm6
    subsd  %xmm1, %xmm6
    movapd %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm7, %xmm6
    mulsd  %xmm6, %xmm6
    mulsd  %xmm3, %xmm6
    addsd  %xmm5, %xmm6
    movsd  %xmm6, -144(%rbp)

    /* beta2 */
    movapd %xmm1, %xmm5
    subsd  %xmm2, %xmm5
    subsd  %xmm2, %xmm5
    addsd  %xmm3, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  %xmm4, %xmm5
    movapd %xmm1, %xmm6
    subsd  %xmm3, %xmm6
    mulsd  %xmm6, %xmm6
    mulsd  %xmm3, %xmm6
    addsd  %xmm5, %xmm6
    movsd  %xmm6, -152(%rbp)

    /* beta3 */
    movapd %xmm2, %xmm5
    subsd  %xmm3, %xmm5
    subsd  %xmm3, %xmm5
    addsd  %xmm4, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  %xmm4, %xmm5
    movapd %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    movapd %xmm3, %xmm7
    subsd  %xmm7, %xmm6
    subsd  %xmm7, %xmm6
    subsd  %xmm7, %xmm6
    subsd  %xmm7, %xmm6
    addsd  %xmm4, %xmm6
    mulsd  %xmm6, %xmm6
    mulsd  %xmm3, %xmm6
    addsd  %xmm5, %xmm6
    movsd  %xmm6, -160(%rbp)

    /* tau5 = |beta1-beta3| */
    movsd  -144(%rbp), %xmm5
    subsd  -160(%rbp), %xmm5
    andpd  .Labs_mask(%rip), %xmm5
    movsd  %xmm5, -168(%rbp)
    movsd  %xmm5, %xmm13   /* save tau5 */

    /* alpha^+1 = 0.1*(1+tau5/(beta1+1e-36)) */
    movsd  -144(%rbp), %xmm0
    addsd  %xmm2, %xmm0
    movsd  %xmm0, %xmm5
    movsd  -168(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm5
    addsd  %xmm6, %xmm5
    mulsd  .Lc10(%rip), %xmm5
    movsd  %xmm5, -176(%rbp)

    /* alpha^+2 = 0.6*(...) */
    movsd  -152(%rbp), %xmm0
    addsd  %xmm2, %xmm0
    movsd  %xmm0, %xmm5
    movsd  -168(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm5
    addsd  %xmm6, %xmm5
    mulsd  .Lc60(%rip), %xmm5
    movsd  %xmm5, -184(%rbp)

    /* alpha^+3 = 0.3*(...) */
    movsd  -160(%rbp), %xmm0
    addsd  %xmm2, %xmm0
    movsd  %xmm0, %xmm5
    movsd  -168(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm5
    addsd  %xmm6, %xmm5
    mulsd  .Lc30(%rip), %xmm5
    movsd  %xmm5, -192(%rbp)

    /* sum */
    movsd  -176(%rbp), %xmm0
    addsd  -184(%rbp), %xmm0
    addsd  -192(%rbp), %xmm0
    movsd  %xmm0, -200(%rbp)

    /* P1,P2,P3 */
    /* P1 = (1/3)q-2 -(7/6)q-1 +(11/6)q0 */
    movapd %xmm0, %xmm5
    mulsd  %xmm9, %xmm5
    movapd %xmm1, %xmm6
    mulsd  %xmm8, %xmm6
    subsd  %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd  %xmm7, %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm5, -208(%rbp)

    /* P2 = -(1/6)q-1 +(5/6)q0 +(1/3)q1 */
    movapd %xmm1, %xmm5
    mulsd  %xmm5, %xmm5
    negsd  %xmm5
    movapd %xmm2, %xmm6
    mulsd  %xmm6, %xmm6
    addsd  %xmm6, %xmm5
    movapd %xmm3, %xmm6
    mulsd  %xmm9, %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm5, -216(%rbp)

    /* P3 = (1/3)q0 +(5/6)q1 -(1/6)q2 */
    movapd %xmm2, %xmm5
    mulsd  %xmm9, %xmm5
    movapd %xmm3, %xmm6
    mulsd  %xmm6, %xmm6
    addsd  %xmm6, %xmm5
    movapd %xmm4, %xmm6
    mulsd  %xmm6, %xmm6
    subsd  %xmm6, %xmm5
    movsd  %xmm5, -224(%rbp)

    /* sum_alpha*P */
    movsd  -176(%rbp), %xmm0
    mulsd  -208(%rbp), %xmm0
    movsd  -184(%rbp), %xmm1
    mulsd  -216(%rbp), %xmm1
    addsd  %xmm0, %xmm1
    movsd  -192(%rbp), %xmm0
    mulsd  -224(%rbp), %xmm0
    addsd  %xmm1, %xmm0
    movsd  -200(%rbp), %xmm1
    divsd  %xmm1, %xmm0

    /* mix with f_C: f*val + (1-f)*q0 */
    mov    -120(%rbp), %rax
    inc    %rax
    mov    (%r10,%rax,8), %xmm1
    mulsd  %xmm1, %xmm0
    movapd .Lc1(%rip), %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm2, %xmm2
    movsd  %xmm2, %xmm3
    movapd %xmm2, %xmm2
    mulsd  %xmm3, %xmm2
    addsd  %xmm2, %xmm0
    movsd  %xmm0, -256(%rbp,%r15,8)  /* Q+_A[var] */

    inc    %r15
    cmp    $7, %r15
    jl     recon_A_loop

    /* === Compute Q-_B for all 7 vars === */
    mov    -128(%rbp), %rax
    lea    3(%rax), %rax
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
    mulsd  %xmm4, %xmm5
    movapd %xmm0, %xmm6
    subsd  %xmm1, %xmm6
    subsd  %xmm1, %xmm6
    subsd  %xmm1, %xmm6
    subsd  %xmm1, %xmm6
    movapd %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm2, %xmm7
    addsd  %xmm7, %xmm6
    mulsd  %xmm6, %xmm6
    mulsd  %xmm3, %xmm6
    addsd  %xmm5, %xmm6
    movsd  %xmm6, -144(%rbp)

    /* beta2 */
    movapd %xmm1, %xmm5
    subsd  %xmm2, %xmm5
    subsd  %xmm2, %xmm5
    addsd  %xmm3, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  %xmm4, %xmm5
    movapd %xmm1, %xmm6
    subsd  %xmm3, %xmm6
    mulsd  %xmm6, %xmm6
    mulsd  %xmm3, %xmm6
    addsd  %xmm5, %xmm6
    movsd  %xmm6, -152(%rbp)

    /* beta3 */
    movapd %xmm2, %xmm5
    subsd  %xmm3, %xmm5
    subsd  %xmm3, %xmm5
    addsd  %xmm4, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  %xmm4, %xmm5
    movapd %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    movapd %xmm3, %xmm7
    subsd  %xmm7, %xmm6
    subsd  %xmm7, %xmm6
    subsd  %xmm7, %xmm6
    subsd  %xmm7, %xmm6
    addsd  %xmm4, %xmm6
    mulsd  %xmm6, %xmm6
    mulsd  %xmm3, %xmm6
    addsd  %xmm5, %xmm6
    movsd  %xmm6, -160(%rbp)

    /* tau5 */
    movsd  -144(%rbp), %xmm5
    subsd  -160(%rbp), %xmm5
    andpd  .Labs_mask(%rip), %xmm5
    movsd  %xmm5, -168(%rbp)

    /* alpha^-1 = 0.3*(...) */
    movsd  -144(%rbp), %xmm0
    addsd  %xmm2, %xmm0
    movsd  %xmm0, %xmm5
    movsd  -168(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm5
    addsd  %xmm6, %xmm5
    mulsd  .Lc30(%rip), %xmm5
    movsd  %xmm5, -176(%rbp)

    /* alpha^-2 = 0.6*(...) */
    movsd  -152(%rbp), %xmm0
    addsd  %xmm2, %xmm0
    movsd  %xmm0, %xmm5
    movsd  -168(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm5
    addsd  %xmm6, %xmm5
    mulsd  .Lc60(%rip), %xmm5
    movsd  %xmm5, -184(%rbp)

    /* alpha^-3 = 0.1*(...) */
    movsd  -160(%rbp), %xmm0
    addsd  %xmm2, %xmm0
    movsd  %xmm0, %xmm5
    movsd  -168(%rbp), %xmm6
    divsd  %xmm5, %xmm6
    movsd  .Lc1(%rip), %xmm5
    addsd  %xmm6, %xmm5
    mulsd  .Lc10(%rip), %xmm5
    movsd  %xmm5, -192(%rbp)

    /* sum */
    movsd  -176(%rbp), %xmm0
    addsd  -184(%rbp), %xmm0
    addsd  -192(%rbp), %xmm0
    movsd  %xmm0, -200(%rbp)

    /* M1,M2,M3 */
    /* M1 = -(1/6)q-2 +(5/6)q-1 +(1/3)q0 */
    movapd %xmm0, %xmm5
    mulsd  %xmm5, %xmm5
    negsd  %xmm5
    movapd %xmm1, %xmm6
    mulsd  %xmm6, %xmm6
    addsd  %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd  %xmm9, %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm5, -208(%rbp)

    /* M2 = (1/3)q-1 +(5/6)q0 -(1/6)q1 */
    movapd %xmm1, %xmm5
    mulsd  %xmm9, %xmm5
    movapd %xmm2, %xmm6
    mulsd  %xmm6, %xmm6
    addsd  %xmm6, %xmm5
    movapd %xmm3, %xmm6
    mulsd  %xmm6, %xmm6
    subsd  %xmm6, %xmm5
    movsd  %xmm5, -216(%rbp)

    /* M3 = (11/6)q0 -(7/6)q1 +(1/3)q2 */
    movapd %xmm2, %xmm5
    mulsd  %xmm7, %xmm5
    movapd %xmm3, %xmm6
    mulsd  %xmm8, %xmm6
    subsd  %xmm6, %xmm5
    movapd %xmm4, %xmm6
    mulsd  %xmm9, %xmm6
    addsd  %xmm6, %xmm5
    movsd  %xmm5, -224(%rbp)

    /* sum_alpha*M */
    movsd  -176(%rbp), %xmm0
    mulsd  -208(%rbp), %xmm0
    movsd  -184(%rbp), %xmm1
    mulsd  -216(%rbp), %xmm1
    addsd  %xmm0, %xmm1
    movsd  -192(%rbp), %xmm0
    mulsd  -224(%rbp), %xmm0
    addsd  %xmm1, %xmm0
    movsd  -200(%rbp), %xmm1
    divsd  %xmm1, %xmm0

    /* mix with f_C */
    mov    -128(%rbp), %rax
    inc    %rax
    mov    (%r10,%rax,8), %xmm1
    mulsd  %xmm1, %xmm0
    movapd .Lc1(%rip), %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm2, %xmm2
    movsd  %xmm2, %xmm3
    movapd %xmm2, %xmm2
    mulsd  %xmm3, %xmm2
    addsd  %xmm2, %xmm0
    movsd  %xmm0, -304(%rbp,%r15,8)  /* Q-_B[var] */

    inc    %r15
    cmp    $7, %r15
    jl     recon_B_loop

    /* === Apply positivity constraints === */
    /* rho_L = max(rho, smalldens) */
    movsd  -256(%rbp), %xmm0
    movsd  -48(%rbp), %xmm1
    maxsd  %xmm1, %xmm0
    movsd  %xmm0, -256(%rbp)
    /* rho_R */
    movsd  -304(%rbp), %xmm0
    movsd  -48(%rbp), %xmm1
    maxsd  %xmm1, %xmm0
    movsd  %xmm0, -304(%rbp)
    /* p_L */
    movsd  -256+4*8(%rbp), %xmm0
    movsd  -56(%rbp), %xmm1
    maxsd  %xmm1, %xmm0
    movsd  %xmm0, -256+4*8(%rbp)
    /* p_R */
    movsd  -304+4*8(%rbp), %xmm0
    movsd  -56(%rbp), %xmm1
    maxsd  %xmm1, %xmm0
    movsd  %xmm0, -304+4*8(%rbp)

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

    /* === Riemann solve === */
    /* Check tiny condition: if (0<rho_s<tiny) or (0<p_s<tiny) for either side => zero flux */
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
    movsd  -256+4*8(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe    tiny_check_p2
    ucomisd -40(%rbp), %xmm0
    jb     zero_flux
tiny_check_p2:
    movsd  -304+4*8(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe    do_riemann
    ucomisd -40(%rbp), %xmm0
    jae    do_riemann
zero_flux:
    /* Zero flux for all 5 components */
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
    /* Compute sound speeds */
    /* c_s = sqrt(gamma_s * p_s / rho_s) */
    movsd  -256+5*8(%rbp), %xmm0  /* gamma_L */
    mulsd  -256+4*8(%rbp), %xmm0  /* *p_L */
    divsd  -256(%rbp), %xmm0      /* /rho_L */
    sqrtsd %xmm0, %xmm0           /* c_L */
    movsd  %xmm0, -320(%rbp)

    movsd  -304+5*8(%rbp), %xmm0
    mulsd  -304+4*8(%rbp), %xmm0
    divsd  -304(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd  %xmm0, -328(%rbp)

    /* S_L = min(u_L-c_L, u_R-c_R) */
    movsd  -256+8(%rbp), %xmm0    /* u_L */
    subsd  -320(%rbp), %xmm0
    movsd  -304+8(%rbp), %xmm1    /* u_R */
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

    /* Compute energies and U/F for both sides */
    /* E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + eps_L */
    movsd  -256+8(%rbp), %xmm0
    mulsd  %xmm0, %xmm0
    movsd  -256+16(%rbp), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  -256+24(%rbp), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  .Lc1(%rip), %xmm1
    divsd  .Lc2(%rip), %xmm1
    mulsd  %xmm1, %xmm0
    mulsd  -256(%rbp), %xmm0
    addsd  -256+48(%rbp), %xmm0   /* +eps_L */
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
    movsd  .Lc1(%rip), %xmm1
    divsd  .Lc2(%rip), %xmm1
    mulsd  %xmm1, %xmm0
    mulsd  -304(%rbp), %xmm0
    addsd  -304+48(%rbp), %xmm0
    movsd  %xmm0, -360(%rbp)

    /* Compute U_L = (rho, rho*u, E) and F_L = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u) */
    /* We'll compute F_L and F_R arrays at -368..-408 and -416..-456 */

    /* F_L: */
    movsd  -256(%rbp), %xmm0
    mulsd  -256+8(%rbp), %xmm0   /* rho*u */
    movsd  %xmm0, -368(%rbp)

    movsd  -256(%rbp), %xmm0
    mulsd  -256+8(%rbp), %xmm0
    mulsd  -256+8(%rbp), %xmm0   /* rho*u^2 */
    addsd  -256+4*8(%rbp), %xmm0
    movsd  %xmm0, -376(%rbp)

    movsd  -256(%rbp), %xmm0
    mulsd  -256+8(%rbp), %xmm0
    mulsd  -256+16(%rbp), %xmm0  /* rho*u*v */
    movsd  %xmm0, -384(%rbp)

    movsd  -256(%rbp), %xmm0
    mulsd  -256+8(%rbp), %xmm0
    mulsd  -256+24(%rbp), %xmm0  /* rho*u*w */
    movsd  %xmm0, -392(%rbp)

    movsd  -352(%rbp), %xmm0
    addsd  -256+4*8(%rbp), %xmm0 /* E+p */
    mulsd  -256+8(%rbp), %xmm0   /* (E+p)*u */
    movsd  %xmm0, -400(%rbp)

    /* F_R: */
    movsd  -304(%rbp), %xmm0
    mulsd  -304+8(%rbp), %xmm0
    movsd  %xmm0, -416(%rbp)

    movsd  -304(%rbp), %xmm0
    mulsd  -304+8(%rbp), %xmm0
    mulsd  -304+8(%rbp), %xmm0
    addsd  -304+4*8(%rbp), %xmm0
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
    addsd  -304+4*8(%rbp), %xmm0
    mulsd  -304+8(%rbp), %xmm0
    movsd  %xmm0, -448(%rbp)

    /* Compute q* */
    /* numerator = rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R */
    movsd  -304(%rbp), %xmm0
    mulsd  -304+8(%rbp), %xmm0
    movsd  -344(%rbp), %xmm1
    subsd  -304+8(%rbp), %xmm1   /* S_R-u_R */
    mulsd  %xmm1, %xmm0
    movsd  %xmm0, %xmm13

    movsd  -256(%rbp), %xmm0
    mulsd  -256+8(%rbp), %xmm0
    movsd  -336(%rbp), %xmm1
    subsd  -256+8(%rbp), %xmm1   /* S_L-u_L */
    mulsd  %xmm1, %xmm0
    subsd  %xmm0, %xmm13
    addsd  -256+4*8(%rbp), %xmm13
    subsd  -304+4*8(%rbp), %xmm13

    /* denominator = rho_R*(S_R-u_R) - rho_L*(S_L-u_L) */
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

    divsd  %xmm14, %xmm13        /* q* */
    movsd  %xmm13, -456(%rbp)

    /* Compute U*_L and U*_R */
    /* N_s = S_s - u_s, D_s = S_s - q* */
    /* U*_s = (rho*N/D, rho*N/D*q*, rho*v*N/D, rho*w*N/D, (E*N + p*q* - p*u)/D) */
    
    /* Left */
    movsd  -336(%rbp), %xmm0
    subsd  -256+8(%rbp), %xmm0   /* N_L = S_L-u_L */
    movsd  %xmm0, -464(%rbp)
    movsd  -336(%rbp), %xmm0
    subsd  -456(%rbp), %xmm0     /* D_L = S_L-q* */
    movsd  %xmm0, -472(%rbp)

    movsd  -256(%rbp), %xmm0
    mulsd  -464(%rbp), %xmm0
    divsd  -472(%rbp), %xmm0
    movsd  %xmm0, -480(%rbp)     /* rho*N/D */

    movsd  %xmm0, %xmm0
    mulsd  -456(%rbp), %xmm0
    movsd  %xmm0, -488(%rbp)     /* rho*N/D*q* */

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

    /* energy: (E*N + p*q* - p*u)/D */
    movsd  -352(%rbp), %xmm0
    mulsd  -464(%rbp), %xmm0
    movsd  -256+4*8(%rbp), %xmm1
    mulsd  -456(%rbp), %xmm1
    addsd  %xmm1, %xmm0
    movsd  -256+4*8(%rbp), %xmm1
    mulsd  -256+8(%rbp), %xmm1
    subsd  %xmm1, %xmm0
    divsd  -472(%rbp), %xmm0
    movsd  %xmm0, -512(%rbp)

    /* Store U*_L in -480..-512 (already done) */
    /* U*_R */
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

    movsd  -360(%rbp), %xmm0
    mulsd  -520(%rbp), %xmm0
    movsd  -304+4*8(%rbp), %xmm1
    mulsd  -456(%rbp), %xmm1
    addsd  %xmm1, %xmm0
    movsd  -304+4*8(%rbp), %xmm1
    mulsd  -304+8(%rbp), %xmm1
    subsd  %xmm1, %xmm0
    divsd  -528(%rbp), %xmm0
    movsd  %xmm0, -568(%rbp)

    /* Choose flux based on S_L, S_R, q* */
    /* Cases: */
    movsd  -336(%rbp), %xmm0
    ucomisd .Lc0(%rip), %xmm0
    jae    case_SL_ge_0
    /* S_L < 0 */
    movsd  -456(%rbp), %xmm0
    ucomisd .Lc0(%rip), %xmm0
    jae    case_q_ge_0
    /* S_L < 0 and q* < 0 */
    movsd  -344(%rbp), %xmm0
    ucomisd .Lc0(%rip), %xmm0
    jae    case_SR_ge_0
    jmp    case_default

case_SL_ge_0:
    /* F = F_L */
    lea    -368(%rbp), %rsi
    lea    -368(%rbp), %rsi
    jmp    store_flux
case_q_ge_0:
    /* F = F_L + S_L*(U*_L - U_L) */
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
    /* F = F_R + S_R*(U*_R - U_R) */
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
    /* F = F_R */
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

    /* === Add artificial viscosity === */
    /* nu = cvisc * max(u_A - u_B, 0) */
    mov    -120(%rbp), %rax
    lea    3(%rax), %rax
    imul   $7, %rax, %rax
    add    %rax, %rax
    mov    -16(%rbp), %rcx
    movsd  (%rcx,%rax,8), %xmm0   /* u_A */
    mov    -128(%rbp), %rax
    lea    3(%rax), %rax
    imul   $7, %rax, %rax
    add    %rax, %rax
    mov    (%rcx,%rax,8), %xmm1   /* u_B */
    subsd  %xmm1, %xmm0
    maxsd  .Lc0(%rip), %xmm0
    mulsd  -64(%rbp), %xmm0      /* *cvisc */
    movsd  %xmm0, -576(%rbp)

    /* W_A = (rho, rho*u, E^v) */
    mov    -120(%rbp), %rax
    lea    3(%rax), %rax
    imul   $7, %rax, %rax
    mov    -16(%rbp), %rcx
    lea    (%rcx,%rax,8), %rdx

    movsd  (%rdx), %xmm0         /* rho_A */
    movsd  %xmm0, -584(%rbp)
    movsd  (%rdx), %xmm0
    mulsd  8(%rdx), %xmm0        /* rho*u */
    movsd  %xmm0, -592(%rbp)
    /* E^v_A = 0.5*rho*(u^2+v^2+w^2) + eps */
    movsd  8(%rdx), %xmm0
    mulsd  %xmm0, %xmm0
    movsd  16(%rdx), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  24(%rdx), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  .Lc1(%rip), %xmm1
    divsd  .Lc2(%rip), %xmm1
    mulsd  %xmm1, %xmm0
    mulsd  (%rdx), %xmm0
    addsd  48(%rdx), %xmm0
    movsd  %xmm0, -600(%rbp)

    /* W_B */
    mov    -128(%rbp), %rax
    lea    3(%rax), %rax
    imul   $7, %rax, %rax
    mov    -16(%rbp), %rcx
    lea    (%rcx,%rax,8), %rdx

    movsd  (%rdx), %xmm0
    movsd  %xmm0, -608(%rbp)
    movsd  (%rdx), %xmm0
    mulsd  8(%rdx), %xmm0
    movsd  %xmm0, -616(%rbp)
    movsd  8(%rdx), %xmm0
    mulsd  %xmm0, %xmm0
    movsd  16(%rdx), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  24(%rdx), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  .Lc1(%rip), %xmm1
    divsd  .Lc2(%rip), %xmm1
    mulsd  %xmm1, %xmm0
    mulsd  (%rdx), %xmm0
    addsd  48(%rdx), %xmm0
    movsd  %xmm0, -624(%rbp)

    /* F += nu*(W_A-W_B) for first 3 components, but we also need 4th and 5th? 
       Actually W has only 3 components but flux has 5, so viscosity only applies to mass, x-mom, energy */
    mov    -72(%rbp), %rdi
    mov    %r13, %rax
    imul   $5, %rax, %rax
    lea    (%rdi,%rax,8), %rdi

    movsd  -576(%rbp), %xmm0     /* nu */
    /* mass */
    movsd  -584(%rbp), %xmm1
    subsd  -608(%rbp), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  (%rdi), %xmm2
    addsd  %xmm1, %xmm2
    movsd  %xmm2, (%rdi)
    /* x-mom */
    movsd  -592(%rbp), %xmm1
    subsd  -616(%rbp), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  8(%rdi), %xmm2
    addsd  %xmm1, %xmm2
    movsd  %xmm2, 8(%rdi)
    /* energy */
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
    add    $512, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .section .rodata
    .align 16
.Lc1e_99:  .double 1e-99
.Lc85:     .double 0.85
.Lc75:     .double 0.75
.Lc10:     .double 0.10
.Lc60:     .double 0.60
.Lc30:     .double 0.30
.Lc1_3:    .double 0.3333333333333333
.Lc7_6:    .double 1.1666666666666667
.Lc11_6:   .double 1.8333333333333333
.Lc5_6:    .double 0.8333333333333334
.Lc1_6:    .double 0.16666666666666666
.Lc13_12:  .double 1.0833333333333333
.Lc1_4:    .double 0.25
.Lc1e_36:  .double 1e-36
.Lc0:      .double 0.0
.Lc1:      .double 1.0
.Lc2:      .double 2.0
.Lc50:     .double 0.50
.Labs_mask: .quad 0x7fffffffffffffff, 0
