/* spark_riemann: HLLC/HLLE Riemann solver, x86-64 SysV, scalar SSE2 */
.globl spark_riemann
.text
.align 16
spark_riemann:
    /* args:
       rdi = n
       rsi = qm
       rdx = qp
       rcx = shock
       r8  = hybrid
       xmm0 = tiny
       r9  = flux
    */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    sub $64, %rsp

    movsd %xmm0, 0(%rsp)        /* tiny */
    movq %r8, 8(%rsp)           /* hybrid */
    movq %r9, 16(%rsp)          /* flux */
    movq %rcx, 24(%rsp)         /* shock */
    movq %rdx, 32(%rsp)         /* qp */
    movq %rsi, 40(%rsp)         /* qm */
    movq %rdi, 48(%rsp)         /* n */

    xorq %r15, %r15             /* f = 0 */

.face_loop:
    movq 48(%rsp), %rax
    cmpq %rax, %r15
    jg .done

    /* left cell index = f-1, right cell index = f */
    /* left state from qp at cell f-1: offset = 7*(f-1+1)*8 = 7*f*8 */
    /* right state from qm at cell f: offset = 7*(f+1)*8 */

    movq %r15, %rax
    imulq $56, %rax             /* 7*8 */
    movq 32(%rsp), %rbx
    addq %rbx, %rax             /* ptr to left state (qp base + 7*f*8) */
    movq %rax, 56(%rsp)         /* left state ptr */

    movq %r15, %rax
    incq %rax
    imulq $56, %rax
    movq 40(%rsp), %rbx
    addq %rbx, %rax
    /* right state ptr */
    movq %rax, %rsi             /* keep in rsi temporarily; store below */
    movq %rax, 64(%rsp)         /* won't fit in 64 slot alone, extend stack usage below */

    /* We need more stack. Let's just use registers r12 (left ptr), r13 (right ptr) */
    movq 56(%rsp), %r12
    movq 64(%rsp), %r13

    /* load left state: rho,u,v,w,p,gamma,ein */
    movsd 0(%r12), %xmm0        /* rhoL */
    movsd 8(%r12), %xmm1        /* uL */
    movsd 16(%r12), %xmm2       /* vL */
    movsd 24(%r12), %xmm3       /* wL */
    movsd 32(%r12), %xmm4       /* pL */
    movsd 40(%r12), %xmm5       /* gammaL */

    movsd 0(%r13), %xmm6        /* rhoR */
    movsd 8(%r13), %xmm7        /* uR */
    movsd 16(%r13), %xmm8       /* vR */
    movsd 24(%r13), %xmm9       /* wR */
    movsd 32(%r13), %xmm10      /* pR */
    movsd 40(%r13), %xmm11      /* gammaR */

    /* save all to stack to free xmm regs for flexibility */
    movsd %xmm0, 72(%rsp)
    movsd %xmm1, 80(%rsp)
    movsd %xmm2, 88(%rsp)
    movsd %xmm3, 96(%rsp)
    movsd %xmm4, 104(%rsp)
    movsd %xmm5, 112(%rsp)
    movsd %xmm6, 120(%rsp)
    movsd %xmm7, 128(%rsp)
    movsd %xmm8, 136(%rsp)
    movsd %xmm9, 144(%rsp)
    movsd %xmm10, 152(%rsp)
    movsd %xmm11, 160(%rsp)

    /* compute flux output pointer: flux + 5*f*8 */
    movq %r15, %rax
    imulq $40, %rax
    movq 16(%rsp), %rbx
    addq %rbx, %rax
    movq %rax, 168(%rsp)        /* flux ptr for this face */

    /* check tiny condition */
    movsd 0(%rsp), %xmm0        /* tiny */
    movsd 72(%rsp), %xmm1       /* rhoL */
    movsd 120(%rsp), %xmm2      /* rhoR */
    movsd 104(%rsp), %xmm3      /* pL */
    movsd 152(%rsp), %xmm4      /* pR */

    /* condition: (0 < val < tiny) for any of rhoL, rhoR, pL, pR -> zero flux */
    xorpd %xmm5, %xmm5          /* 0.0 */
    xorl %eax, %eax             /* flag = 0 */

    /* macro-like checks */
    /* rhoL */
    movsd %xmm1, %xmm6
    comisd %xmm5, %xmm6
    jbe .chk_rhoR
    comisd %xmm0, %xmm6
    jae .chk_rhoR
    movl $1, %eax
.chk_rhoR:
    movsd %xmm2, %xmm6
    comisd %xmm5, %xmm6
    jbe .chk_pL
    comisd %xmm0, %xmm6
    jae .chk_pL
    movl $1, %eax
.chk_pL:
    movsd %xmm3, %xmm6
    comisd %xmm5, %xmm6
    jbe .chk_pR
    comisd %xmm0, %xmm6
    jae .chk_pR
    movl $1, %eax
.chk_pR:
    movsd %xmm4, %xmm6
    comisd %xmm5, %xmm6
    jbe .chk_done
    comisd %xmm0, %xmm6
    jae .chk_done
    movl $1, %eax
.chk_done:
    testl %eax, %eax
    jnz .zero_flux

    /* compute sound speeds, E, conserved, physical flux for both sides */
    /* cL = sqrt(gammaL*pL/rhoL) */
    movsd 112(%rsp), %xmm0      /* gammaL */
    mulsd 104(%rsp), %xmm0      /* * pL */
    divsd 72(%rsp), %xmm0       /* / rhoL */
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 176(%rsp)      /* cL */

    movsd 160(%rsp), %xmm0      /* gammaR */
    mulsd 152(%rsp), %xmm0      /* * pR */
    divsd 120(%rsp), %xmm0      /* / rhoR */
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 184(%rsp)      /* cR */

    /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + einL ; but einL not loaded yet (offset 48) */
    movsd 48(%r12), %xmm0       /* einL */
    movsd %xmm0, 192(%rsp)
    movsd 48(%r13), %xmm0       /* einR */
    movsd %xmm0, 200(%rsp)

    movsd 80(%rsp), %xmm0       /* uL */
    mulsd %xmm0, %xmm0          /* uL^2 */
    movsd 88(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 96(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 72(%rsp), %xmm0       /* * rhoL */
    mulsd $const_half(%rip), %xmm0
    addsd 192(%rsp), %xmm0      /* + einL */
    movsd %xmm0, 208(%rsp)      /* EL */

    movsd 128(%rsp), %xmm0      /* uR */
    mulsd %xmm0, %xmm0
    movsd 136(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 144(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 120(%rsp), %xmm0      /* * rhoR */
    mulsd $const_half(%rip), %xmm0
    addsd 200(%rsp), %xmm0      /* + einR */
    movsd %xmm0, 216(%rsp)      /* ER */

    /* conserved vectors: UL = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL) */
    movsd 72(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)      /* UL0 */
    movsd 72(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)      /* UL1 */
    movsd 72(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)      /* UL2 */
    movsd 72(%rsp), %xmm0
    mulsd 96(%rsp), %xmm0
    movsd %xmm0, 248(%rsp)      /* UL3 */
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 256(%rsp)      /* UL4 */

    movsd 120(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)      /* UR0 */
    movsd 120(%rsp), %xmm0
    mulsd 128(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)      /* UR1 */
    movsd 120(%rsp), %xmm0
    mulsd 136(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)      /* UR2 */
    movsd 120(%rsp), %xmm0
    mulsd 144(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)      /* UR3 */
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 296(%rsp)      /* UR4 */

    /* physical fluxes FL, FR */
    /* FL0 = rhoL*uL = UL1 */
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 304(%rsp)      /* FL0 */
    /* FL1 = rhoL*uL*uL + pL */
    movsd 232(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    addsd 104(%rsp), %xmm0
    movsd %xmm0, 312(%rsp)      /* FL1 */
    /* FL2 = rhoL*uL*vL */
    movsd 232(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)
    /* FL3 = rhoL*uL*wL */
    movsd 232(%rsp), %xmm0
    mulsd 96(%rsp), %xmm0
    movsd %xmm0, 328(%rsp)
    /* FL4 = (EL+pL)*uL */
    movsd 208(%rsp), %xmm0
    addsd 104(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 336(%rsp)

    /* FR0 = UR1 */
    movsd 272(%rsp), %xmm0
    movsd %xmm0, 344(%rsp)
    /* FR1 = rhoR*uR*uR + pR */
    movsd 272(%rsp), %xmm0
    mulsd 128(%rsp), %xmm0
    addsd 152(%rsp), %xmm0
    movsd %xmm0, 352(%rsp)
    /* FR2 */
    movsd 272(%rsp), %xmm0
    mulsd 136(%rsp), %xmm0
    movsd %xmm0, 360(%rsp)
    /* FR3 */
    movsd 272(%rsp), %xmm0
    mulsd 144(%rsp), %xmm0
    movsd %xmm0, 368(%rsp)
    /* FR4 = (ER+pR)*uR */
    movsd 216(%rsp), %xmm0
    addsd 152(%rsp), %xmm0
    mulsd 128(%rsp), %xmm0
    movsd %xmm0, 376(%rsp)

    /* SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR) */
    movsd 80(%rsp), %xmm0
    subsd 176(%rsp), %xmm0      /* uL-cL */
    movsd 128(%rsp), %xmm1
    subsd 184(%rsp), %xmm1      /* uR-cR */
    minsd %xmm1, %xmm0
    movsd %xmm0, 384(%rsp)      /* SL */

    movsd 80(%rsp), %xmm0
    addsd 176(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    addsd 184(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 392(%rsp)      /* SR */

    /* check hybrid shock */
    movq 8(%rsp), %rax
    testq %rax, %rax
    jz .do_hllc

    movq 24(%rsp), %rbx         /* shock base */
    /* shock[f-1+1] = shock[f] ; shock[f+1] */
    movq %r15, %rax
    movq (%rbx,%rax,8), %rcx    /* shock[f] = cell f-1 flag */
    movq %r15, %rax
    incq %rax
    movq (%rbx,%rax,8), %rdx    /* shock[f+1] = cell f flag */
    orq %rdx, %rcx
    testq %rcx, %rcx
    jnz .do_hlle
    jmp .do_hllc

.do_hlle:
    /* HLLE flux */
    movsd 384(%rsp), %xmm0      /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .hlle_left               /* SL > 0 */
    movsd 392(%rsp), %xmm0      /* SR */
    comisd %xmm1, %xmm0
    jb .hlle_right              /* SR < 0 */

    /* middle case */
    movq 168(%rsp), %rbp
    movsd 392(%rsp), %xmm10     /* SR */
    movsd 384(%rsp), %xmm11     /* SL */
    movsd %xmm10, %xmm12
    subsd %xmm11, %xmm12        /* SR - SL */
    xorl %r14d, %r14d
.hlle_mid_loop:
    cmpl $5, %r14d
    jge .flux_done
    movl %r14d, %eax
    imull $8, %eax
    movslq %eax, %rax
    movsd 304(%rsp,%rax), %xmm0 /* FL[i] */
    movsd 344(%rsp,%rax), %xmm1 /* FR[i] */
    movsd 224(%rsp,%rax), %xmm2 /* UL[i] */
    movsd 264(%rsp,%rax), %xmm3 /* UR[i] */
    mulsd %xmm10, %xmm0         /* SR*FL */
    mulsd %xmm11, %xmm1         /* SL*FR */
    subsd %xmm1, %xmm0          /* SR*FL - SL*FR */
    subsd %xmm2, %xmm3          /* UR - UL */
    mulsd %xmm10, %xmm3
    mulsd %xmm11, %xmm3         /* SR*SL*(UR-UL) */
    addsd %xmm3, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, (%rbp,%rax)
    incl %r14d
    jmp .hlle_mid_loop

.hlle_left:
    movq 168(%rsp), %rbp
    movsd 304(%rsp), %xmm0
    movsd %xmm0, 0(%rbp)
    movsd 312(%rsp), %xmm0
    movsd %xmm0, 8(%rbp)
    movsd 320(%rsp), %xmm0
    movsd %xmm0, 16(%rbp)
    movsd 328(%rsp), %xmm0
    movsd %xmm0, 24(%rbp)
    movsd 336(%rsp), %xmm0
    movsd %xmm0, 32(%rbp)
    jmp .flux_done

.hlle_right:
    movq 168(%rsp), %rbp
    movsd 344(%rsp), %xmm0
    movsd %xmm0, 0(%rbp)
    movsd 352(%rsp), %xmm0
    movsd %xmm0, 8(%rbp)
    movsd 360(%rsp), %xmm0
    movsd %xmm0, 16(%rbp)
    movsd 368(%rsp), %xmm0
    movsd %xmm0, 24(%rbp)
    movsd 376(%rsp), %xmm0
    movsd %xmm0, 32(%rbp)
    jmp .flux_done

.do_hllc:
    movsd 384(%rsp), %xmm0      /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .hllc_left_flux         /* SL >= 0 -> left flux */

    /* compute qs */
    /* qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movsd 392(%rsp), %xmm0      /* SR */
    subsd 128(%rsp), %xmm0      /* SR-uR */
    movsd %xmm0, 400(%rsp)      /* (SR-uR) */
    movsd 120(%rsp), %xmm1      /* rhoR */
    mulsd %xmm0, %xmm1          /* rhoR*(SR-uR) */
    movsd %xmm1, 408(%rsp)      /* denom part R */
    mulsd 128(%rsp), %xmm1      /* rhoR*(SR-uR)*uR */
    movsd %xmm1, 416(%rsp)      /* numerator part R */

    movsd 384(%rsp), %xmm0      /* SL */
    subsd 80(%rsp), %xmm0       /* SL-uL */
    movsd %xmm0, 424(%rsp)      /* (SL-uL) */
    movsd 72(%rsp), %xmm1       /* rhoL */
    mulsd %xmm0, %xmm1          /* rhoL*(SL-uL) */
    movsd %xmm1, 432(%rsp)      /* denom part L */
    mulsd 80(%rsp), %xmm1       /* rhoL*(SL-uL)*uL */
    movsd %xmm1, 440(%rsp)      /* numerator part L */

    movsd 416(%rsp), %xmm0
    subsd 440(%rsp), %xmm0
    addsd 104(%rsp), %xmm0      /* + pL */
    subsd 152(%rsp), %xmm0      /* - pR */
    movsd %xmm0, 448(%rsp)      /* numerator */

    movsd 408(%rsp), %xmm0
    subsd 432(%rsp), %xmm0
    movsd %xmm0, 456(%rsp)      /* denominator */

    movsd 448(%rsp), %xmm0
    divsd 456(%rsp), %xmm0
    movsd %xmm0, 464(%rsp)      /* qs */

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    movsd 464(%rsp), %xmm0
    subsd 80(%rsp), %xmm0        /* qs - uL */
    mulsd 432(%rsp), %xmm0       /* rhoL*(SL-uL)*(qs-uL) */
    addsd 104(%rsp), %xmm0
    movsd %xmm0, 472(%rsp)       /* ps */

    movsd 464(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .hllc_use_left

    /* qs < 0 */
    movsd 392(%rsp), %xmm0       /* SR */
    comisd %xmm1, %xmm0
    jae .hllc_use_right
    jmp .hllc_right_flux

.hllc_use_left:
    /* side = L, S = SL */
    movsd 384(%rsp), %xmm15      /* S */
    movsd 464(%rsp), %xmm14      /* qs */
    movsd 472(%rsp), %xmm13      /* ps */
    /* r = (S-u)/(S-qs) */
    movsd %xmm15, %xmm0
    subsd 80(%rsp), %xmm0        /* S - uL */
    movsd %xmm15, %xmm1
    subsd %xmm14, %xmm1          /* S - qs */
    movsd %xmm1, 480(%rsp)       /* S-qs */
    divsd %xmm1, %xmm0
    movsd %xmm0, 488(%rsp)       /* r */

    /* star state: rho*r, rho*r*qs, rho*v*r, rho*w*r, E*r + (ps*qs - p*u)/(S-qs) */
    movsd 72(%rsp), %xmm0        /* rho */
    mulsd 488(%rsp), %xmm0       /* rho*r */
    movsd %xmm0, 496(%rsp)       /* star0 */
    mulsd %xmm14, %xmm0          /* *qs */
    movsd %xmm0, 504(%rsp)       /* star1 */
    movsd 72(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0        /* rho*v */
    mulsd 488(%rsp), %xmm0
    movsd %xmm0, 512(%rsp)       /* star2 */
    movsd 72(%rsp), %xmm0
    mulsd 96(%rsp), %xmm0
    mulsd 488(%rsp), %xmm0
    movsd %xmm0, 520(%rsp)       /* star3 */

    movsd 208(%rsp), %xmm0       /* E */
    mulsd 488(%rsp), %xmm0       /* E*r */
    movsd %xmm13, %xmm1
    mulsd %xmm14, %xmm1          /* ps*qs */
    movsd 104(%rsp), %xmm2       /* p */
    mulsd 80(%rsp), %xmm2        /* p*u */
    subsd %xmm2, %xmm1           /* ps*qs - p*u */
    divsd 480(%rsp), %xmm1       /* /(S-qs) */
    addsd %xmm1, %xmm0
    movsd %xmm0, 528(%rsp)       /* star4 */

    /* flux = FL + S*(star - UL) */
    movq 168(%rsp), %rbp
    movsd 496(%rsp), %xmm0
    subsd 224(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 304(%rsp), %xmm0
    movsd %xmm0, 0(%rbp)

    movsd 504(%rsp), %xmm0
    subsd 232(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 312(%rsp), %xmm0
    movsd %xmm0, 8(%rbp)

    movsd 512(%rsp), %xmm0
    subsd 240(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 320(%rsp), %xmm0
    movsd %xmm0, 16(%rbp)

    movsd 520(%rsp), %xmm0
    subsd 248(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 328(%rsp), %xmm0
    movsd %xmm0, 24(%rbp)

    movsd 528(%rsp), %xmm0
    subsd 256(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 336(%rsp), %xmm0
    movsd %xmm0, 32(%rbp)
    jmp .flux_done

.hllc_use_right:
    /* side = R, S = SR */
    movsd 392(%rsp), %xmm15
    movsd 464(%rsp), %xmm14
    movsd 472(%rsp), %xmm13

    movsd %xmm15, %xmm0
    subsd 128(%rsp), %xmm0       /* S - uR */
    movsd %xmm15, %xmm1
    subsd %xmm14, %xmm1          /* S - qs */
    movsd %xmm1, 480(%rsp)
    divsd %xmm1, %xmm0
    movsd %xmm0, 488(%rsp)       /* r */

    movsd 120(%rsp), %xmm0       /* rhoR */
    mulsd 488(%rsp), %xmm0
    movsd %xmm0, 496(%rsp)
    mulsd %xmm14, %xmm0
    movsd %xmm0, 504(%rsp)
    movsd 120(%rsp), %xmm0
    mulsd 136(%rsp), %xmm0
    mulsd 488(%rsp), %xmm0
    movsd %xmm0, 512(%rsp)
    movsd 120(%rsp), %xmm0
    mulsd 144(%rsp), %xmm0
    mulsd 488(%rsp), %xmm0
    movsd %xmm0, 520(%rsp)

    movsd 216(%rsp), %xmm0       /* ER */
    mulsd 488(%rsp), %xmm0
    movsd %xmm13, %xmm1
    mulsd %xmm14, %xmm1
    movsd 152(%rsp), %xmm2       /* pR */
    mulsd 128(%rsp), %xmm2       /* pR*uR */
    subsd %xmm2, %xmm1
    divsd 480(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 528(%rsp)

    movq 168(%rsp), %rbp
    movsd 496(%rsp), %xmm0
    subsd 264(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 344(%rsp), %xmm0
    movsd %xmm0, 0(%rbp)

    movsd 504(%rsp), %xmm0
    subsd 272(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 352(%rsp), %xmm0
    movsd %xmm0, 8(%rbp)

    movsd 512(%rsp), %xmm0
    subsd 280(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 360(%rsp), %xmm0
    movsd %xmm0, 16(%rbp)

    movsd 520(%rsp), %xmm0
    subsd 288(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 368(%rsp), %xmm0
    movsd %xmm0, 24(%rbp)

    movsd 528(%rsp), %xmm0
    subsd 296(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 376(%rsp), %xmm0
    movsd %xmm0, 32(%rbp)
    jmp .flux_done

.hllc_left_flux:
    movq 168(%rsp), %rbp
    movsd 304(%rsp), %xmm0
    movsd %xmm0, 0(%rbp)
    movsd 312(%rsp), %xmm0
    movsd %xmm0, 8(%rbp)
    movsd 320(%rsp), %xmm0
    movsd %xmm0, 16(%rbp)
    movsd 328(%rsp), %xmm0
    movsd %xmm0, 24(%rbp)
    movsd 336(%rsp), %xmm0
    movsd %xmm0, 32(%rbp)
    jmp .flux_done

.hllc_right_flux:
    movq 168(%rsp), %rbp
    movsd 344(%rsp), %xmm0
    movsd %xmm0, 0(%rbp)
    movsd 352(%rsp), %xmm0
    movsd %xmm0, 8(%rbp)
    movsd 360(%rsp), %xmm0
    movsd %xmm0, 16(%rbp)
    movsd 368(%rsp), %xmm0
    movsd %xmm0, 24(%rbp)
    movsd 376(%rsp), %xmm0
    movsd %xmm0, 32(%rbp)
    jmp .flux_done

.zero_flux:
    movq 168(%rsp), %rbp
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rbp)
    movsd %xmm0, 8(%rbp)
    movsd %xmm0, 16(%rbp)
    movsd %xmm0, 24(%rbp)
    movsd %xmm0, 32(%rbp)

.flux_done:
    incq %r15
    jmp .face_loop

.done:
    add $64, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.align 8
const_half:
    .double 0.5
