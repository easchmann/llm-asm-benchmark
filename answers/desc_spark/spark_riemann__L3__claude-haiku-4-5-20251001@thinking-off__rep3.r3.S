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
 * rsp+8 = flux (8th arg on stack)
 */

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $512, %rsp
    
    /* Save arguments in callee-saved registers */
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = qm */
    mov %rdx, %r14           /* r14 = qp */
    mov %rcx, %r15           /* r15 = shock */
    mov %r8, %rbx            /* rbx = hybrid */
    movsd %xmm0, -8(%rbp)    /* tiny on stack */
    mov 16(%rbp), %r10       /* r10 = flux */
    
    /* Loop over faces f from 0 to n */
    xor %r11, %r11           /* r11 = f (face counter) */
    
.face_loop:
    cmp %r12, %r11           /* f <= n? */
    jg .done
    
    /* Calculate array offsets */
    mov %r11, %rax
    imul $56, %rax           /* 7 * 8 = 56 bytes per cell state */
    
    mov %r11, %rcx
    add $1, %rcx
    imul $56, %rcx           /* offset for qm: 56*(f+1) */
    
    /* Load left state (qp side, cell f-1 right face) */
    movsd 0(%r14,%rax), %xmm0   /* rhoL */
    movsd 8(%r14,%rax), %xmm1   /* uL */
    movsd 16(%r14,%rax), %xmm2  /* vL */
    movsd 24(%r14,%rax), %xmm3  /* wL */
    movsd 32(%r14,%rax), %xmm4  /* pL */
    movsd 40(%r14,%rax), %xmm5  /* gammaL */
    movsd 48(%r14,%rax), %xmm6  /* EintL */
    
    /* Load right state (qm side, cell f left face) */
    movsd 0(%r13,%rcx), %xmm7   /* rhoR */
    movsd 8(%r13,%rcx), %xmm8   /* uR */
    movsd 16(%r13,%rcx), %xmm9  /* vR */
    movsd 24(%r13,%rcx), %xmm10 /* wR */
    movsd 32(%r13,%rcx), %xmm11 /* pR */
    movsd 40(%r13,%rcx), %xmm12 /* gammaR */
    movsd 48(%r13,%rcx), %xmm13 /* EintR */
    
    /* Store all states for later use */
    movsd %xmm0, -24(%rbp)   /* rhoL */
    movsd %xmm1, -32(%rbp)   /* uL */
    movsd %xmm2, -40(%rbp)   /* vL */
    movsd %xmm3, -48(%rbp)   /* wL */
    movsd %xmm4, -56(%rbp)   /* pL */
    movsd %xmm5, -64(%rbp)   /* gammaL */
    movsd %xmm6, -72(%rbp)   /* EintL */
    movsd %xmm7, -80(%rbp)   /* rhoR */
    movsd %xmm8, -88(%rbp)   /* uR */
    movsd %xmm9, -96(%rbp)   /* vR */
    movsd %xmm10, -104(%rbp) /* wR */
    movsd %xmm11, -112(%rbp) /* pR */
    movsd %xmm12, -120(%rbp) /* gammaR */
    movsd %xmm13, -128(%rbp) /* EintR */
    
    /* Check for tiny values */
    movsd -8(%rbp), %xmm14   /* tiny */
    xorpd %xmm15, %xmm15     /* 0.0 */
    
    /* Check if rhoL is in (0, tiny) */
    movsd -24(%rbp), %xmm0
    comisd %xmm15, %xmm0
    jbe .zero_flux           /* rhoL <= 0 */
    comisd %xmm14, %xmm0
    jb .rhoL_ok
    jmp .rhoL_check2
.rhoL_ok:
    jmp .rhoL_check2
.rhoL_check2:
    movsd -24(%rbp), %xmm0
    comisd %xmm14, %xmm0
    jae .rhoL_good
    comisd %xmm15, %xmm0
    jbe .rhoL_good
    jmp .zero_flux           /* rhoL in (0, tiny) */
.rhoL_good:
    
    /* Check if rhoR is in (0, tiny) */
    movsd -80(%rbp), %xmm0
    comisd %xmm15, %xmm0
    jbe .zero_flux
    comisd %xmm14, %xmm0
    jae .rhoR_good
    comisd %xmm15, %xmm0
    jbe .rhoR_good
    jmp .zero_flux
.rhoR_good:
    
    /* Check if pL is in (0, tiny) */
    movsd -56(%rbp), %xmm0
    comisd %xmm15, %xmm0
    jbe .zero_flux
    comisd %xmm14, %xmm0
    jae .pL_good
    comisd %xmm15, %xmm0
    jbe .pL_good
    jmp .zero_flux
.pL_good:
    
    /* Check if pR is in (0, tiny) */
    movsd -112(%rbp), %xmm0
    comisd %xmm15, %xmm0
    jbe .zero_flux
    comisd %xmm14, %xmm0
    jae .pR_good
    comisd %xmm15, %xmm0
    jbe .pR_good
    jmp .zero_flux
.pR_good:
    
    /* All checks passed - compute fluxes */
    
    /* Compute sound speeds */
    /* cL = sqrt(gammaL * pL / rhoL) */
    movsd -64(%rbp), %xmm0   /* gammaL */
    movsd -56(%rbp), %xmm1   /* pL */
    mulsd %xmm1, %xmm0       /* gammaL * pL */
    movsd -24(%rbp), %xmm1   /* rhoL */
    divsd %xmm1, %xmm0       /* gammaL * pL / rhoL */
    sqrtsd %xmm0, %xmm0      /* cL */
    movsd %xmm0, -136(%rbp)  /* store cL */
    
    /* cR = sqrt(gammaR * pR / rhoR) */
    movsd -120(%rbp), %xmm0  /* gammaR */
    movsd -112(%rbp), %xmm1  /* pR */
    mulsd %xmm1, %xmm0       /* gammaR * pR */
    movsd -80(%rbp), %xmm1   /* rhoR */
    divsd %xmm1, %xmm0       /* gammaR * pR / rhoR */
    sqrtsd %xmm0, %xmm0      /* cR */
    movsd %xmm0, -144(%rbp)  /* store cR */
    
    /* Compute total energies */
    /* EL = 0.5 * rhoL * (uL^2 + vL^2 + wL^2) + EintL */
    movsd -32(%rbp), %xmm0   /* uL */
    mulsd %xmm0, %xmm0       /* uL^2 */
    movsd -40(%rbp), %xmm1   /* vL */
    mulsd %xmm1, %xmm1       /* vL^2 */
    addsd %xmm1, %xmm0       /* uL^2 + vL^2 */
    movsd -48(%rbp), %xmm1   /* wL */
    mulsd %xmm1, %xmm1       /* wL^2 */
    addsd %xmm1, %xmm0       /* uL^2 + vL^2 + wL^2 */
    movsd -24(%rbp), %xmm1   /* rhoL */
    mulsd %xmm1, %xmm0       /* rhoL * (u^2 + v^2 + w^2) */
    mulsd .LC0(%rip), %xmm0  /* 0.5 * rhoL * (...) */
    movsd -72(%rbp), %xmm1   /* EintL */
    addsd %xmm1, %xmm0       /* EL */
    movsd %xmm0, -152(%rbp)  /* store EL */
    
    /* ER = 0.5 * rhoR * (uR^2 + vR^2 + wR^2) + EintR */
    movsd -88(%rbp), %xmm0   /* uR */
    mulsd %xmm0, %xmm0       /* uR^2 */
    movsd -96(%rbp), %xmm1   /* vR */
    mulsd %xmm1, %xmm1       /* vR^2 */
    addsd %xmm1, %xmm0       /* uR^2 + vR^2 */
    movsd -104(%rbp), %xmm1  /* wR */
    mulsd %xmm1, %xmm1       /* wR^2 */
    addsd %xmm1, %xmm0       /* uR^2 + vR^2 + wR^2 */
    movsd -80(%rbp), %xmm1   /* rhoR */
    mulsd %xmm1, %xmm0       /* rhoR * (u^2 + v^2 + w^2) */
    mulsd .LC0(%rip), %xmm0  /* 0.5 * rhoR * (...) */
    movsd -128(%rbp), %xmm1  /* EintR */
    addsd %xmm1, %xmm0       /* ER */
    movsd %xmm0, -160(%rbp)  /* store ER */
    
    /* Compute wave speeds */
    /* SL = min(uL - cL, uR - cR) */
    movsd -32(%rbp), %xmm0   /* uL */
    movsd -136(%rbp), %xmm1  /* cL */
    subsd %xmm1, %xmm0       /* uL - cL */
    
    movsd -88(%rbp), %xmm1   /* uR */
    movsd -144(%rbp), %xmm2  /* cR */
    subsd %xmm2, %xmm1       /* uR - cR */
    
    comisd %xmm1, %xmm0      /* compare (uL - cL) with (uR - cR) */
    jle .sl_is_first
    movsd %xmm1, %xmm0       /* use uR - cR */
.sl_is_first:
    movsd %xmm0, -168(%rbp)  /* SL */
    
    /* SR = max(uL + cL, uR + cR) */
    movsd -32(%rbp), %xmm0   /* uL */
    movsd -136(%rbp), %xmm1  /* cL */
    addsd %xmm1, %xmm0       /* uL + cL */
    
    movsd -88(%rbp), %xmm1   /* uR */
    movsd -144(%rbp), %xmm2  /* cR */
    addsd %xmm2, %xmm1       /* uR + cR */
    
    comisd %xmm1, %xmm0      /* compare (uL + cL) with (uR + cR) */
    jge .sr_is_first
    movsd %xmm1, %xmm0       /* use uR + cR */
.sr_is_first:
    movsd %xmm0, -176(%rbp)  /* SR */
    
    /* Compute conserved vectors and physical fluxes */
    /* UL and FL */
    movsd -24(%rbp), %xmm0   /* rhoL */
    movsd %xmm0, -184(%rbp)  /* UL[0] */
    
    movsd -32(%rbp), %xmm1   /* uL */
    movsd -160(%rbp), %xmm2  /* FL[0] = rhoL*uL */
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3       /* rhoL*uL */
    movsd %xmm3, -160(%rbp)  /* FL[0] */
    movsd %xmm3, -192(%rbp)  /* UL[1] */
    
    movsd -40(%rbp), %xmm2   /* vL */
    movsd %xmm0, %xmm3
    mulsd %xmm2, %xmm3       /* rhoL*vL */
    movsd %xmm3, -200(%rbp)  /* UL[2] */
    
    movsd -48(%rbp), %xmm2   /* wL */
    movsd %xmm0, %xmm3
    mulsd %xmm2, %xmm3       /* rhoL*wL */
    movsd %xmm3, -208(%rbp)  /* UL[3] */
    
    movsd -152(%rbp), %xmm2  /* EL */
    movsd %xmm2, -216(%rbp)  /* UL[4] */
    
    /* FL components */
    movsd -160(%rbp), %xmm0  /* rhoL*uL */
    movsd -32(%rbp), %xmm1   /* uL */
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2       /* rhoL*uL*uL */
    movsd -56(%rbp), %xmm3   /* pL */
    addsd %xmm3, %xmm2       /* rhoL*uL^2 + pL */
    movsd %xmm2, -136(%rbp)  /* FL[1] */
    
    movsd -40(%rbp), %xmm1   /* vL */
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2       /* rhoL*uL*vL */
    movsd %xmm2, -144(%rbp)  /* FL[2] */
    
    movsd -48(%rbp), %xmm1   /* wL */
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2       /* rhoL*uL*wL */
    movsd %xmm2, -128(%rbp)  /* FL[3] */
    
    movsd -152(%rbp), %xmm0  /* EL */
    movsd -56(%rbp), %xmm1   /* pL */
    addsd %xmm1, %xmm0       /* EL + pL */
    movsd -32(%rbp), %xmm1   /* uL */
    mulsd %xmm1, %xmm0       /* (EL+pL)*uL */
    movsd %xmm0, -120(%rbp)  /* FL[4] */
    
    /* UR and FR */
    movsd -80(%rbp), %xmm0   /* rhoR */
    movsd %xmm0, -224(%rbp)  /* UR[0] */
    
    movsd -88(%rbp), %xmm1   /* uR */
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3       /* rhoR*uR */
    movsd %xmm3, -64(%rbp)   /* FR[0] = rhoR*uR */
    movsd %xmm3, -232(%rbp)  /* UR[1] */
    
    movsd -96(%rbp), %xmm2   /* vR */
    movsd %xmm0, %xmm3
    mulsd %xmm2, %xmm3       /* rhoR*vR */
    movsd %xmm3, -240(%rbp)  /* UR[2] */
    
    movsd -104(%rbp), %xmm2  /* wR */
    movsd %xmm0, %xmm3
    mulsd %xmm2, %xmm3       /* rhoR*wR */
    movsd %xmm3, -248(%rbp)  /* UR[3] */
    
    movsd -160(%rbp), %xmm0  /* ER */
    movsd %xmm0, -256(%rbp)  /* UR[4] */
    
    /* FR components */
    movsd -64(%rbp), %xmm0   /* rhoR*uR */
    movsd -88(%rbp), %xmm1   /* uR */
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2       /* rhoR*uR*uR */
    movsd -112(%rbp), %xmm3  /* pR */
    addsd %xmm3, %xmm2       /* rhoR*uR^2 + pR */
    movsd %xmm2, -48(%rbp)   /* FR[1] */
    
    movsd -96(%rbp), %xmm1   /* vR */
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2       /* rhoR*uR*vR */
    movsd %xmm2, -40(%rbp)   /* FR[2] */
    
    movsd -104(%rbp), %xmm1  /* wR */
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2       /* rhoR*uR*wL */
    movsd %xmm2, -32(%rbp)   /* FR[3] */
    
    movsd -160(%rbp), %xmm0  /* ER */
    movsd -112(%rbp), %xmm1  /* pR */
    addsd %xmm1, %xmm0       /* ER + pR */
    movsd -88(%rbp), %xmm1   /* uR */
    mulsd %xmm1, %xmm0       /* (ER+pR)*uR */
    movsd %xmm0, -24(%rbp)   /* FR[4] */
    
    /* Check shock flag and decide solver */
    cmp $0, %rbx             /* hybrid != 0? */
    je .use_hllc
    
    /* Check shock flags */
    mov %r11, %rax
    mov %r11, %rcx
    add $1, %rcx
    cmp %r12, %rcx           /* f+1 <= n? */
    jg .no_shock_right
    
    mov (%r15,%r11,8), %rdx  /* shock[f] */
    cmp $0, %rdx
    jne .use_hlle
    
.no_shock_right:
    cmp $0, %r11             /* f > 0? */
    jle .use_hllc
    
    mov %r11, %rax
    sub $1, %rax
    mov (%r15,%rax,8), %rdx  /* shock[f-1] */
    cmp $0, %rdx
    jne .use_hlle
    
    jmp .use_hllc
    
.use_hlle:
    /* HLLE solver */
    movsd -168(%rbp), %xmm0  /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0      /* SL > 0? */
    jle .hlle_check_sr
    
    /* SL > 0: use left flux */
    movsd -160(%rbp), %xmm0  /* FL[0] */
    movsd -136(%rbp), %xmm1  /* FL[1] */
    movsd -144(%rbp), %xmm2  /* FL[2] */
    movsd -128(%rbp), %xmm3  /* FL[3] */
    movsd -120(%rbp), %xmm4  /* FL[4] */
    jmp .store_flux
    
.hlle_check_sr:
    movsd -176(%rbp), %xmm0  /* SR */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0      /* SR < 0? */
    jge .hlle_compute_middle
    
    /* SR < 0: use right flux */
    movsd -64(%rbp), %xmm0   /* FR[0] */
    movsd -48(%rbp), %xmm1   /* FR[1] */
    movsd -40(%rbp), %xmm2   /* FR[2] */
    movsd -32(%rbp), %xmm3   /* FR[3] */
    movsd -24(%rbp), %xmm4   /* FR[4] */
    jmp .store_flux
    
.hlle_compute_middle:
    /* Compute all 5 components of HLLE flux */
    movsd -168(%rbp), %xmm14 /* SL */
    movsd -176(%rbp), %xmm15 /* SR */
    
    movsd -160(%rbp), %xmm0  /* FL[0] */
    movsd -64(%rbp), %xmm1   /* FR[0] */
    
    movsd %xmm15, %xmm2
    mulsd %xmm0, %xmm2       /* SR * FL[0] */
    movsd %xmm14, %xmm3
    mulsd %xmm1, %xmm3       /* SL * FR[0] */
    subsd %xmm3, %xmm2       /* SR*FL[0] - SL*FR[0] */
    
    movsd -224(%rbp), %xmm3  /* UR[0] */
    movsd -184(%rbp), %xmm4  /* UL[0] */
    subsd %xmm4, %xmm3       /* UR[0] - UL[0] */
    movsd %xmm15, %xmm4
    mulsd %xmm14, %xmm4      /* SR * SL */
    mulsd %xmm4, %xmm3       /* SR*SL*(UR[0] - UL[0]) */
    addsd %xmm3, %xmm2       /* numerator */
    
    movsd %xmm15, %xmm3
    subsd %xmm14, %xmm3      /* SR - SL */
    divsd %xmm3, %xmm2       /* final flux[0] */
    movsd %xmm2, %xmm0
    
    /* Do same for components 1-4 */
    movsd -136(%rbp), %xmm1  /* FL[1] */
    movsd -48(%rbp), %xmm2   /* FR[1] */
    movsd %xmm15, %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm14, %xmm4
    mulsd %xmm2, %xmm4
    subsd %xmm4, %xmm3
    movsd -232(%rbp), %xmm4  /* UR[1] */
    movsd -192(%rbp), %xmm5  /* UL[1] */
    subsd %xmm5, %xmm4
    movsd %xmm15, %xmm5
    mulsd %xmm14, %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm15, %xmm4
    subsd %xmm14, %xmm4
    divsd %xmm4, %xmm3
    movsd %xmm3, %xmm1
    
    movsd -144(%rbp), %xmm2  /* FL[2] */
    movsd -40(%rbp), %xmm3   /* FR[2] */
    movsd %xmm15, %xmm4
    mulsd %xmm2, %xmm4
    movsd %xmm14, %xmm5
    mulsd %xmm3, %xmm5
    subsd %xmm5, %xmm4
    movsd -240(%rbp), %xmm5  /* UR[2] */
    movsd -200(%rbp), %xmm6  /* UL[2] */
    subsd %xmm6, %xmm5
    movsd %xmm15, %xmm6
    mulsd %xmm14, %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm15, %xmm5
    subsd %xmm14, %xmm5
    divsd %xmm5, %xmm4
    movsd %xmm4, %xmm2
    
    movsd -128(%rbp), %xmm3  /* FL[3] */
    movsd -32(%rbp), %xmm4   /* FR[3] */
    movsd %xmm15, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm14, %xmm6
    mulsd %xmm4, %xmm6
    subsd %xmm6, %xmm5
    movsd -248(%rbp), %xmm6  /* UR[3] */
    movsd -208(%rbp), %xmm7  /* UL[3] */
    subsd %xmm7, %xmm6
    movsd %xmm15, %xmm7
    mulsd %xmm14, %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm15, %xmm6
    subsd %xmm14, %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, %xmm3
    
    movsd -120(%rbp), %xmm4  /* FL[4] */
    movsd -24(%rbp), %xmm5   /* FR[4] */
    movsd %xmm15, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm14, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    movsd -256(%rbp), %xmm7  /* UR[4] */
    movsd -216(%rbp), %xmm8  /* UL[4] */
    subsd %xmm8, %xmm7
    movsd %xmm15, %xmm8
    mulsd %xmm14, %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm15, %xmm7
    subsd %xmm14, %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, %xmm4
    
    jmp .store_flux
    
.use_hllc:
    /* HLLC solver */
    movsd -168(%rbp), %xmm0  /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0      /* SL >= 0? */
    jl .hllc_compute_contact
    
    /* SL >= 0: use left flux */
    movsd -160(%rbp), %xmm0  /* FL[0] */
    movsd -136(%rbp), %xmm1  /* FL[1] */
    movsd -144(%rbp), %xmm2  /* FL[2] */
    movsd -128(%rbp), %xmm3  /* FL[3] */
    movsd -120(%rbp), %xmm4  /* FL[4] */
    jmp .store_flux
    
.hllc_compute_contact:
    /* Compute contact speed qs and pressure ps */
    /* qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    
    movsd -168(%rbp), %xmm8  /* SL */
    movsd -176(%rbp), %xmm9  /* SR */
    movsd -32(%rbp), %xmm10  /* uL */
    movsd -88(%rbp), %xmm11  /* uR */
    movsd -24(%rbp), %xmm12  /* rhoL */
    movsd -80(%rbp), %xmm13  /* rhoR */
    movsd -56(%rbp), %xmm14  /* pL */
    movsd -112(%rbp), %xmm15 /* pR */
    
    /* Compute SL - uL */
    movsd %xmm8, %xmm0
    subsd %xmm10, %xmm0      /* SL - uL */
    
    /* Compute rhoL * (SL - uL) */
    movsd %xmm12, %xmm1
    mulsd %xmm0, %xmm1       /* rhoL * (SL - uL) */
    
    /* Compute rhoL * uL * (SL - uL) */
    movsd %xmm1, %xmm2
    mulsd %xmm10, %xmm2      /* rhoL * uL * (SL - uL) */
    
    /* Compute SR - uR */
    movsd %xmm9, %xmm3
    subsd %xmm11, %xmm3      /* SR - uR */
    
    /* Compute rhoR * (SR - uR) */
    movsd %xmm13, %xmm4
    mulsd %xmm3, %xmm4       /* rhoR * (SR - uR) */
    
    /* Compute rhoR * uR * (SR - uR) */
    movsd %xmm4, %xmm5
    mulsd %xmm11, %xmm5      /* rhoR * uR * (SR - uR) */
    
    /* Numerator: rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR */
    movsd %xmm5, %xmm6
    subsd %xmm2, %xmm6       /* rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) */
    addsd %xmm14, %xmm6      /* + pL */
    subsd %xmm15, %xmm6      /* - pR */
    
    /* Denominator: rhoR*(SR-uR) - rhoL*(SL-uL) */
    movsd %xmm4, %xmm7
    subsd %xmm1, %xmm7       /* rhoR*(SR-uR) - rhoL*(SL-uL) */
    
    /* qs = numerator / denominator */
    divsd %xmm7, %xmm6
    movsd %xmm6, -264(%rbp)  /* qs */
    
    /* ps = rhoL * (SL - uL) * (qs - uL) + pL */
    movsd %xmm1, %xmm0       /* rhoL * (SL - uL) */
    movsd %xmm6, %xmm1       /* qs */
    subsd %xmm10, %xmm1      /* qs - uL */
    mulsd %xmm1, %xmm0       /* rhoL*(SL-uL)*(qs-uL) */
    addsd %xmm14, %xmm0      /* + pL */
    movsd %xmm0, -272(%rbp)  /* ps */
    
    /* Check qs >= 0 */
    movsd -264(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0      /* qs >= 0? */
    jge .hllc_use_left_star
    
    /* Check SR >= 0 */
    movsd -176(%rbp), %xmm0
    comisd %xmm1, %xmm0      /* SR >= 0? */
    jl .hllc_use_right_only
    
.hllc_use_right_star:
    /* Use right star state */
    movsd -176(%rbp), %xmm8  /* S = SR */
    movsd -88(%rbp), %xmm10  /* uR */
    movsd -80(%rbp), %xmm12  /* rhoR */
    movsd -112(%rbp), %xmm14 /* pR */
    movsd -160(%rbp), %xmm15 /* ER */
    movsd -64(%rbp), %xmm0   /* FR[0] */
    movsd -232(%rbp), %xmm1  /* UR[1] */
    movsd -96(%rbp), %xmm2   /* vR */
    movsd -104(%rbp), %xmm3  /* wR */
    jmp .hllc_compute_star
    
.hllc_use_left_star:
    /* Use left star state */
    movsd -168(%rbp), %xmm8  /* S = SL */
    movsd -32(%rbp), %xmm10  /* uL */
    movsd -24(%rbp), %xmm12  /* rhoL */
    movsd -56(%rbp), %xmm14  /* pL */
    movsd -152(%rbp), %xmm15 /* EL */
    movsd -160(%rbp), %xmm0  /* FL[0] */
    movsd -192(%rbp), %xmm1  /* UL[1] */
    movsd -40(%rbp), %xmm2   /* vL */
    movsd -48(%rbp), %xmm3   /* wL */
    
.hllc_compute_star:
    /* Compute r = (S - u) / (S - qs) */
    movsd -264(%rbp), %xmm4  /* qs */
    movsd %xmm8, %xmm5       /* S */
    subsd %xmm4, %xmm5       /* S - qs */
    movsd %xmm8, %xmm4       /* S */
    subsd %xmm10, %xmm4      /* S - u */
    divsd %xmm5, %xmm4       /* r */
    
    /* U*[0] = density * r */
    movsd %xmm12, %xmm5
    mulsd %xmm4, %xmm5       /* density * r */
    movsd %xmm5, -280(%rbp)  /* U*[0] */
    
    /* U*[1] = density * r * qs */
    movsd -264(%rbp), %xmm6  /* qs */
    mulsd %xmm5, %xmm6       /* density*r*qs */
    movsd %xmm6, -288(%rbp)  /* U*[1] */
    
    /* U*[2] = density * v * r */
    movsd %xmm2, %xmm6       /* v */
    mulsd %xmm5, %xmm6       /* density*v*r */
    movsd %xmm6, -296(%rbp)  /* U*[2] */
    
    /* U*[3] = density * w * r */
    movsd %xmm3, %xmm6       /* w */
    mulsd %xmm5, %xmm6       /* density*w*r */
    movsd %xmm6, -304(%rbp)  /* U*[3] */
    
    /* E* = E*r + (ps*qs - p*u)/(S-qs) */
    movsd %xmm15, %xmm6      /* E */
    mulsd %xmm4, %xmm6       /* E*r */
    
    movsd -272(%rbp), %xmm7  /* ps */
    movsd -264(%rbp), %xmm9  /* qs */
    mulsd %xmm9, %xmm7       /* ps*qs */
    
    movsd %xmm14, %xmm9      /* p */
    movsd %xmm10, %xmm11     /* u */
    mulsd %xmm11, %xmm9      /* p*u */
    subsd %xmm9, %xmm7       /* ps*qs - p*u */
    
    movsd %xmm8, %xmm9       /* S */
    movsd -264(%rbp), %xmm11 /* qs */
    subsd %xmm11, %xmm9      /* S - qs */
    divsd %xmm9, %xmm7       /* (ps*qs - p*u)/(S-qs) */
    addsd %xmm7, %xmm6       /* E* */
    movsd %xmm6, -312(%rbp)  /* U*[4] */
    
    /* Now compute flux = F + S * (U* - U) */
    movsd %xmm0, %xmm0       /* F[0] already computed */
    
    /* Flux[0] = F[0] + S * (U*[0] - U[0]) */
    movsd -280(%rbp), %xmm1  /* U*[0] */
    movsd %xmm12, %xmm2      /* density */
    subsd %xmm2, %xmm1       /* U*[0] - U[0] */
    movsd %xmm8, %xmm2       /* S */
    mulsd %xmm2, %xmm1       /* S * (U*[0] - U[0]) */
    addsd %xmm1, %xmm0       /* Flux[0] */
    
    /* Flux[1] = F[1] + S * (U*[1] - U[1]) */
    movsd -288(%rbp), %xmm2  /* U*[1] */
    subsd %xmm1, %xmm2       /* U*[1] - U[1] */
    movsd %xmm8, %xmm3       /* S */
    mulsd %xmm3, %xmm2       /* S * (U*[1] - U[1]) */
    
    /* Get appropriate F[1] - check if S is SR or SL */
    movsd -176(%rbp), %xmm13 /* SR */
    comisd %xmm8, %xmm13     /* SR vs S */
    jne .hllc_use_fl1
    movsd -48(%rbp), %xmm3   /* FR[1] */
    jmp .hllc_continue_f1
.hllc_use_fl1:
    movsd -136(%rbp), %xmm3  /* FL[1] */
.hllc_continue_f1:
    addsd %xmm3, %xmm2       /* Flux[1] */
    movsd %xmm2, %xmm1
    
    /* Flux[2] and [3] similarly */
    movsd -296(%rbp), %xmm2  /* U*[2] */
    movsd -176(%rbp), %xmm13 /* SR */
    comisd %xmm8, %xmm13     /* SR vs S */
    jne .hllc_use_fl23
    movsd -40(%rbp), %xmm3   /* FR[2] */
    movsd -32(%rbp), %xmm4   /* FR[3] */
    jmp .hllc_continue_f23
.hllc_use_fl23:
    movsd -144(%rbp), %xmm3  /* FL[2] */
    movsd -128(%rbp), %xmm4  /* FL[3] */
.hllc_continue_f23:
    movsd -296(%rbp), %xmm5  /* U*[2] */
    movsd -240(%rbp), %xmm6  /* U[2] */
    subsd %xmm6, %xmm5
    movsd %xmm8, %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm3, %xmm2
    
    movsd -304(%rbp), %xmm5  /* U*[3] */
    movsd -248(%rbp), %xmm6  /* U[3] */
    subsd %xmm6, %xmm5
    movsd %xmm8, %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, %xmm3
    
    /* Flux[4] */
    movsd -312(%rbp), %xmm5  /* U*[4] */
    movsd -256(%rbp), %xmm6  /* U[4] */
    subsd %xmm6, %xmm5
    movsd %xmm8, %xmm6
    mulsd %xmm6, %xmm5
    
    movsd -176(%rbp), %xmm13 /* SR */
    comisd %xmm8, %xmm13     /* SR vs S */
    jne .hllc_use_fl4
    movsd -24(%rbp), %xmm6   /* FR[4] */
    jmp .hllc_continue_f4
.hllc_use_fl4:
    movsd -120(%rbp), %xmm6  /* FL[4] */
.hllc_continue_f4:
    addsd %xmm5, %xmm6
    movsd %xmm6, %xmm4
    
    jmp .store_flux
    
.hllc_use_right_only:
    /* SR < 0: use right flux */
    movsd -64(%rbp), %xmm0   /* FR[0] */
    movsd -48(%rbp), %xmm1   /* FR[1] */
    movsd -40(%rbp), %xmm2   /* FR[2] */
    movsd -32(%rbp), %xmm3   /* FR[3] */
    movsd -24(%rbp), %xmm4   /* FR[4] */
    
.store_flux:
    /* Store flux[5*f+0..4] = xmm0, xmm1, xmm2, xmm3, xmm4 */
    mov %r11, %rax
    imul $40, %rax           /* 5 * 8 = 40 bytes per face flux */
    
    movsd %xmm0, (%r10,%rax)     /* flux[5*f+0] */
    movsd %xmm1, 8(%r10,%rax)    /* flux[5*f+1] */
    movsd %xmm2, 16(%r10,%rax)   /* flux[5*f+2] */
    movsd %xmm3, 24(%r10,%rax)   /* flux[5*f+3] */
    movsd %xmm4, 32(%r10,%rax)   /* flux[5*f+4] */
    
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
    add $512, %rsp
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
