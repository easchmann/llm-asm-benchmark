/* x86-64 assembly implementation of spark_riemann */
.text
.globl spark_riemann

/*
 * Arguments (System V AMD64 ABI):
 * rdi = n
 * rsi = qm
 * rdx = qp
 * rcx = shock
 * r8 = hybrid
 * r9 = tiny
 * rsp+8 = flux (8th arg on stack after call)
 */

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $576, %rsp          /* Allocate stack space */
    
    /* Save arguments */
    mov %rdi, %r12          /* r12 = n */
    mov %rsi, %r13          /* r13 = qm */
    mov %rdx, %r14          /* r14 = qp */
    mov %rcx, %r15          /* r15 = shock */
    mov %r8, %rbx           /* rbx = hybrid */
    movsd %xmm0, -8(%rbp)   /* tiny (passed in xmm0) -- WAIT, it's in r9 */
    mov %r9, %rax
    mov %rax, -16(%rbp)     /* tiny as integer bits */
    mov 16(%rbp), %r10      /* r10 = flux (8th argument) */
    
    xor %r11, %r11          /* r11 = f (face counter) */
    
.face_loop:
    cmp %r12, %r11          /* f <= n? */
    jg .done
    
    /* Calculate cell indices:
       Left state (f-1): qp[7*(f-1+1)+v] = qp[7*f+v]
       Right state (f):  qm[7*(f+1)+v]
    */
    mov %r11, %rax
    imul $7, %rax           /* rax = 7*f */
    
    mov %r11, %rcx
    add $1, %rcx
    imul $7, %rcx           /* rcx = 7*(f+1) */
    
    /* Load left state (qp, cell f-1 right face) */
    movsd (%r14,%rax,8), %xmm0      /* rhoL */
    movsd 8(%r14,%rax,8), %xmm1     /* uL */
    movsd 16(%r14,%rax,8), %xmm2    /* vL */
    movsd 24(%r14,%rax,8), %xmm3    /* wL */
    movsd 32(%r14,%rax,8), %xmm4    /* pL */
    movsd 40(%r14,%rax,8), %xmm5    /* gammaL */
    movsd 48(%r14,%rax,8), %xmm6    /* EintL */
    
    movsd %xmm0, -32(%rbp)          /* rhoL */
    movsd %xmm1, -40(%rbp)          /* uL */
    movsd %xmm2, -48(%rbp)          /* vL */
    movsd %xmm3, -56(%rbp)          /* wL */
    movsd %xmm4, -64(%rbp)          /* pL */
    movsd %xmm5, -72(%rbp)          /* gammaL */
    movsd %xmm6, -80(%rbp)          /* EintL */
    
    /* Load right state (qm, cell f left face) */
    movsd (%r13,%rcx,8), %xmm0      /* rhoR */
    movsd 8(%r13,%rcx,8), %xmm1     /* uR */
    movsd 16(%r13,%rcx,8), %xmm2    /* vR */
    movsd 24(%r13,%rcx,8), %xmm3    /* wR */
    movsd 32(%r13,%rcx,8), %xmm4    /* pR */
    movsd 40(%r13,%rcx,8), %xmm5    /* gammaR */
    movsd 48(%r13,%rcx,8), %xmm6    /* EintR */
    
    movsd %xmm0, -88(%rbp)          /* rhoR */
    movsd %xmm1, -96(%rbp)          /* uR */
    movsd %xmm2, -104(%rbp)         /* vR */
    movsd %xmm3, -112(%rbp)         /* wR */
    movsd %xmm4, -120(%rbp)         /* pR */
    movsd %xmm5, -128(%rbp)         /* gammaR */
    movsd %xmm6, -136(%rbp)         /* EintR */
    
    /* Check tiny values */
    movsd -16(%rbp), %xmm7
    xorpd %xmm8, %xmm8
    
    movsd -32(%rbp), %xmm0          /* rhoL */
    comisd %xmm8, %xmm0
    jbe .zero_flux                  /* rhoL <= 0 */
    comisd %xmm7, %xmm0
    jb .zero_flux                   /* rhoL < tiny */
    
    movsd -88(%rbp), %xmm0          /* rhoR */
    comisd %xmm8, %xmm0
    jbe .zero_flux
    comisd %xmm7, %xmm0
    jb .zero_flux
    
    movsd -64(%rbp), %xmm0          /* pL */
    comisd %xmm8, %xmm0
    jbe .zero_flux
    comisd %xmm7, %xmm0
    jb .zero_flux
    
    movsd -120(%rbp), %xmm0         /* pR */
    comisd %xmm8, %xmm0
    jbe .zero_flux
    comisd %xmm7, %xmm0
    jb .zero_flux
    
    /* Compute sound speeds */
    movsd -72(%rbp), %xmm0          /* gammaL */
    movsd -64(%rbp), %xmm1          /* pL */
    mulsd %xmm1, %xmm0
    movsd -32(%rbp), %xmm1          /* rhoL */
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -144(%rbp)         /* cL */
    
    movsd -128(%rbp), %xmm0         /* gammaR */
    movsd -120(%rbp), %xmm1         /* pR */
    mulsd %xmm1, %xmm0
    movsd -88(%rbp), %xmm1          /* rhoR */
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -152(%rbp)         /* cR */
    
    /* Compute total energies */
    movsd -40(%rbp), %xmm0          /* uL */
    mulsd %xmm0, %xmm0              /* uL^2 */
    movsd -48(%rbp), %xmm1          /* vL */
    mulsd %xmm1, %xmm1              /* vL^2 */
    addsd %xmm1, %xmm0
    movsd -56(%rbp), %xmm1          /* wL */
    mulsd %xmm1, %xmm1              /* wL^2 */
    addsd %xmm1, %xmm0              /* u^2+v^2+w^2 */
    movsd -32(%rbp), %xmm1          /* rhoL */
    mulsd %xmm1, %xmm0
    movsd .LC0(%rip), %xmm1
    mulsd %xmm1, %xmm0              /* 0.5*rho*(u^2+v^2+w^2) */
    movsd -80(%rbp), %xmm1          /* EintL */
    addsd %xmm1, %xmm0
    movsd %xmm0, -160(%rbp)         /* EL */
    
    movsd -96(%rbp), %xmm0          /* uR */
    mulsd %xmm0, %xmm0              /* uR^2 */
    movsd -104(%rbp), %xmm1         /* vR */
    mulsd %xmm1, %xmm1              /* vR^2 */
    addsd %xmm1, %xmm0
    movsd -112(%rbp), %xmm1         /* wR */
    mulsd %xmm1, %xmm1              /* wR^2 */
    addsd %xmm1, %xmm0
    movsd -88(%rbp), %xmm1          /* rhoR */
    mulsd %xmm1, %xmm0
    movsd .LC0(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm1         /* EintR */
    addsd %xmm1, %xmm0
    movsd %xmm0, -168(%rbp)         /* ER */
    
    /* Compute wave speeds */
    movsd -40(%rbp), %xmm0          /* uL */
    movsd -144(%rbp), %xmm1         /* cL */
    subsd %xmm1, %xmm0              /* uL - cL */
    
    movsd -96(%rbp), %xmm1          /* uR */
    movsd -152(%rbp), %xmm2         /* cR */
    subsd %xmm2, %xmm1              /* uR - cR */
    
    movsd %xmm0, %xmm2
    comisd %xmm1, %xmm2
    jle .use_uR_minus_cR
    movsd %xmm1, %xmm0
.use_uR_minus_cR:
    movsd %xmm0, -176(%rbp)         /* SL */
    
    movsd -40(%rbp), %xmm0          /* uL */
    movsd -144(%rbp), %xmm1         /* cL */
    addsd %xmm1, %xmm0              /* uL + cL */
    
    movsd -96(%rbp), %xmm1          /* uR */
    movsd -152(%rbp), %xmm2         /* cR */
    addsd %xmm2, %xmm1              /* uR + cR */
    
    movsd %xmm0, %xmm2
    comisd %xmm1, %xmm2
    jge .use_uL_plus_cL
    movsd %xmm1, %xmm0
.use_uL_plus_cL:
    movsd %xmm0, -184(%rbp)         /* SR */
    
    /* Compute conserved vectors and physical fluxes */
    /* UL and FL */
    movsd -32(%rbp), %xmm0
    movsd %xmm0, -192(%rbp)         /* UL[0] = rhoL */
    
    movsd -32(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -200(%rbp)         /* UL[1] = rhoL*uL */
    movsd %xmm0, -208(%rbp)         /* FL[0] = rhoL*uL */
    
    movsd -32(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -216(%rbp)         /* UL[2] = rhoL*vL */
    
    movsd -32(%rbp), %xmm0
    movsd -56(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -224(%rbp)         /* UL[3] = rhoL*wL */
    
    movsd -160(%rbp), %xmm0
    movsd %xmm0, -232(%rbp)         /* UL[4] = EL */
    
    /* FL[1] = rhoL*uL^2 + pL */
    movsd -200(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0              /* rhoL*uL*uL */
    movsd -64(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -240(%rbp)         /* FL[1] */
    
    /* FL[2] = rhoL*uL*vL */
    movsd -200(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -248(%rbp)         /* FL[2] */
    
    /* FL[3] = rhoL*uL*wL */
    movsd -200(%rbp), %xmm0
    movsd -56(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -256(%rbp)         /* FL[3] */
    
    /* FL[4] = (EL+pL)*uL */
    movsd -160(%rbp), %xmm0
    movsd -64(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -264(%rbp)         /* FL[4] */
    
    /* UR and FR */
    movsd -88(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)         /* UR[0] = rhoR */
    
    movsd -88(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -280(%rbp)         /* UR[1] = rhoR*uR */
    movsd %xmm0, -288(%rbp)         /* FR[0] = rhoR*uR */
    
    movsd -88(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -296(%rbp)         /* UR[2] = rhoR*vR */
    
    movsd -88(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -304(%rbp)         /* UR[3] = rhoR*wR */
    
    movsd -168(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)         /* UR[4] = ER */
    
    /* FR[1] = rhoR*uR^2 + pR */
    movsd -280(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -120(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -320(%rbp)         /* FR[1] */
    
    /* FR[2] = rhoR*uR*vR */
    movsd -280(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -328(%rbp)         /* FR[2] */
    
    /* FR[3] = rhoR*uR*wR */
    movsd -280(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -336(%rbp)         /* FR[3] */
    
    /* FR[4] = (ER+pR)*uR */
    movsd -168(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -344(%rbp)         /* FR[4] */
    
    /* Check hybrid and shock flags */
    cmp $0, %rbx
    je .use_hllc
    
    /* Check shock flags: shock[f] or shock[f-1] */
    xor %rax, %rax
    
    cmp $0, %r11                    /* f > 0? */
    jle .no_left_shock
    mov %r11, %rcx
    sub $1, %rcx
    mov (%r15,%rcx,8), %rax
.no_left_shock:
    
    cmp $0, %rax
    jne .use_hlle
    
    mov %r11, %rcx
    cmp %r12, %rcx                  /* f < n? */
    jge .use_hllc
    mov (%r15,%rcx,8), %rax
    cmp $0, %rax
    jne .use_hlle
    
    jmp .use_hllc
    
.use_hlle:
    /* HLLE solver */
    movsd -176(%rbp), %xmm14        /* SL */
    movsd -184(%rbp), %xmm15        /* SR */
    xorpd %xmm0, %xmm0
    
    comisd %xmm0, %xmm14            /* SL > 0? */
    jle .hlle_check_sr
    
    /* SL > 0: use left flux */
    movsd -208(%rbp), %xmm0
    movsd -240(%rbp), %xmm1
    movsd -248(%rbp), %xmm2
    movsd -256(%rbp), %xmm3
    movsd -264(%rbp), %xmm4
    jmp .store_flux_5
    
.hlle_check_sr:
    comisd %xmm0, %xmm15            /* SR < 0? */
    jge .hlle_middle
    
    /* SR < 0: use right flux */
    movsd -288(%rbp), %xmm0
    movsd -320(%rbp), %xmm1
    movsd -328(%rbp), %xmm2
    movsd -336(%rbp), %xmm3
    movsd -344(%rbp), %xmm4
    jmp .store_flux_5
    
.hlle_middle:
    /* Compute HLLE middle state */
    movsd -208(%rbp), %xmm0         /* FL[0] */
    movsd -288(%rbp), %xmm1         /* FR[0] */
    
    movsd %xmm15, %xmm2
    mulsd %xmm0, %xmm2              /* SR*FL[0] */
    movsd %xmm14, %xmm3
    mulsd %xmm1, %xmm3              /* SL*FR[0] */
    subsd %xmm3, %xmm2              /* SR*FL[0] - SL*FR[0] */
    
    movsd -272(%rbp), %xmm3         /* UR[0] */
    movsd -192(%rbp), %xmm4         /* UL[0] */
    subsd %xmm4, %xmm3              /* UR[0] - UL[0] */
    
    movsd %xmm15, %xmm4
    mulsd %xmm14, %xmm4             /* SR*SL */
    mulsd %xmm4, %xmm3              /* SR*SL*(UR[0]-UL[0]) */
    addsd %xmm3, %xmm2              /* numerator */
    
    movsd %xmm15, %xmm3
    subsd %xmm14, %xmm3             /* SR - SL */
    divsd %xmm3, %xmm2
    movsd %xmm2, %xmm0              /* flux[0] */
    
    /* Compute other components similarly */
    movsd -240(%rbp), %xmm2         /* FL[1] */
    movsd -320(%rbp), %xmm3         /* FR[1] */
    movsd %xmm15, %xmm4
    mulsd %xmm2, %xmm4
    movsd %xmm14, %xmm5
    mulsd %xmm3, %xmm5
    subsd %xmm5, %xmm4
    movsd -280(%rbp), %xmm5         /* UR[1] */
    movsd -200(%rbp), %xmm6         /* UL[1] */
    subsd %xmm6, %xmm5
    movsd %xmm15, %xmm6
    mulsd %xmm14, %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm15, %xmm5
    subsd %xmm14, %xmm5
    divsd %xmm5, %xmm4
    movsd %xmm4, %xmm1
    
    movsd -248(%rbp), %xmm2         /* FL[2] */
    movsd -328(%rbp), %xmm3         /* FR[2] */
    movsd %xmm15, %xmm4
    mulsd %xmm2, %xmm4
    movsd %xmm14, %xmm5
    mulsd %xmm3, %xmm5
    subsd %xmm5, %xmm4
    movsd -296(%rbp), %xmm5         /* UR[2] */
    movsd -216(%rbp), %xmm6         /* UL[2] */
    subsd %xmm6, %xmm5
    movsd %xmm15, %xmm6
    mulsd %xmm14, %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm15, %xmm5
    subsd %xmm14, %xmm5
    divsd %xmm5, %xmm4
    movsd %xmm4, %xmm2
    
    movsd -256(%rbp), %xmm3         /* FL[3] */
    movsd -336(%rbp), %xmm4         /* FR[3] */
    movsd %xmm15, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm14, %xmm6
    mulsd %xmm4, %xmm6
    subsd %xmm6, %xmm5
    movsd -304(%rbp), %xmm6         /* UR[3] */
    movsd -224(%rbp), %xmm7         /* UL[3] */
    subsd %xmm7, %xmm6
    movsd %xmm15, %xmm7
    mulsd %xmm14, %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm15, %xmm6
    subsd %xmm14, %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, %xmm3
    
    movsd -264(%rbp), %xmm4         /* FL[4] */
    movsd -344(%rbp), %xmm5         /* FR[4] */
    movsd %xmm15, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm14, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    movsd -312(%rbp), %xmm7         /* UR[4] */
    movsd -232(%rbp), %xmm8         /* UL[4] */
    subsd %xmm8, %xmm7
    movsd %xmm15, %xmm8
    mulsd %xmm14, %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm15, %xmm7
    subsd %xmm14, %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, %xmm4
    
    jmp .store_flux_5
    
.use_hllc:
    /* HLLC solver */
    movsd -176(%rbp), %xmm14        /* SL */
    xorpd %xmm0, %xmm0
    
    comisd %xmm0, %xmm14            /* SL >= 0? */
    jl .hllc_compute_contact
    
    /* SL >= 0: use left flux */
    movsd -208(%rbp), %xmm0
    movsd -240(%rbp), %xmm1
    movsd -248(%rbp), %xmm2
    movsd -256(%rbp), %xmm3
    movsd -264(%rbp), %xmm4
    jmp .store_flux_5
    
.hllc_compute_contact:
    /* Compute qs and ps */
    movsd -176(%rbp), %xmm8         /* SL */
    movsd -184(%rbp), %xmm9         /* SR */
    movsd -40(%rbp), %xmm10         /* uL */
    movsd -96(%rbp), %xmm11         /* uR */
    movsd -32(%rbp), %xmm12         /* rhoL */
    movsd -88(%rbp), %xmm13         /* rhoR */
    movsd -64(%rbp), %xmm14         /* pL */
    movsd -120(%rbp), %xmm15        /* pR */
    
    /* Compute numerator: rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR */
    movsd %xmm8, %xmm0
    subsd %xmm10, %xmm0             /* SL - uL */
    movsd %xmm12, %xmm1
    mulsd %xmm0, %xmm1              /* rhoL*(SL-uL) */
    movsd %xmm1, %xmm2
    mulsd %xmm10, %xmm2             /* rhoL*uL*(SL-uL) */
    
    movsd %xmm9, %xmm3
    subsd %xmm11, %xmm3             /* SR - uR */
    movsd %xmm13, %xmm4
    mulsd %xmm3, %xmm4              /* rhoR*(SR-uR) */
    movsd %xmm4, %xmm5
    mulsd %xmm11, %xmm5             /* rhoR*uR*(SR-uR) */
    
    movsd %xmm5, %xmm6
    subsd %xmm2, %xmm6              /* rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) */
    addsd %xmm14, %xmm6             /* + pL */
    subsd %xmm15, %xmm6             /* - pR */
    
    /* Compute denominator: rhoR*(SR-uR) - rhoL*(SL-uL) */
    movsd %xmm4, %xmm7
    subsd %xmm1, %xmm7
    
    /* qs = num / denom */
    divsd %xmm7, %xmm6
    movsd %xmm6, -352(%rbp)         /* qs */
    
    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    movsd %xmm1, %xmm0              /* rhoL*(SL-uL) */
    movsd %xmm6, %xmm1              /* qs */
    subsd %xmm10, %xmm1             /* qs - uL */
    mulsd %xmm1, %xmm0              /* rhoL*(SL-uL)*(qs-uL) */
    addsd %xmm14, %xmm0             /* + pL */
    movsd %xmm0, -360(%rbp)         /* ps */
    
    /* Check qs >= 0 */
    movsd -352(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0             /* qs >= 0? */
    jge .hllc_use_left_star
    
    /* qs < 0: check SR >= 0 */
    movsd -184(%rbp), %xmm0
    comisd %xmm1, %xmm0             /* SR >= 0? */
    jl .hllc_use_right_flux
    
.hllc_use_right_star:
    /* Use right star state with S = SR */
    movsd -184(%rbp), %xmm0         /* S = SR */
    movsd -96(%rbp), %xmm1          /* u = uR */
    movsd -88(%rbp), %xmm2          /* rho = rhoR */
    movsd -120(%rbp), %xmm3         /* p = pR */
    movsd -168(%rbp), %xmm4         /* E = ER */
    movsd -288(%rbp), %xmm5         /* F[0] = FR[0] */
    movsd -320(%rbp), %xmm6         /* F[1] = FR[1] */
    movsd -328(%rbp), %xmm7         /* F[2] = FR[2] */
    movsd -336(%rbp), %xmm8         /* F[3] = FR[3] */
    movsd -344(%rbp), %xmm9         /* F[4] = FR[4] */
    movsd -280(%rbp), %xmm10        /* U[1] = UR[1] */
    movsd -296(%rbp), %xmm11        /* U[2] = UR[2] */
    movsd -304(%rbp), %xmm12        /* U[3] = UR[3] */
    movsd -312(%rbp), %xmm13        /* U[4] = UR[4] */
    movsd -272(%rbp), %xmm14        /* U[0] = UR[0] */
    movsd -104(%rbp), %xmm15        /* v = vR */
    jmp .hllc_compute_star_common
    
.hllc_use_left_star:
    /* Use left star state with S = SL */
    movsd -176(%rbp), %xmm0         /* S = SL */
    movsd -40(%rbp), %xmm1          /* u = uL */
    movsd -32(%rbp), %xmm2          /* rho = rhoL */
    movsd -64(%rbp), %xmm3          /* p = pL */
    movsd -160(%rbp), %xmm4         /* E = EL */
    movsd -208(%rbp), %xmm5         /* F[0] = FL[0] */
    movsd -240(%rbp), %xmm6         /* F[1] = FL[1] */
    movsd -248(%rbp), %xmm7         /* F[2] = FL[2] */
    movsd -256(%rbp), %xmm8         /* F[3] = FL[3] */
    movsd -264(%rbp), %xmm9         /* F[4] = FL[4] */
    movsd -200(%rbp), %xmm10        /* U[1] = UL[1] */
    movsd -216(%rbp), %xmm11        /* U[2] = UL[2] */
    movsd -224(%rbp), %xmm12        /* U[3] = UL[3] */
    movsd -232(%rbp), %xmm13        /* U[4] = UL[4] */
    movsd -192(%rbp), %xmm14        /* U[0] = UL[0] */
    movsd -48(%rbp), %xmm15         /* v = vL */
    
.hllc_compute_star_common:
    /* Save for later use */
    movsd %xmm0, -368(%rbp)         /* S */
    movsd %xmm1, -376(%rbp)         /* u */
    movsd %xmm2, -384(%rbp)         /* rho */
    movsd %xmm3, -392(%rbp)         /* p */
    movsd %xmm4, -400(%rbp)         /* E */
    movsd %xmm5, -408(%rbp)         /* F[0] */
    movsd %xmm6, -416(%rbp)         /* F[1] */
    movsd %xmm7, -424(%rbp)         /* F[2] */
    movsd %xmm8, -432(%rbp)         /* F[3] */
    movsd %xmm9, -440(%rbp)         /* F[4] */
    movsd %xmm10, -448(%rbp)        /* U[1] */
    movsd %xmm11, -456(%rbp)        /* U[2] */
    movsd %xmm12, -464(%rbp)        /* U[3] */
    movsd %xmm13, -472(%rbp)        /* U[4] */
    movsd %xmm14, -480(%rbp)        /* U[0] */
    movsd %xmm15, -488(%rbp)        /* w */
    
    /* Compute r = (S - u) / (S - qs) */
    movsd -368(%rbp), %xmm0         /* S */
    movsd -352(%rbp), %xmm1         /* qs */
    subsd %xmm1, %xmm0              /* S - qs */
    
    movsd -368(%rbp), %xmm1         /* S */
    movsd -376(%rbp), %xmm2         /* u */
    subsd %xmm2, %xmm1              /* S - u */
    divsd %xmm0, %xmm1              /* r */
    movsd %xmm1, -496(%rbp)         /* r */
    
    /* U* = (rho*r, rho*r*qs, rho*v*r, rho*w*r, E*r + ...) */
    movsd -384(%rbp), %xmm0         /* rho */
    movsd -496(%rbp), %xmm1         /* r */
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2              /* rho*r */
    
    movsd -352(%rbp), %xmm3         /* qs */
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4              /* rho*r*qs */
    
    movsd -488(%rbp), %xmm5         /* v */
    movsd %xmm2, %xmm6
    mulsd %xmm5, %xmm6              /* rho*v*r */
    
    movsd -112(%rbp), %xmm7         /* w */
    movsd %xmm2, %xmm8
    mulsd %xmm7, %xmm8              /* rho*w*r */
    
    movsd -400(%rbp), %xmm9         /* E */
    movsd -496(%rbp), %xmm10        /* r */
    movsd %xmm9, %xmm11
    mulsd %xmm10, %xmm11            /* E*r */
    
    /* (ps*qs - p*u) / (S - qs) */
    movsd -360(%rbp), %xmm12        /* ps */
    movsd -352(%rbp), %xmm13        /* qs */
    mulsd %xmm13, %xmm12            /* ps*qs */
    
    movsd -392(%rbp), %xmm13        /* p */
    movsd -376(%rbp), %xmm14        /* u */
    movsd %xmm13, %xmm15
    mulsd %xmm14, %xmm15            /* p*u */
    subsd %xmm15, %xmm12            /* ps*qs - p*u */
    
    movsd -368(%rbp), %xmm14        /* S */
    movsd -352(%rbp), %xmm15        /* qs */
    subsd %xmm15, %xmm14            /* S - qs */
    divsd %xmm14, %xmm12            /* (ps*qs - p*u)/(S-qs) */
    addsd %xmm12, %xmm11            /* E* */
    
    /* Now compute flux = F + S * (U* - U) */
    movsd -408(%rbp), %xmm0         /* F[0] */
    movsd %xmm2, %xmm1              /* U*[0] */
    movsd -480(%rbp), %xmm2         /* U[0] */
    subsd %xmm2, %xmm1              /* U*[0] - U[0] */
    movsd -368(%rbp), %xmm2         /* S */
    mulsd %xmm2, %xmm1              /* S*(U*[0]-U[0]) */
    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm0              /* Flux[0] */
    
    movsd -416(%rbp), %xmm1         /* F[1] */
    movsd %xmm4, %xmm2              /* U*[1] */
    movsd -448(%rbp), %xmm3         /* U[1] */
    subsd %xmm3, %xmm2              /* U*[1] - U[1] */
    movsd -368(%rbp), %xmm3         /* S */
    mulsd %xmm3, %xmm2              /* S*(U*[1]-U[1]) */
    addsd %xmm2, %xmm1
    movsd %xmm1, %xmm1              /* Flux[1] */
    
    movsd -424(%rbp), %xmm2         /* F[2] */
    movsd %xmm6, %xmm3              /* U*[2] */
    movsd -456(%rbp), %xmm5         /* U[2] */
    subsd %xmm5, %xmm3              /* U*[2] - U[2] */
    movsd -368(%rbp), %xmm5         /* S */
    mulsd %xmm5, %xmm3              /* S*(U*[2]-U[2]) */
    addsd %xmm3, %xmm2
    movsd %xmm2, %xmm2              /* Flux[2] */
    
    movsd -432(%rbp), %xmm3         /* F[3] */
    movsd %xmm8, %xmm5              /* U*[3] */
    movsd -464(%rbp), %xmm7         /* U[3] */
    subsd %xmm7, %xmm5              /* U*[3] - U[3] */
    movsd -368(%rbp), %xmm7         /* S */
    mulsd %xmm7, %xmm5              /* S*(U*[3]-U[3]) */
    addsd %xmm5, %xmm3
    movsd %xmm3, %xmm3              /* Flux[3] */
    
    movsd -440(%rbp), %xmm4         /* F[4] */
    movsd %xmm11, %xmm5             /* U*[4] */
    movsd -472(%rbp), %xmm7         /* U[4] */
    subsd %xmm7, %xmm5              /* U*[4] - U[4] */
    movsd -368(%rbp), %xmm7         /* S */
    mulsd %xmm7, %xmm5              /* S*(U*[4]-U[4]) */
    addsd %xmm5, %xmm4
    movsd %xmm4, %xmm4              /* Flux[4] */
    
    jmp .store_flux_5
    
.hllc_use_right_flux:
    /* SR < 0: use right flux */
    movsd -288(%rbp), %xmm0
    movsd -320(%rbp), %xmm1
    movsd -328(%rbp), %xmm2
    movsd -336(%rbp), %xmm3
    movsd -344(%rbp), %xmm4
    
.store_flux_5:
    /* Store flux[5*f+0..4] */
    mov %r11, %rax
    imul $40, %rax              /* 5 * 8 = 40 */
    
    movsd %xmm0, (%r10,%rax)
    movsd %xmm1, 8(%r10,%rax)
    movsd %xmm2, 16(%r10,%rax)
    movsd %xmm3, 24(%r10,%rax)
    movsd %xmm4, 32(%r10,%rax)
    
    jmp .next_face
    
.zero_flux:
    mov %r11, %rax
    imul $40, %rax
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10,%rax)
    movsd %xmm0, 8(%r10,%rax)
    movsd %xmm0, 16(%r10,%rax)
    movsd %xmm0, 24(%r10,%rax)
    movsd %xmm0, 32(%r10,%rax)
    
.next_face:
    add $1, %r11
    jmp .face_loop
    
.done:
    add $576, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC0:
    .double 0.5
