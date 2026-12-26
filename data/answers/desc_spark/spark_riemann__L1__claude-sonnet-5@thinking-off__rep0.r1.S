/* spark_riemann: HLLE/HLLC Riemann solver, x86-64 SysV, AT&T syntax */
.text
.globl spark_riemann
.type spark_riemann,@function

/*
void spark_riemann(long n, const double *qm, const double *qp,
                    const long *shock, long hybrid, double tiny,
                    double *flux)

Args (SysV):
  rdi = n
  rsi = qm
  rdx = qp
  rcx = shock
  r8  = hybrid
  xmm0 = tiny
  r9  = flux

We loop f = 0..n (inclusive), that's n+1 faces.
For face f:
  L = qp[f-1]  -> qp + 7*(f-1+1) = qp + 7*f
  R = qm[f]    -> qm + 7*(f+1)
  shock[f-1] -> shock + (f-1+1) = shock + f
  shock[f]   -> shock + (f+1)
*/

.equ ST_RHO, 0
.equ ST_U,   8
.equ ST_V,   16
.equ ST_W,   24
.equ ST_P,   32
.equ ST_G,   40
.equ ST_RE,  48

.p2align 4
spark_riemann:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi
    push %rsi
    push %rdx
    push %rcx
    push %r8
    push %r9
    sub $8, %rsp          /* align stack; also store tiny */

    /* save tiny on stack */
    movsd %xmm0, 8(%rsp)

    /* reload args into registers we'll use throughout the loop */
    mov 56(%rsp), %rdi    /* n */
    mov 48(%rsp), %rsi    /* qm */
    mov 40(%rsp), %rdx    /* qp */
    mov 32(%rsp), %rcx    /* shock */
    mov 24(%rsp), %r8     /* hybrid */
    mov 16(%rsp), %r9     /* flux */

    xor %r10, %r10        /* f = 0 */

.Lface_loop:
    cmp %r10, %rdi
    jl .Lface_done        /* if f > n, done (loop while f <= n) */

    /* compute L pointer = qp + 7*f*8 */
    mov %r10, %r11
    imul $56, %r11, %r11
    lea (%rdx, %r11), %r12   /* L pointer */

    /* R pointer = qm + 7*(f+1)*8 */
    lea 1(%r10), %r13
    imul $56, %r13, %r13
    lea (%rsi, %r13), %r14   /* R pointer */

    /* tiny check: for each of rho_L,rho_R,p_L,p_R: val>0 && val<tiny */
    movsd 8(%rsp), %xmm15   /* tiny */
    xorpd %xmm7, %xmm7
    xor %eax, %eax          /* flag accumulator */

    movsd ST_RHO(%r12), %xmm0   /* rho_L */
    comisd %xmm7, %xmm0
    jbe .Lchk1
    comisd %xmm0, %xmm15
    jbe .Lchk1
    mov $1, %eax
.Lchk1:
    test %eax, %eax
    jnz .Lzero_flux

    movsd ST_RHO(%r14), %xmm0   /* rho_R */
    comisd %xmm7, %xmm0
    jbe .Lchk2
    comisd %xmm0, %xmm15
    jbe .Lchk2
    mov $1, %eax
.Lchk2:
    test %eax, %eax
    jnz .Lzero_flux

    movsd ST_P(%r12), %xmm0     /* p_L */
    comisd %xmm7, %xmm0
    jbe .Lchk3
    comisd %xmm0, %xmm15
    jbe .Lchk3
    mov $1, %eax
.Lchk3:
    test %eax, %eax
    jnz .Lzero_flux

    movsd ST_P(%r14), %xmm0     /* p_R */
    comisd %xmm7, %xmm0
    jbe .Lchk4
    comisd %xmm0, %xmm15
    jbe .Lchk4
    mov $1, %eax
.Lchk4:
    test %eax, %eax
    jnz .Lzero_flux

    jmp .Lstate_recompute

.Lzero_flux:
    /* flux[5*f + 0..4] = 0 */
    mov %r10, %rax
    imul $40, %rax, %rax
    lea (%r9, %rax), %rbx
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rbx)
    movsd %xmm0, 8(%rbx)
    movsd %xmm0, 16(%rbx)
    movsd %xmm0, 24(%rbx)
    movsd %xmm0, 32(%rbx)
    jmp .Lnext_face

.Lstate_recompute:
    /* Scratch memory layout on stack:
       0: rhoL,8:uL,16:vL,24:wL,32:pL,40:gL,48:reL
       56: rhoR,64:uR,72:vR,80:wR,88:pR,96:gR,104:reR
       112: cL,120:cR,128:SL,136:SR
       144: EL,152:ER
       160: UL(40) ->160..200
       200: FL(40) ->200..240
       240: UR(40) ->240..280
       280: FR(40) ->280..320
       320: qs, 328: ps
       Total 336 bytes.
    */
    sub $336, %rsp

    movsd ST_RHO(%r12), %xmm0
    movsd %xmm0, 0(%rsp)
    movsd ST_U(%r12), %xmm0
    movsd %xmm0, 8(%rsp)
    movsd ST_V(%r12), %xmm0
    movsd %xmm0, 16(%rsp)
    movsd ST_W(%r12), %xmm0
    movsd %xmm0, 24(%rsp)
    movsd ST_P(%r12), %xmm0
    movsd %xmm0, 32(%rsp)
    movsd ST_G(%r12), %xmm0
    movsd %xmm0, 40(%rsp)
    movsd ST_RE(%r12), %xmm0
    movsd %xmm0, 48(%rsp)

    movsd ST_RHO(%r14), %xmm0
    movsd %xmm0, 56(%rsp)
    movsd ST_U(%r14), %xmm0
    movsd %xmm0, 64(%rsp)
    movsd ST_V(%r14), %xmm0
    movsd %xmm0, 72(%rsp)
    movsd ST_W(%r14), %xmm0
    movsd %xmm0, 80(%rsp)
    movsd ST_P(%r14), %xmm0
    movsd %xmm0, 88(%rsp)
    movsd ST_G(%r14), %xmm0
    movsd %xmm0, 96(%rsp)
    movsd ST_RE(%r14), %xmm0
    movsd %xmm0, 104(%rsp)

    /* c_L = sqrt(gL*pL/rhoL) */
    movsd 40(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    divsd 0(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 112(%rsp)

    movsd 96(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    divsd 56(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%rsp)

    /* SL = min(uL-cL, uR-cR) */
    movsd 8(%rsp), %xmm0
    subsd 112(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    subsd 120(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 128(%rsp)

    /* SR = max(uL+cL, uR+cR) */
    movsd 8(%rsp), %xmm0
    addsd 112(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    addsd 120(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 136(%rsp)

    /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + reL */
    movsd 8(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 0(%rsp), %xmm0
    mulsd .LC_half(%rip), %xmm0
    addsd 48(%rsp), %xmm0
    movsd %xmm0, 144(%rsp)

    movsd 64(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 56(%rsp), %xmm0
    mulsd .LC_half(%rip), %xmm0
    addsd 104(%rsp), %xmm0
    movsd %xmm0, 152(%rsp)

    /* UL = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL) */
    movsd 0(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)
    movsd 0(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)
    movsd 0(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    movsd 0(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)

    /* FL = (rhoL*uL, rhoL*uL*uL+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL) */
    movsd 168(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)
    movsd 168(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    movsd 168(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)
    movsd 168(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)
    movsd 144(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)

    /* UR */
    movsd 56(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 248(%rsp)
    movsd 56(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 256(%rsp)
    movsd 56(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)

    /* FR */
    movsd 248(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)
    movsd 248(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    addsd 88(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)
    movsd 248(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 296(%rsp)
    movsd 248(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 304(%rsp)
    movsd 152(%rsp), %xmm0
    addsd 88(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 312(%rsp)

    /* decide hybrid shock condition */
    mov %r8, %rax
    test %rax, %rax
    jz .Lhllc

    /* shock[f-1] = shock + f*8 ; shock[f] = shock + (f+1)*8 */
    mov (%rcx, %r10, 8), %rax
    lea 1(%r10), %rbx
    mov (%rcx, %rbx, 8), %rbx
    or %rbx, %rax
    jz .Lhllc

    /* HLLE */
    movsd 128(%rsp), %xmm0   /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lhlle_FL

    movsd 136(%rsp), %xmm0   /* SR */
    comisd %xmm0, %xmm1      /* compare 0 vs SR : want SR<0 => 0>SR */
    ja .Lhlle_FR

    /* general case: F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd 136(%rsp), %xmm15  /* SR */
    movsd 128(%rsp), %xmm14  /* SL */
    movsd %xmm15, %xmm13
    subsd %xmm14, %xmm13      /* denom = SR - SL */
    mov %r10, %rax
    imul $40, %rax, %rax
    lea (%r9, %rax), %rbx     /* flux dest */

    mov $0, %r15
.Lhlle_comp_loop:
    movsd 200(%rsp,%r15,8), %xmm0   /* FL[i] */
    mulsd %xmm15, %xmm0              /* SR*FL */
    movsd 280(%rsp,%r15,8), %xmm1   /* FR[i] */
    mulsd %xmm14, %xmm1              /* SL*FR */
    subsd %xmm1, %xmm0               /* SR*FL - SL*FR */
    movsd 240(%rsp,%r15,8), %xmm2   /* UR[i] */
    subsd 160(%rsp,%r15,8), %xmm2   /* UR - UL */
    mulsd %xmm15, %xmm2
    mulsd %xmm14, %xmm2              /* SR*SL*(UR-UL) */
    addsd %xmm2, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, (%rbx,%r15,8)
    inc %r15
    cmp $5, %r15
    jl .Lhlle_comp_loop
    jmp .Lstore_done

.Lhlle_FL:
    mov %r10, %rax
    imul $40, %rax, %rax
    lea (%r9, %rax), %rbx
    mov $0, %r15
.Lcopy_fl1:
    movsd 200(%rsp,%r15,8), %xmm0
    movsd %xmm0, (%rbx,%r15,8)
    inc %r15
    cmp $5, %r15
    jl .Lcopy_fl1
    jmp .Lstore_done

.Lhlle_FR:
    mov %r10, %rax
    imul $40, %rax, %rax
    lea (%r9, %rax), %rbx
    mov $0, %r15
.Lcopy_fr1:
    movsd 280(%rsp,%r15,8), %xmm0
    movsd %xmm0, (%rbx,%r15,8)
    inc %r15
    cmp $5, %r15
    jl .Lcopy_fr1
    jmp .Lstore_done

.Lhllc:
    movsd 128(%rsp), %xmm0   /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lhllc_FL   /* SL >= 0 */

    /* compute qs */
    /* num = rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR */
    movsd 136(%rsp), %xmm0   /* SR */
    subsd 64(%rsp), %xmm0    /* SR - uR */
    movsd 56(%rsp), %xmm1    /* rhoR */
    mulsd 64(%rsp), %xmm1    /* rhoR*uR */
    mulsd %xmm0, %xmm1       /* rhoR*uR*(SR-uR) */

    movsd 128(%rsp), %xmm2   /* SL */
    subsd 8(%rsp), %xmm2     /* SL - uL */
    movsd 0(%rsp), %xmm3     /* rhoL */
    mulsd 8(%rsp), %xmm3     /* rhoL*uL */
    mulsd %xmm2, %xmm3       /* rhoL*uL*(SL-uL) */

    subsd %xmm3, %xmm1       /* term1 - term2 */
    addsd 32(%rsp), %xmm1    /* + pL */
    subsd 88(%rsp), %xmm1    /* - pR  => numerator */

    /* denom = rhoR*(SR-uR) - rhoL*(SL-uL) */
    movsd 136(%rsp), %xmm4
    subsd 64(%rsp), %xmm4
    mulsd 56(%rsp), %xmm4     /* rhoR*(SR-uR) */

    movsd 128(%rsp), %xmm5
    subsd 8(%rsp), %xmm5
    mulsd 0(%rsp), %xmm5      /* rhoL*(SL-uL) */

    subsd %xmm5, %xmm4        /* denom */
    divsd %xmm4, %xmm1        /* qs */
    movsd %xmm1, 320(%rsp)    /* store qs at offset 320 */

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    movsd 320(%rsp), %xmm0   /* qs */
    subsd 8(%rsp), %xmm0     /* qs - uL */
    /* rhoL*(SL-uL) already in xmm5 */
    mulsd %xmm5, %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 328(%rsp)   /* ps */

    /* decide K and S */
    movsd 320(%rsp), %xmm0   /* qs */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lhllc_useL

    movsd 136(%rsp), %xmm0   /* SR */
    comisd %xmm1, %xmm0
    jae .Lhllc_useR

    /* else F <- F_R */
    jmp .Lhllc_FR

.Lhllc_useL:
    /* K = L, S = SL ; base offsets: state=0, U=160, F=200 */
    mov $0, %r13           /* state base */
    mov $160, %rbx         /* U base */
    mov $200, %r15         /* F base */
    movsd 128(%rsp), %xmm6 /* S = SL */
    jmp .Lhllc_cont

.Lhllc_useR:
    mov $56, %r13
    mov $240, %rbx
    mov $280, %r15
    movsd 136(%rsp), %xmm6 /* S = SR */
    jmp .Lhllc_cont

.Lhllc_cont:
    /* state base offset in r13; U base in rbx; F base in r15; S in xmm6 */
    movsd %xmm6, %xmm8
    subsd 8(%rsp,%r13), %xmm8    /* S - uK */

    movsd %xmm6, %xmm7
    subsd 320(%rsp), %xmm7       /* d = S - qs */

    movsd 0(%rsp,%r13), %xmm9    /* rhoK */
    movsd %xmm9, %xmm10
    mulsd %xmm8, %xmm10          /* rhoK*(S-uK) */
    movsd %xmm10, %xmm11
    divsd %xmm7, %xmm11          /* rhoK*(S-uK)/d = Us0 */

    /* Us components */
    movsd %xmm11, %xmm12          /* Us0 */
    movsd 320(%rsp), %xmm13       /* qs */
    movsd %xmm12, %xmm1
    mulsd %xmm13, %xmm1           /* Us1 = Us0*qs */

    movsd 16(%rsp,%r13), %xmm2   /* vK */
    mulsd %xmm9, %xmm2             /* rhoK*vK */
    mulsd %xmm8, %xmm2              /* *(S-uK) */
    divsd %xmm7, %xmm2              /* Us2 */

    movsd 24(%rsp,%r13), %xmm3   /* wK */
    mulsd %xmm9, %xmm3
    mulsd %xmm8, %xmm3
    divsd %xmm7, %xmm3              /* Us3 */

    /* Us4 = EK*(S-uK)/d + (ps*qs - pK*uK)/d */
    cmp $0, %r13
    je .Luse_EL
    movsd 152(%rsp), %xmm4
    jmp .Lgot_E
.Luse_EL:
    movsd 144(%rsp), %xmm4
.Lgot_E:
    mulsd %xmm8, %xmm4
    divsd %xmm7, %xmm4             /* EK*(S-uK)/d */

    movsd 328(%rsp), %xmm5        /* ps */
    mulsd %xmm13, %xmm5            /* ps*qs */
    movsd 32(%rsp,%r13), %xmm14   /* pK */
    movsd 8(%rsp,%r13), %xmm15    /* uK */
    mulsd %xmm14, %xmm15           /* pK*uK */
    subsd %xmm15, %xmm5            /* ps*qs - pK*uK */
    divsd %xmm7, %xmm5             /* /d */
    addsd %xmm5, %xmm4              /* Us4 */

    /* Now compute F = F_K + S*(Us - U_K), store into flux */
    mov %r10, %rdx
    imul $40, %rdx, %rdx
    lea (%r9, %rdx), %rdx          /* flux dest ptr ; rdx reused, safe */

    /* component 0 */
    movsd %xmm12, %xmm0           /* Us0 */
    subsd 0(%rsp,%rbx), %xmm0     /* Us0 - U_K0 */
    mulsd %xmm6, %xmm0             /* S*(...) */
    addsd 0(%rsp,%r15), %xmm0     /* + F_K0 */
    movsd %xmm0, 0(%rdx)

    movsd %xmm1, %xmm0            /* Us1 */
    subsd 8(%rsp,%rbx), %xmm0
    mulsd %xmm6, %xmm0
    addsd 8(%rsp,%r15), %xmm0
    movsd %xmm0, 8(%rdx)

    movsd %xmm2, %xmm0
    subsd 16(%rsp,%rbx), %xmm0
    mulsd %xmm6, %xmm0
    addsd 16(%rsp,%r15), %xmm0
    movsd %xmm0, 16(%rdx)

    movsd %xmm3, %xmm0
    subsd 24(%rsp,%rbx), %xmm0
    mulsd %xmm6, %xmm0
    addsd 24(%rsp,%r15), %xmm0
    movsd %xmm0, 24(%rdx)

    movsd %xmm4, %xmm0
    subsd 32(%rsp,%rbx), %xmm0
    mulsd %xmm6, %xmm0
    addsd 32(%rsp,%r15), %xmm0
    movsd %xmm0, 32(%rdx)

    jmp .Lstore_done

.Lhllc_FL:
    mov %r10, %rax
    imul $40, %rax, %rax
    lea (%r9, %rax), %rbx
    mov $0, %r15
.Lcopy_hfl:
    movsd 200(%rsp,%r15,8), %xmm0
    movsd %xmm0, (%rbx,%r15,8)
    inc %r15
    cmp $5, %r15
    jl .Lcopy_hfl
    jmp .Lstore_done

.Lhllc_FR:
    mov %r10, %rax
    imul $40, %rax, %rax
    lea (%r9, %rax), %rbx
    mov $0, %r15
.Lcopy_hfr:
    movsd 280(%rsp,%r15,8), %xmm0
    movsd %xmm0, (%rbx,%r15,8)
    inc %r15
    cmp $5, %r15
    jl .Lcopy_hfr
    jmp .Lstore_done

.Lstore_done:
    add $336, %rsp

.Lnext_face:
    inc %r10
    jmp .Lface_loop

.Lface_done:
    add $8, %rsp
    pop %r9
    pop %r8
    pop %rcx
    pop %rdx
    pop %rsi
    pop %rdi
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.Lend_spark_riemann:
.size spark_riemann, .Lend_spark_riemann-spark_riemann

.section .rodata
.align 8
.LC_half:
    .quad 0x3FE0000000000000   /* 0.5 */
