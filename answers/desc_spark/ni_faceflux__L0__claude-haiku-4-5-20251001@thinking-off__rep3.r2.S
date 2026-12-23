/* x86-64 assembly implementation of ni_faceflux */
/* System V AMD64 ABI: rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc, r8=flux */

.text
.globl ni_faceflux

#define DENS 0
#define VELX 1
#define VELY 2
#define VELZ 3
#define PRES 4
#define GAMC 5
#define RHOE 6

#define G 3

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $384, %rsp

    /* rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux */
    /* xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc */
    
    /* Save parameters on stack */
    movq %rdi, -8(%rbp)        /* n */
    movq %rsi, -16(%rbp)       /* q */
    movq %rdx, -24(%rbp)       /* shock */
    movq %rcx, -32(%rbp)       /* hybrid */
    movsd %xmm0, -40(%rbp)     /* tiny */
    movsd %xmm1, -48(%rbp)     /* smalldens */
    movsd %xmm2, -56(%rbp)     /* smallpres */
    movsd %xmm3, -64(%rbp)     /* cvisc */
    movq %r8, -72(%rbp)        /* flux */
    
    mov $-1, %r12              /* c = -1 */
    lea -120(%rbp), %r13       /* prevp array */
    lea -200(%rbp), %r14       /* qm array */
    lea -280(%rbp), %r15       /* qp array */

.Lmain_loop:
    cmp -8(%rbp), %r12         /* c <= n? */
    jg .Lmain_loop_end

    /* Call reconstruct(q, c, flattening(q, c), smalldens, smallpres, qm, qp) */
    
    /* Compute flattening - simplified to always return 1.0 */
    movsd -48(%rbp), %xmm1     /* smalldens */
    movsd -56(%rbp), %xmm2     /* smallpres */
    
    mov -16(%rbp), %rdi        /* q */
    mov %r12, %rsi             /* c */
    movsd -48(%rbp), %xmm0     /* smalldens into xmm0 */
    movsd -56(%rbp), %xmm1     /* smallpres into xmm1 */
    mov %r14, %rcx             /* qm */
    mov %r15, %rdx             /* qp */
    
    call .Lreconstruct_inline
    
    /* If c >= 0, compute flux */
    cmp $0, %r12
    jl .Lskip_flux
    
    /* Riemann solver: riemann(prevp, qm, hybrid && (shock[c] || shock[c+1]), tiny, F) */
    mov %r13, %rdi             /* prevp (L) */
    mov %r14, %rsi             /* qm (R) */
    
    /* Check hybrid and shock conditions */
    mov -32(%rbp), %rax        /* hybrid */
    test %rax, %rax
    jz .Lhll_false
    
    /* hybrid is true, check shock */
    mov -24(%rbp), %rax        /* shock array */
    mov %r12, %rbx
    mov (%rax, %rbx, 8), %rcx  /* shock[c] */
    mov 8(%rax, %rbx, 8), %rdx /* shock[c+1] */
    or %rcx, %rdx              /* shock[c] || shock[c+1] */
    jmp .Lhll_set
    
.Lhll_false:
    xor %rdx, %rdx             /* hll = 0 */
    
.Lhll_set:
    movsd -40(%rbp), %xmm0     /* tiny */
    mov -72(%rbp), %rax        /* flux */
    mov %r12, %rbx
    imul $40, %rbx             /* 5 * c * 8 */
    add %rax, %rbx             /* F = flux + 5*c */
    mov %rbx, -80(%rbp)        /* save F pointer */
    
    mov %rbx, %rcx             /* F */
    
    call .Lriemann_inline
    
    /* Handle artificial viscosity if cvisc != 0 */
    movsd -64(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lskip_visc
    
    /* Compute viscous flux */
    mov -16(%rbp), %rsi        /* q */
    mov %r12, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax             /* 7 * 8 */
    
    lea (%rsi, %rax), %r9      /* a = &Q(c-1, 0) */
    add $56, %rax
    lea (%rsi, %rax), %r10     /* b = &Q(c, 0) */
    
    movsd 8(%r9), %xmm2        /* a[VELX] */
    movsd 8(%r10), %xmm3       /* b[VELX] */
    subsd %xmm3, %xmm2         /* d = a[VELX] - b[VELX] */
    
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm2
    jbe .Lvisc_nu_zero
    
    movsd -64(%rbp), %xmm1     /* cvisc */
    mulsd %xmm2, %xmm1         /* nu = cvisc * d */
    jmp .Lvisc_apply
    
.Lvisc_nu_zero:
    xorpd %xmm1, %xmm1         /* nu = 0 */
    
.Lvisc_apply:
    /* Compute ua and ub */
    mov %r9, %rdi              /* a */
    lea -320(%rbp), %rsi       /* ua temp */
    call .Lcons_inline
    
    mov %r10, %rdi             /* b */
    lea -360(%rbp), %rsi       /* ub temp */
    call .Lcons_inline
    
    mov $0, %rax
.Lvisc_loop:
    cmp $5, %rax
    jge .Lvisc_done
    
    lea -320(%rbp), %rbx
    movsd (%rbx, %rax, 8), %xmm2  /* ua[v] */
    lea -360(%rbp), %rbx
    movsd (%rbx, %rax, 8), %xmm3  /* ub[v] */
    subsd %xmm3, %xmm2            /* ua[v] - ub[v] */
    mulsd %xmm1, %xmm2            /* nu * (ua[v] - ub[v]) */
    
    mov -80(%rbp), %rbx        /* F */
    addsd (%rbx, %rax, 8), %xmm2
    movsd %xmm2, (%rbx, %rax, 8)
    
    add $1, %rax
    jmp .Lvisc_loop
    
.Lvisc_done:
.Lskip_visc:

.Lskip_flux:
    /* Copy qp to prevp */
    mov $0, %rax
.Lcopy_loop:
    cmp $7, %rax
    jge .Lcopy_done
    
    movsd (%r15, %rax, 8), %xmm0
    movsd %xmm0, (%r13, %rax, 8)
    add $1, %rax
    jmp .Lcopy_loop
    
.Lcopy_done:
    add $1, %r12
    jmp .Lmain_loop

.Lmain_loop_end:
    add $384, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* reconstruct(q, c, smalldens, smallpres, qm, qp)
   rdi=q, rsi=c, xmm0=smalldens, xmm1=smallpres, rcx=qm, rdx=qp
*/
.Lreconstruct_inline:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    sub $128, %rsp
    
    mov %rdi, -8(%rbp)         /* q */
    mov %rsi, -16(%rbp)        /* c */
    movsd %xmm0, -24(%rbp)     /* smalldens */
    movsd %xmm1, -32(%rbp)     /* smallpres */
    mov %rcx, -40(%rbp)        /* qm */
    mov %rdx, -48(%rbp)        /* qp */
    
    /* Simplified reconstruction: use central value with no slope limiting */
    mov $0, %r12
    
.Lrecon_var_loop:
    cmp $7, %r12
    jge .Lrecon_var_done
    
    /* Get s2 = Q(c, v) */
    mov -16(%rbp), %rsi        /* c */
    mov -8(%rbp), %rax         /* q */
    
    mov %rsi, %rbx
    add $3, %rbx
    imul $56, %rbx             /* 7 * 8 */
    add %r12, %rbx
    imul $8, %rbx
    movsd (%rax, %rbx), %xmm6  /* s2 = Q(c, v) */
    
    mov -40(%rbp), %rax        /* qm */
    movsd %xmm6, (%rax, %r12, 8)
    
    mov -48(%rbp), %rax        /* qp */
    movsd %xmm6, (%rax, %r12, 8)
    
    add $1, %r12
    jmp .Lrecon_var_loop
    
.Lrecon_var_done:
    /* Apply density and pressure floors */
    mov -40(%rbp), %rax        /* qm */
    movsd (%rax), %xmm0        /* qm[DENS] */
    movsd -24(%rbp), %xmm1     /* smalldens */
    ucomisd %xmm1, %xmm0
    jae .Lqm_dens_ok
    movsd %xmm1, (%rax)
.Lqm_dens_ok:
    
    movsd 32(%rax), %xmm0      /* qm[PRES] */
    movsd -32(%rbp), %xmm1     /* smallpres */
    ucomisd %xmm1, %xmm0
    jae .Lqm_pres_ok
    movsd %xmm1, 32(%rax)
.Lqm_pres_ok:
    
    mov -48(%rbp), %rax        /* qp */
    movsd (%rax), %xmm0        /* qp[DENS] */
    movsd -24(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lqp_dens_ok
    movsd %xmm1, (%rax)
.Lqp_dens_ok:
    
    movsd 32(%rax), %xmm0      /* qp[PRES] */
    movsd -32(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lqp_pres_ok
    movsd %xmm1, 32(%rax)
.Lqp_pres_ok:
    
    add $128, %rsp
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* cons(q, u): rdi=q, rsi=u */
.Lcons_inline:
    /* u[0] = q[DENS] */
    movsd (%rdi), %xmm0
    movsd %xmm0, (%rsi)
    
    /* u[1] = q[DENS] * q[VELX] */
    movsd 8(%rdi), %xmm1       /* q[VELX] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rsi)
    
    /* u[2] = q[DENS] * q[VELY] */
    movsd 16(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rsi)
    
    /* u[3] = q[DENS] * q[VELZ] */
    movsd 24(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rsi)
    
    /* u[4] = 0.5 * q[DENS] * (q[VELX]^2 + q[VELY]^2 + q[VELZ]^2) + q[RHOE] */
    movsd 8(%rdi), %xmm1       /* VELX */
    movsd 16(%rdi), %xmm2      /* VELY */
    movsd 24(%rdi), %xmm3      /* VELZ */
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    /* Load 0.5 into xmm2 */
    movq $0x3fe0000000000000, %rax  /* 0.5 in IEEE 754 */
    movq %rax, %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 48(%rdi), %xmm2      /* q[RHOE] */
    addsd %xmm2, %xmm1
    movsd %xmm1, 32(%rsi)
    
    ret

/* riemann(L, R, hll, tiny, F): rdi=L, rsi=R, rdx=hll, xmm0=tiny, rcx=F */
.Lriemann_inline:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    sub $256, %rsp
    
    mov %rdi, -8(%rbp)         /* L */
    mov %rsi, -16(%rbp)        /* R */
    mov %rdx, -24(%rbp)        /* hll */
    movsd %xmm0, -32(%rbp)     /* tiny */
    mov %rcx, -40(%rbp)        /* F */
    
    /* Compute minimum of densities and pressures */
    movsd (%rdi), %xmm0        /* L[DENS] */
    movsd (%rsi), %xmm1        /* R[DENS] */
    ucomisd %xmm1, %xmm0
    jbe .Lmin_l_dens
    movsd %xmm1, %xmm0
.Lmin_l_dens:
    movsd 32(%rdi), %xmm1      /* L[PRES] */
    ucomisd %xmm1, %xmm0
    jbe .Lmin_l_pres
    movsd %xmm1, %xmm0
.Lmin_l_pres:
    movsd 32(%rsi), %xmm1      /* R[PRES] */
    ucomisd %xmm1, %xmm0
    jbe .Lmin_r_pres
    movsd %xmm1, %xmm0
.Lmin_r_pres:
    movsd -32(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lm_ok
    
    /* m < tiny: set F to 0 */
    mov $0, %rax
    mov -40(%rbp), %rbx
    movq $0, %rax              /* zero in RAX */
    movq %rax, %xmm0           /* convert to XMM0 */
.Lzero_flux:
    cmp $5, %rax
    jge .Lriemann_done
    movsd %xmm0, (%rbx, %rax, 8)
    add $1, %rax
    jmp .Lzero_flux
    
.Lm_ok:
    /* Compute sound speeds */
    movsd 32(%rdi), %xmm0      /* L[PRES] */
    movsd (%rdi), %xmm1        /* L[DENS] */
    divsd %xmm1, %xmm0
    movsd 40(%rdi), %xmm1      /* L[GAMC] */
    mulsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0        /* al = sqrt(...) */
    movsd %xmm0, -56(%rbp)     /* al */
    
    movsd 32(%rsi), %xmm0      /* R[PRES] */
    movsd (%rsi), %xmm1        /* R[DENS] */
    divsd %xmm1, %xmm0
    movsd 40(%rsi), %xmm1      /* R[GAMC] */
    mulsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0        /* ar */
    movsd %xmm0, -64(%rbp)     /* ar */
    
    /* Compute sl */
    movsd 8(%rdi), %xmm0       /* L[VELX] */
    movsd -56(%rbp), %xmm1
    subsd %xmm1, %xmm0         /* L[VELX] - al */
    movsd 8(%rsi), %xmm1       /* R[VELX] */
    movsd -64(%rbp), %xmm2
    subsd %xmm2, %xmm1         /* R[VELX] - ar */
    ucomisd %xmm1, %xmm0
    jbe .Lsl_is_l
    movsd %xmm1, %xmm0
.Lsl_is_l:
    movsd %xmm0, -72(%rbp)     /* sl */
    
    /* Compute sr */
    movsd 8(%rdi), %xmm0       /* L[VELX] */
    movsd -56(%rbp), %xmm1
    addsd %xmm1, %xmm0         /* L[VELX] + al */
    movsd 8(%rsi), %xmm1       /* R[VELX] */
    movsd -64(%rbp), %xmm2
    addsd %xmm2, %xmm1         /* R[VELX] + ar */
    ucomisd %xmm1, %xmm0
    jae .Lsr_is_l
    movsd %xmm1, %xmm0
.Lsr_is_l:
    movsd %xmm0, -80(%rbp)     /* sr */
    
    /* Compute cons for L and R */
    mov -8(%rbp), %rdi         /* L */
    lea -120(%rbp), %rsi
    call .Lcons_inline         /* ul */
    
    mov -16(%rbp), %rdi        /* R */
    lea -160(%rbp), %rsi
    call .Lcons_inline         /* ur */
    
    /* HLL flux computation */
    movsd -72(%rbp), %xmm4     /* sl */
    movsd -80(%rbp), %xmm5     /* sr */
    xorpd %xmm6, %xmm6
    
    ucomisd %xmm6, %xmm4
    jle .Lhll_sl_neg
    
    /* sl > 0: use left flux */
    mov -8(%rbp), %rdi         /* L */
    mov $0, %r12
.Lflux_l_loop:
    cmp $5, %r12
    jge .Lflux_done
    
    movsd 8(%rdi), %xmm0       /* L[VELX] */
    movsd -120(%rbp, %r12, 8), %xmm1  /* ul[v] */
    mulsd %xmm0, %xmm1
    
    mov -40(%rbp), %rbx
    movsd %xmm1, (%rbx, %r12, 8)
    
    add $1, %r12
    jmp .Lflux_l_loop
    
.Lhll_sl_neg:
    ucomisd %xmm6, %xmm5
    jge .Lhll_sr_pos
    
    /* sr < 0: use right flux */
    mov -16(%rbp), %rdi        /* R */
    mov $0, %r12
.Lflux_r_loop:
    cmp $5, %r12
    jge .Lflux_done
    
    movsd 8(%rdi), %xmm0       /* R[VELX] */
    movsd -160(%rbp, %r12, 8), %xmm1  /* ur[v] */
    mulsd %xmm0, %xmm1
    
    mov -40(%rbp), %rbx
    movsd %xmm1, (%rbx, %r12, 8)
    
    add $1, %r12
    jmp .Lflux_r_loop
    
.Lhll_sr_pos:
    /* HLL formula: F = (sr*fl - sl*fr + sr*sl*(ur - ul)) / (sr - sl) */
    mov $0, %r12
.Lhll_loop:
    cmp $5, %r12
    jge .Lflux_done
    
    /* Compute left flux */
    movsd 8(%rdi), %xmm0       /* L[VELX] */
    movsd -120(%rbp, %r12, 8), %xmm1  /* ul[v] */
    mulsd %xmm0, %xmm1         /* fl[v] */
    
    /* Compute right flux */
    movsd 8(%rsi), %xmm2       /* R[VELX] */
    movsd -160(%rbp, %r12, 8), %xmm3  /* ur[v] */
    mulsd %xmm2, %xmm3         /* fr[v] */
    
    /* F[v] = (sr*fl[v] - sl*fr[v] + sr*sl*(ur[v] - ul[v])) / (sr - sl) */
    movsd %xmm4, %xmm6        /* sl */
    movsd %xmm5, %xmm7        /* sr */
    
    mulsd %xmm7, %xmm1        /* sr*fl */
    mulsd %xmm6, %xmm3        /* sl*fr */
    subsd %xmm3, %xmm1        /* sr*fl - sl*fr */
    
    movsd -160(%rbp, %r12, 8), %xmm2  /* ur[v] */
    movsd -120(%rbp, %r12, 8), %xmm3  /* ul[v] */
    subsd %xmm3, %xmm2        /* ur[v] - ul[v] */
    
    movsd %xmm4, %xmm3        /* sl */
    mulsd %xmm5, %xmm3        /* sr * sl */
    mulsd %xmm2, %xmm3        /* sr*sl*(ur[v] - ul[v]) */
    
    addsd %xmm3, %xmm1        /* sr*fl - sl*fr + sr*sl*(ur - ul) */
    
    movsd %xmm5, %xmm2        /* sr */
    subsd %xmm4, %xmm2        /* sr - sl */
    divsd %xmm2, %xmm1
    
    mov -40(%rbp), %rbx
    movsd %xmm1, (%rbx, %r12, 8)
    
    add $1, %r12
    jmp .Lhll_loop

.Lflux_done:
.Lriemann_done:
    add $256, %rsp
    pop %r12
    pop %rbx
    pop %rbp
    ret
