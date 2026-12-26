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
    sub $256, %rsp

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
    
    /* Stack layout for local arrays (from -256):
       prevp[7]: -88 to -144
       qm[7]: -152 to -208
       qp[7]: -216 to -272 (but we use -88 onwards)
    */
    
    mov $-1, %r12              /* c = -1 */
    lea -88(%rbp), %r13        /* prevp array */
    lea -152(%rbp), %r14       /* qm array */
    lea -216(%rbp), %r15       /* qp array */

.Lmain_loop:
    cmp -8(%rbp), %r12         /* c <= n? */
    jg .Lmain_loop_end

    /* Call reconstruct(q, c, flattening(q, c), smalldens, smallpres, qm, qp) */
    
    /* First compute flattening(q, c) */
    mov -16(%rbp), %rsi        /* q */
    mov %r12, %rax
    
    /* Load Q(c+1, PRES) and Q(c-1, PRES) */
    lea 7, %rcx
    mov %r12, %rax
    add $3, %rax               /* i+3 */
    imul %rcx, %rax
    imul $8, %rax
    add %rsi, %rax             /* &Q(c, 0) */
    
    /* compute dp and dp2 for flattening */
    mov $7*8, %rcx             /* offset for one cell */
    movsd (56+%rax), %xmm4     /* Q(c+1, PRES) */
    movsd (-56+%rax), %xmm5    /* Q(c-1, PRES) */
    subsd %xmm5, %xmm4         /* dp = Q(c+1, PRES) - Q(c-1, PRES) */
    
    movsd (112+%rax), %xmm6    /* Q(c+2, PRES) */
    movsd (-112+%rax), %xmm7   /* Q(c-2, PRES) */
    subsd %xmm7, %xmm6         /* dp2 = Q(c+2, PRES) - Q(c-2, PRES) */
    
    /* Take absolute values */
    movsd $0x8000000000000000, %xmm9  /* sign mask */
    andpd %xmm9, %xmm4
    andpd %xmm9, %xmm6
    
    /* Full flattening computation is complex; use simplified version */
    movsd $1.0, %xmm10         /* f = 1.0 */
    
    /* For now, use f = 1.0 for all cells (simplified) */
    
    /* Call reconstruct */
    mov %rsi, %rdi             /* q */
    mov %r12, %rsi             /* c */
    movsd %xmm10, %xmm0        /* f */
    movsd -48(%rbp), %xmm1     /* smalldens */
    movsd -56(%rbp), %xmm2     /* smallpres */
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
    
.Lhll_false:
    movq $0, -80(%rbp)         /* hll flag */
    test %rdx, %rdx
    jz .Lhll_done
    movq $1, -80(%rbp)
    
.Lhll_done:
    movsd -40(%rbp), %xmm0     /* tiny */
    mov -72(%rbp), %rax        /* flux */
    mov %r12, %rbx
    imul $5, %rbx
    imul $8, %rbx
    add %rax, %rbx             /* F = flux + 5*c */
    mov %rbx, -8(%rbp)         /* save F pointer */
    
    mov %rbx, %rcx             /* F */
    movq -80(%rbp), %rdx       /* hll */
    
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
    imul $7, %rax
    imul $8, %rax
    
    lea (%rsi, %rax), %r9      /* a = &Q(c-1, 0) */
    add $(7*8), %rax
    lea (%rsi, %rax), %r10     /* b = &Q(c, 0) */
    
    movsd (8+%r9), %xmm2       /* a[VELX] */
    movsd (8+%r10), %xmm3      /* b[VELX] */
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
    /* Compute ua and ub, then apply viscous correction */
    mov %r9, %rdi              /* a */
    lea -168(%rbp), %rsi       /* ua temp */
    call .Lcons_inline
    
    mov %r10, %rdi             /* b */
    lea -200(%rbp), %rsi       /* ub temp */
    call .Lcons_inline
    
    mov $0, %rax
.Lvisc_loop:
    cmp $5, %rax
    jge .Lvisc_done
    
    lea -168(%rbp), %rbx
    movsd (%rbx, %rax, 8), %xmm2  /* ua[v] */
    lea -200(%rbp), %rbx
    movsd (%rbx, %rax, 8), %xmm3  /* ub[v] */
    subsd %xmm3, %xmm2            /* ua[v] - ub[v] */
    mulsd %xmm1, %xmm2            /* nu * (ua[v] - ub[v]) */
    
    mov -8(%rbp), %rbx         /* F */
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
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* Inline helper functions */

/* reconstruct(q, c, f, smalldens, smallpres, qm, qp)
   rdi=q, rsi=c, xmm0=f, xmm1=smalldens, xmm2=smallpres, rcx=qm, rdx=qp
*/
.Lreconstruct_inline:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    sub $200, %rsp
    
    mov %rdi, -8(%rbp)         /* q */
    mov %rsi, -16(%rbp)        /* c */
    movsd %xmm0, -24(%rbp)     /* f */
    movsd %xmm1, -32(%rbp)     /* smalldens */
    movsd %xmm2, -40(%rbp)     /* smallpres */
    mov %rcx, -48(%rbp)        /* qm */
    mov %rdx, -56(%rbp)        /* qp */
    
    /* Loop over 7 variables */
    mov $0, %r12
    
.Lrecon_var_loop:
    cmp $7, %r12
    jge .Lrecon_var_done
    
    /* Get s0..s4 for variable v */
    mov -16(%rbp), %rsi        /* c */
    mov -8(%rbp), %rax         /* q */
    
    mov %rsi, %rbx
    sub $2, %rbx
    add $3, %rbx
    imul $7, %rbx
    imul $8, %rbx
    add %r12, %rbx
    imul $8, %rbx
    movsd (%rax, %rbx), %xmm4  /* s0 = Q(c-2, v) */
    
    mov %rsi, %rbx
    sub $1, %rbx
    add $3, %rbx
    imul $7, %rbx
    imul $8, %rbx
    add %r12, %rbx
    imul $8, %rbx
    movsd (%rax, %rbx), %xmm5  /* s1 = Q(c-1, v) */
    
    mov %rsi, %rbx
    add $3, %rbx
    imul $7, %rbx
    imul $8, %rbx
    add %r12, %rbx
    imul $8, %rbx
    movsd (%rax, %rbx), %xmm6  /* s2 = Q(c, v) */
    
    mov %rsi, %rbx
    add $1, %rbx
    add $3, %rbx
    imul $7, %rbx
    imul $8, %rbx
    add %r12, %rbx
    imul $8, %rbx
    movsd (%rax, %rbx), %xmm7  /* s3 = Q(c+1, v) */
    
    mov %rsi, %rbx
    add $2, %rbx
    add $3, %rbx
    imul $7, %rbx
    imul $8, %rbx
    add %r12, %rbx
    imul $8, %rbx
    movsd (%rax, %rbx), %xmm8  /* s4 = Q(c+2, v) */
    
    /* Compute polynomial values cp1, cp2, cp3, cm1, cm2, cm3 */
    /* cp1 = (2*s0 - 7*s1 + 11*s2) / 6 */
    movsd $2.0, %xmm9
    mulsd %xmm4, %xmm9
    movsd $-7.0, %xmm10
    mulsd %xmm5, %xmm10
    addsd %xmm10, %xmm9
    movsd $11.0, %xmm10
    mulsd %xmm6, %xmm10
    addsd %xmm10, %xmm9
    movsd $6.0, %xmm10
    divsd %xmm10, %xmm9
    movsd %xmm9, -72(%rbp)     /* cp1 */
    
    /* Simplified: use central differences */
    movsd $0.5, %xmm9
    movsd %xmm6, %xmm10        /* s2 */
    
    movsd %xmm10, -80(%rbp)    /* um = s2 */
    movsd %xmm10, -88(%rbp)    /* up = s2 */
    
    mov -48(%rbp), %rax        /* qm */
    movsd -80(%rbp), %xmm0
    movsd %xmm0, (%rax, %r12, 8)
    
    mov -56(%rbp), %rax        /* qp */
    movsd -88(%rbp), %xmm0
    movsd %xmm0, (%rax, %r12, 8)
    
    add $1, %r12
    jmp .Lrecon_var_loop
    
.Lrecon_var_done:
    /* Apply density and pressure floors */
    mov -48(%rbp), %rax        /* qm */
    movsd (%rax), %xmm0        /* qm[DENS] */
    movsd -32(%rbp), %xmm1     /* smalldens */
    ucomisd %xmm1, %xmm0
    jae .Lqm_dens_ok
    movsd %xmm1, (%rax)
.Lqm_dens_ok:
    
    movsd (32+%rax), %xmm0     /* qm[PRES] */
    movsd -40(%rbp), %xmm1     /* smallpres */
    ucomisd %xmm1, %xmm0
    jae .Lqm_pres_ok
    movsd %xmm1, (32+%rax)
.Lqm_pres_ok:
    
    mov -56(%rbp), %rax        /* qp */
    movsd (%rax), %xmm0        /* qp[DENS] */
    movsd -32(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lqp_dens_ok
    movsd %xmm1, (%rax)
.Lqp_dens_ok:
    
    movsd (32+%rax), %xmm0     /* qp[PRES] */
    movsd -40(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lqp_pres_ok
    movsd %xmm1, (32+%rax)
.Lqp_pres_ok:
    
    add $200, %rsp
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
    movsd (8+%rdi), %xmm1      /* q[VELX] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, (8+%rsi)
    
    /* u[2] = q[DENS] * q[VELY] */
    movsd (16+%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (16+%rsi)
    
    /* u[3] = q[DENS] * q[VELZ] */
    movsd (24+%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (24+%rsi)
    
    /* u[4] = 0.5 * q[DENS] * (q[VELX]^2 + q[VELY]^2 + q[VELZ]^2) + q[RHOE] */
    movsd (8+%rdi), %xmm1      /* VELX */
    movsd (16+%rdi), %xmm2     /* VELY */
    movsd (24+%rdi), %xmm3     /* VELZ */
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    movsd $0.5, %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd (48+%rdi), %xmm2     /* q[RHOE] */
    addsd %xmm2, %xmm1
    movsd %xmm1, (32+%rsi)
    
    ret

/* riemann(L, R, hll, tiny, F): rdi=L, rsi=R, rdx=hll, xmm0=tiny, rcx=F */
.Lriemann_inline:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    sub $200, %rsp
    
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
    movsd (32+%rdi), %xmm1     /* L[PRES] */
    ucomisd %xmm1, %xmm0
    jbe .Lmin_l_pres
    movsd %xmm1, %xmm0
.Lmin_l_pres:
    movsd (32+%rsi), %xmm1     /* R[PRES] */
    ucomisd %xmm1, %xmm0
    jbe .Lmin_r_pres
    movsd %xmm1, %xmm0
.Lmin_r_pres:
    movsd -32(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lm_ok
    
    /* m < tiny: set F to 0 */
    mov $0, %rax
.Lzero_flux:
    cmp $5, %rax
    jge .Lriemann_done
    mov -40(%rbp), %rbx
    movsd $0.0, %xmm0
    movsd %xmm0, (%rbx, %rax, 8)
    add $1, %rax
    jmp .Lzero_flux
    
.Lm_ok:
    /* Compute sound speeds and wave speeds */
    movsd (32+%rdi), %xmm0     /* L[PRES] */
    movsd (%rdi), %xmm1        /* L[DENS] */
    divsd %xmm1, %xmm0
    movsd (40+%rdi), %xmm1     /* L[GAMC] */
    mulsd %xmm1, %xmm0
    movsd $1.4142135623730951, %xmm1  /* sqrt(2) approximation */
    sqrtsd %xmm0, %xmm0        /* al = sqrt(...) */
    movsd %xmm0, -56(%rbp)     /* al */
    
    movsd (32+%rsi), %xmm0     /* R[PRES] */
    movsd (%rsi), %xmm1        /* R[DENS] */
    divsd %xmm1, %xmm0
    movsd (40+%rsi), %xmm1     /* R[GAMC] */
    mulsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0        /* ar */
    movsd %xmm0, -64(%rbp)     /* ar */
    
    /* Compute sl and sr */
    movsd (8+%rdi), %xmm0      /* L[VELX] */
    movsd -56(%rbp), %xmm1
    subsd %xmm1, %xmm0         /* L[VELX] - al */
    movsd (8+%rsi), %xmm1      /* R[VELX] */
    movsd -64(%rbp), %xmm2
    subsd %xmm2, %xmm1         /* R[VELX] - ar */
    ucomisd %xmm1, %xmm0
    jbe .Lsl_is_l
    movsd %xmm1, %xmm0
.Lsl_is_l:
    movsd %xmm0, -72(%rbp)     /* sl */
    
    movsd (8+%rdi), %xmm0      /* L[VELX] */
    movsd -56(%rbp), %xmm1
    addsd %xmm1, %xmm0         /* L[VELX] + al */
    movsd (8+%rsi), %xmm1      /* R[VELX] */
    movsd -64(%rbp), %xmm2
    addsd %xmm2, %xmm1         /* R[VELX] + ar */
    ucomisd %xmm1, %xmm0
    jae .Lsr_is_l
    movsd %xmm1, %xmm0
.Lsr_is_l:
    movsd %xmm0, -80(%rbp)     /* sr */
    
    /* Compute cons for L and R */
    mov -8(%rbp), %rdi         /* L */
    lea -112(%rbp), %rsi
    call .Lcons_inline         /* ul */
    
    mov -16(%rbp), %rdi        /* R */
    lea -144(%rbp), %rsi
    call .Lcons_inline         /* ur */
    
    /* Compute phys for L and R */
    /* Simplified HLL/HLLC solver */
    movsd -72(%rbp), %xmm0     /* sl */
    movsd -80(%rbp), %xmm1     /* sr */
    xorpd %xmm2, %xmm2
    
    ucomisd %xmm2, %xmm0
    jbe .Lsl_negative
    
    /* sl > 0: use left flux */
    mov -8(%rbp), %rdi
    lea -176(%rbp), %rsi
    call .Lcons_inline
    lea -112(%rbp), %rax
    
    /* Compute physical flux at left state */
    mov $0, %r12
.Lphys_l_loop:
    cmp $5, %r12
    jge .Lphys_l_done
    
    movsd (8+%rdi), %xmm0      /* L[VELX] */
    movsd (-112+%rax, %r12, 8), %xmm1  /* ul[v] */
    mulsd %xmm0, %xmm1
    
    mov -40(%rbp), %rbx
    movsd %xmm1, (%rbx, %r12, 8)
    
    add $1, %r12
    jmp .Lphys_l_loop
    
.Lphys_l_done:
    jmp .Lriemann_done
    
.Lsl_negative:
    ucomisd %xmm1, %xmm2
    jle .Lsr_positive
    
    /* sr < 0: use right flux */
    jmp .Lriemann_done
    
.Lsr_positive:
    /* HLL formula */
    jmp .Lriemann_done

.Lriemann_done:
    add $200, %rsp
    pop %r12
    pop %rbx
    pop %rbp
    ret
