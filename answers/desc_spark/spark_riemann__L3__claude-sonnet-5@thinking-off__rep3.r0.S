.globl spark_riemann
.section .rodata
.align 8
half_const: .double 0.5

.text

.equ RHO, 0
.equ UOF, 8
.equ VOF, 16
.equ WOF, 24
.equ POF, 32
.equ GOF, 40
.equ EIOF,48

/*
Stack layout (relative to rsp, after "sub $160,%rsp"):
  0   tiny
  8   SL
  16  SR
  24  csL
  32  csR
  40  EL
  48  ER
  56  qs
  64  ps
  72  diffL   (S_side - u_side)   generic
  80  diffR
  88  r
  96  rho_star
  104 scratch
  112 scratch2
  120 star_e  (Estar)
  128 cons_mass_side (rho of chosen side)   -- generic storage for chosen-side scalars
  136 cons_u_side
  144 cons_v_side
  152 cons_w_side
*/

spark_riemann:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    sub  $160, %rsp

    movq %rdi, %rbx        /* n */
    movq %rsi, %r12        /* qm */
    movq %rdx, %r13        /* qp */
    movq %rcx, %r14        /* shock */
    movq %r8,  %r15        /* hybrid */
    movsd %xmm0, 0(%rsp)   /* tiny */
    movq %r9,  %rbp        /* flux */

    xorq %rax, %rax        /* f = 0 */

.Lloop:
    cmpq %rbx, %rax
    jg .Ldone

    /* left ptr (qp cell f-1 => index f) = qp + 7*f */
    movq %rax, %rdx
    imulq $7, %rdx
    leaq (%r13,%rdx,8), %r8

    /* right ptr (qm cell f => index f+1) = qm + 7*(f+1) */
    movq %rax, %rcx
    incq %rcx
    imulq $7, %rcx
    leaq (%r12,%rcx,8), %r9

    /* flux ptr */
    movq %rax, %rdi
    imulq $5, %rdi
    leaq (%rbp,%rdi,8), %r10

    /* ---- degenerate check ---- */
    xorpd %xmm15, %xmm15

    movsd RHO(%r8), %xmm0
    comisd %xmm15, %xmm0
    jbe .Lchk2
    movsd 0(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jbe .Lchk2
    jmp .Lzero
.Lchk2:
    movsd POF(%r8), %xmm0
    comisd %xmm15, %xmm0
    jbe .Lchk3
    movsd 0(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jbe .Lchk3
    jmp .Lzero
.Lchk3:
    movsd RHO(%r9), %xmm0
    comisd %xmm15, %xmm0
    jbe .Lchk4
    movsd 0(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jbe .Lchk4
    jmp .Lzero
.Lchk4:
    movsd POF(%r9), %xmm0
    comisd %xmm15, %xmm0
    jbe .Lgo
    movsd 0(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jbe .Lgo
    jmp .Lzero

.Lgo:
    /* load states: keep in xmm1..6 (left) and xmm8..13 (right) throughout */
    movsd RHO(%r8), %xmm1    /* rhoL */
    movsd UOF(%r8), %xmm2    /* uL */
    movsd VOF(%r8), %xmm3    /* vL */
    movsd WOF(%r8), %xmm4    /* wL */
    movsd POF(%r8), %xmm5    /* pL */
    movsd GOF(%r8), %xmm6    /* gammaL */

    movsd RHO(%r9), %xmm8    /* rhoR */
    movsd UOF(%r9), %xmm9    /* uR */
    movsd VOF(%r9), %xmm10   /* vR */
    movsd WOF(%r9), %xmm11   /* wR */
    movsd POF(%r9), %xmm12   /* pR */
    movsd GOF(%r9), %xmm13   /* gammaR */

    /* csL */
    movsd %xmm6, %xmm0
    mulsd %xmm5, %xmm0
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 24(%rsp)

    /* csR */
    movsd %xmm13, %xmm0
    mulsd %xmm12, %xmm0
    divsd %xmm8, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 32(%rsp)

    /* SL = min(uL-csL, uR-csR) */
    movsd %xmm2, %xmm0
    subsd 24(%rsp), %xmm0
    movsd %xmm9, %xmm14
    subsd 32(%rsp), %xmm14
    minsd %xmm14, %xmm0
    movsd %xmm0, 8(%rsp)

    /* SR = max(uL+csL, uR+csR) */
    movsd %xmm2, %xmm0
    addsd 24(%rsp), %xmm0
    movsd %xmm9, %xmm14
    addsd 32(%rsp), %xmm14
    maxsd %xmm14, %xmm0
    movsd %xmm0, 16(%rsp)

    /* EL */
    movsd %xmm2, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm3, %xmm14
    mulsd %xmm3, %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm4, %xmm14
    mulsd %xmm4, %xmm14
    addsd %xmm14, %xmm0
    mulsd %xmm1, %xmm0
    mulsd half_const(%rip), %xmm0
    addsd EIOF(%r8), %xmm0
    movsd %xmm0, 40(%rsp)

    /* ER */
    movsd %xmm9, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm10, %xmm14
    mulsd %xmm10, %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm11, %xmm14
    mulsd %xmm11, %xmm14
    addsd %xmm14, %xmm0
    mulsd %xmm8, %xmm0
    mulsd half_const(%rip), %xmm0
    addsd EIOF(%r9), %xmm0
    movsd %xmm0, 48(%rsp)

    /* decide HLLE vs HLLC */
    xorq %r11, %r11
    cmpq $0, %r15
    je .Lhllc_entry
    movq (%r14,%rax,8), %rdx
    movq 8(%r14,%rax,8), %rcx
    orq %rcx, %rdx
    jz .Lhllc_entry
    movq $1, %r11

.Lhllc_entry:
    cmpq $1, %r11
    je .Lhlle

    /* ================= HLLC ================= */
    xorpd %xmm14, %xmm14
    movsd 8(%rsp), %xmm0      /* SL */
    comisd %xmm14, %xmm0
    jb .Lhllc_sl_neg

    /* SL >= 0 : left physical flux */
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 0(%r10)

    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm0, 8(%r10)

    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, 16(%r10)

    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, 24(%r10)

    movsd 40(%rsp), %xmm0
    addsd %xmm5, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 32(%r10)

    incq %rax
    jmp .Lloop

.Lhllc_sl_neg:
    /* compute qs, ps */
    movsd 16(%rsp), %xmm0
    subsd %xmm9, %xmm0
    movsd %xmm0, 80(%rsp)     /* diffR = SR-uR */

    movsd 8(%rsp), %xmm0
    subsd %xmm2, %xmm0
    movsd %xmm0, 72(%rsp)     /* diffL = SL-uL */

    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd 80(%rsp), %xmm0     /* rhoR*uR*diffR */
    movsd %xmm0, 104(%rsp)

    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd 72(%rsp), %xmm0     /* rhoL*uL*diffL */
    movsd 104(%rsp), %xmm14
    subsd %xmm0, %xmm14
    addsd %xmm5, %xmm14
    subsd %xmm12, %xmm14
    movsd %xmm14, 104(%rsp)   /* numerator */

    movsd %xmm8, %xmm0
    mulsd 80(%rsp), %xmm0     /* rhoR*diffR */
    movsd %xmm1, %xmm14
    mulsd 72(%rsp), %xmm14    /* rhoL*diffL */
    subsd %xmm14, %xmm0
    movsd %xmm0, 112(%rsp)    /* denom */

    movsd 104(%rsp), %xmm0
    divsd 112(%rsp), %xmm0
    movsd %xmm0, 56(%rsp)     /* qs */

    movsd %xmm1, %xmm0
    mulsd 72(%rsp), %xmm0     /* rhoL*diffL */
    movsd 56(%rsp), %xmm14
    subsd %xmm2, %xmm14       /* qs-uL */
    mulsd %xmm14, %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm0, 64(%rsp)     /* ps */

    xorpd %xmm14, %xmm14
    movsd 56(%rsp), %xmm0     /* qs */
    comisd %xmm14, %xmm0
    jb .Lhllc_right_side

    /* ---- LEFT side, S = SL ---- */
    movsd 8(%rsp), %xmm0      /* S = SL */
    movsd %xmm0, 128(%rsp)    /* store S for later use */
    /* r = (S-u)/(S-qs) */
    movsd %xmm0, %xmm14
    subsd %xmm2, %xmm14       /* S-uL */
    movsd %xmm0, %xmm15
    subsd 56(%rsp), %xmm15    /* S-qs */
    movsd %xmm14, %xmm0
    divsd %xmm15, %xmm0
    movsd %xmm0, 88(%rsp)     /* r */

    /* rho_star = rhoL*r */
    movsd %xmm1, %xmm0
    mulsd 88(%rsp), %xmm0
    movsd %xmm0, 96(%rsp)

    /* Estar = EL*r + (ps*qs - pL*uL)/(S-qs) */
    movsd 64(%rsp), %xmm0     /* ps */
    mulsd 56(%rsp), %xmm0     /* ps*qs */
    movsd %xmm5, %xmm14
    mulsd %xmm2, %xmm14       /* pL*uL */
    subsd %xmm14, %xmm0
    movsd 128(%rsp), %xmm14   /* S */
    subsd 56(%rsp), %xmm14    /* S-qs */
    divsd %xmm14, %xmm0
    movsd 40(%rsp), %xmm14    /* EL */
    mulsd 88(%rsp), %xmm14    /* EL*r */
    addsd %xmm14, %xmm0
    movsd %xmm0, 120(%rsp)    /* Estar */

    /* store chosen-side scalars needed: rho,u,v,w,p,E (left) already in xmm1..5,40(rsp) */
    /* mass flux = rho*u + S*(rho_star - rho) */
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd 96(%rsp), %xmm14
    subsd %xmm1, %xmm14
    mulsd 128(%rsp), %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm0, 0(%r10)

    /* xmom flux = rho*u*u+p + S*(rho_star*qs - rho*u) */
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm5, %xmm0
    movsd 96(%rsp), %xmm14
    mulsd 56(%rsp), %xmm14     /* rho_star*qs */
    movsd %xmm1, %xmm15
    mulsd %xmm2, %xmm15        /* rho*u */
    subsd %xmm15, %xmm14
    mulsd 128(%rsp), %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm0, 8(%r10)

    /* ymom flux = rho*u*v + S*(v*rho_star - rho*v) */
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    movsd 96(%rsp), %xmm14
    mulsd %xmm3, %xmm14
    movsd %xmm1, %xmm15
    mulsd %xmm3, %xmm15
    subsd %xmm15, %xmm14
    mulsd 128(%rsp), %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm0, 16(%r10)

    /* zmom flux */
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm4, %xmm0
    movsd 96(%rsp), %xmm14
    mulsd %xmm4, %xmm14
    movsd %xmm1, %xmm15
    mulsd %xmm4, %xmm15
    subsd %xmm15, %xmm14
    mulsd 128(%rsp), %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm0, 24(%r10)

    /* energy flux = (E+p)*u + S*(Estar - E) */
    movsd 40(%rsp), %xmm0
    addsd %xmm5, %xmm0
    mulsd %xmm2, %xmm0
    movsd 120(%rsp), %xmm14
    subsd 40(%rsp), %xmm14
    mulsd 128(%rsp), %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm0, 32(%r10)

    incq %rax
    jmp .Lloop

.Lhllc_right_side:
    /* qs < 0 : check SR */
    xorpd %xmm14, %xmm14
    movsd 16(%rsp), %xmm0
    comisd %xmm14, %xmm0
    jb .Lhllc_use_right_flux

    /* ---- RIGHT side, S = SR ---- */
    movsd 16(%rsp), %xmm0
    movsd %xmm0, 128(%rsp)

    movsd %xmm0, %xmm14
    subsd %xmm9, %xmm14        /* S-uR */
    movsd %xmm0, %xmm15
    subsd 56(%rsp), %xmm15     /* S-qs */
    movsd %xmm14, %xmm0
    divsd %xmm15, %xmm0
    movsd %xmm0, 88(%rsp)      /* r */

    movsd %xmm8, %xmm0
    mulsd 88(%rsp), %xmm0
    movsd %xmm0, 96(%rsp)      /* rho_star */

    movsd 64(%rsp), %xmm0      /* ps */
    mulsd 56(%rsp), %xmm0      /* ps*qs */
    movsd %xmm12, %xmm14
    mulsd %xmm9, %xmm14        /* pR*uR */
    subsd %xmm14, %xmm0
    movsd 128(%rsp), %xmm14
    subsd 56(%rsp), %xmm14     /* S-qs */
    divsd %xmm14, %xmm0
    movsd 48(%rsp), %xmm14     /* ER */
    mulsd 88(%rsp), %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm0, 120(%rsp)     /* Estar */

    /* mass flux */
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd 96(%rsp), %xmm14
    subsd %xmm8, %xmm14
    mulsd 128(%rsp), %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm0, 0(%r10)

    /* xmom */
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm9, %xmm0
    addsd %xmm12, %xmm0
    movsd 96(%rsp), %xmm14
    mulsd 56(%rsp), %xmm14
    movsd %xmm8, %xmm15
    mulsd %xmm9, %xmm15
    subsd %xmm15, %xmm14
    mulsd 128(%rsp), %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm0, 8(%r10)

    /* ymom */
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm10, %xmm0
    movsd 96(%rsp), %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm8, %xmm15
    mulsd %xmm10, %xmm15
    subsd %xmm15, %xmm14
    mulsd 128(%rsp), %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm0, 16(%r10)

    /* zmom */
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm11, %xmm0
    movsd 96(%rsp), %xmm14
    mulsd %xmm11, %xmm14
    movsd %xmm8, %xmm15
    mulsd %xmm11, %xmm15
    subsd %xmm15, %xmm14
    mulsd 128(%rsp), %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm0, 24(%r10)

    /* energy */
    movsd 48(%rsp), %xmm0
    addsd %xmm12, %xmm0
    mulsd %xmm9, %xmm0
    movsd 120(%rsp), %xmm14
    subsd 48(%rsp), %xmm14
    mulsd 128(%rsp), %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm0, 32(%r10)

    incq %rax
    jmp .Lloop

.Lhllc_use_right_flux:
    /* SR < 0: right physical flux */
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 0(%r10)

    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm9, %xmm0
    addsd %xmm12, %xmm0
    movsd %xmm0, 8(%r10)

    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, 16(%r10)

    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm0, 24(%r10)

    movsd 48(%rsp), %xmm0
    addsd %xmm12, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 32(%r10)

    incq %rax
    jmp .Lloop

.Lhlle:
    /* ================= HLLE ================= */
    xorpd %xmm14, %xmm14
    movsd 8(%rsp), %xmm0    /* SL */
    comisd %xmm14, %xmm0
    jb .Lhlle_chk_sr

    /* SL > 0 : left flux */
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 0(%r10)

    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm0, 8(%r10)

    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, 16(%r10)

    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, 24(%r10)

    movsd 40(%rsp), %xmm0
    addsd %xmm5, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 32(%r10)

    incq %rax
    jmp .Lloop

.Lhlle_chk_sr:
    xorpd %xmm14, %xmm14
    movsd 16(%rsp), %xmm0   /* SR */
    comisd %xmm14, %xmm0
    jae .Lhlle_mid

    /* SR < 0 : right flux */
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 0(%r10)

    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm9, %xmm0
    addsd %xmm12, %xmm0
    movsd %xmm0, 8(%r10)

    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, 16(%r10)

    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm0, 24(%r10)

    movsd 48(%rsp), %xmm0
    addsd %xmm12, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 32(%r10)

    incq %rax
    jmp .Lloop

.Lhlle_mid:
    /* flux = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd 16(%rsp), %xmm0    /* SR */
    movsd 8(%rsp), %xmm14    /* SL */
    subsd %xmm14, %xmm0
    movsd %xmm0, 104(%rsp)   /* SR - SL (denom) */

    /* mass: FL=rhoL*uL, FR=rhoR*uR, UL=rhoL, UR=rhoR */
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd 16(%rsp), %xmm0     /* SR*FL */
    movsd %xmm8, %xmm14
    mulsd %xmm9, %xmm14
    mulsd 8(%rsp), %xmm14     /* SL*FR */
    subsd %xmm14, %xmm0
    movsd %xmm8, %xmm14
    subsd %xmm1, %xmm14       /* UR-UL */
    mulsd 16(%rsp), %xmm14
    mulsd 8(%rsp), %xmm14     /* SR*SL*(UR-UL) */
    addsd %xmm14, %xmm0
    divsd 104(%rsp), %xmm0
    movsd %xmm0, 0(%r10)

    /* xmom: FL=rhoL*uL*uL+pL, FR=rhoR*uR*uR+pR, UL=rhoL*uL, UR=rhoR*uR */
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm5, %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm8, %xmm14
    mulsd %xmm9, %xmm14
    mulsd %xmm9, %xmm14
    addsd %xmm12, %xmm14
    mulsd 8(%rsp), %xmm14
    subsd %xmm14, %xmm0
    movsd %xmm8, %xmm14
    mulsd %xmm9, %xmm14       /* rhoR*uR */
    movsd %xmm1, %xmm15
    mulsd %xmm2, %xmm15       /* rhoL*uL */
    subsd %xmm15, %xmm14      /* UR-UL */
    mulsd 16(%rsp), %xmm14
    mulsd 8(%rsp), %xmm14
    addsd %xmm14, %xmm0
    divsd 104(%rsp), %xmm0
    movsd %xmm0, 8(%r10)

    /* ymom: FL=rhoL*uL*vL, FR=rhoR*uR*vR, UL=rhoL*vL, UR=rhoR*vR */
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm8, %xmm14
    mulsd %xmm9, %xmm14
    mulsd %xmm10, %xmm14
    mulsd 8(%rsp), %xmm14
    subsd %xmm14, %xmm0
    movsd %xmm8, %xmm14
    mulsd %xmm10, %xmm14      /* rhoR*vR */
    movsd %xmm1, %xmm15
    mulsd %xmm3, %xmm15       /* rhoL*vL */
    subsd %xmm15, %xmm14
    mulsd 16(%rsp), %xmm14
    mulsd 8(%rsp), %xmm14
    addsd %xmm14, %xmm0
    divsd 104(%rsp), %xmm0
    movsd %xmm0, 16(%r10)

    /* zmom */
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm4, %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm8, %xmm14
    mulsd %xmm9, %xmm14
    mulsd %xmm11, %xmm14
    mulsd 8(%rsp), %xmm14
    subsd %xmm14, %xmm0
    movsd %xmm8, %xmm14
    mulsd %xmm11, %xmm14
    movsd %xmm1, %xmm15
    mulsd %xmm4, %xmm15
    subsd %xmm15, %xmm14
    mulsd 16(%rsp), %xmm14
    mulsd 8(%rsp), %xmm14
    addsd %xmm14, %xmm0
    divsd 104(%rsp), %xmm0
    movsd %xmm0, 24(%r10)

    /* energy: FL=(EL+pL)*uL, FR=(ER+pR)*uR, UL=EL, UR=ER */
    movsd 40(%rsp), %xmm0
    addsd %xmm5, %xmm0
    mulsd %xmm2, %xmm0
    mulsd 16(%rsp), %xmm0
    movsd 48(%rsp), %xmm14
    addsd %xmm12, %xmm14
    mulsd %xmm9, %xmm14
    mulsd 8(%rsp), %xmm14
    subsd %xmm14, %xmm0
    movsd 48(%rsp), %xmm14
    subsd 40(%rsp), %xmm14    /* ER-EL */
    mulsd 16(%rsp), %xmm14
    mulsd 8(%rsp), %xmm14
    addsd %xmm14, %xmm0
    divsd 104(%rsp), %xmm0
    movsd %xmm0, 32(%r10)

    incq %rax
    jmp .Lloop

.Lzero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r10)
    movsd %xmm0, 8(%r10)
    movsd %xmm0, 16(%r10)
    movsd %xmm0, 24(%r10)
    movsd %xmm0, 32(%r10)
    incq %rax
    jmp .Lloop

.Ldone:
    add $160, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
