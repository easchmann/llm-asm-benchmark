/* x86-64 assembly implementation of spark_rkupdate
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 * 
 * Argument mapping (System V AMD64 ABI):
 * rdi: n
 * rsi: s0
 * rdx: s
 * rcx: flux
 * xmm0: dt
 * xmm1: dx
 * xmm2: c1
 * xmm3: c2
 * xmm4: c3
 * xmm5: smalldens
 * xmm6: smalle
 */

.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $0x100, %rsp          /* local storage for temporary values */

    /* Save arguments in callee-saved registers and local stack */
    mov %rdi, %r12            /* r12 = n */
    mov %rsi, %r13            /* r13 = s0 */
    mov %rdx, %r14            /* r14 = s */
    mov %rcx, %r15            /* r15 = flux */
    
    /* Save floating point arguments in local stack */
    movsd %xmm0, -0x08(%rbp)  /* dt */
    movsd %xmm1, -0x10(%rbp)  /* dx */
    movsd %xmm2, -0x18(%rbp)  /* c1 */
    movsd %xmm3, -0x20(%rbp)  /* c2 */
    movsd %xmm4, -0x28(%rbp)  /* c3 */
    movsd %xmm5, -0x30(%rbp)  /* smalldens */
    movsd %xmm6, -0x38(%rbp)  /* smalle */
    
    /* Compute r = dt / dx */
    movsd -0x08(%rbp), %xmm0
    movsd -0x10(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -0x40(%rbp)  /* r */
    
    xor %r11, %r11            /* i = 0 */
    
.loop_start:
    cmp %r11, %r12            /* i < n? */
    jle .loop_end
    
    /* Compute pointers */
    mov %r11, %rax
    imul $48, %rax            /* 6 * 8 bytes per cell */
    mov %r13, %rbx
    add %rax, %rbx            /* rbx = a = s0 + 6*i */
    
    mov %r14, %rcx
    add %rax, %rcx            /* rcx = b = s + 6*i */
    
    mov %r11, %rax
    imul $40, %rax            /* 5 * 8 bytes per flux */
    mov %r15, %rdx
    add %rax, %rdx            /* rdx = fl = flux + 5*i */
    
    mov %r15, %r8
    add %rax, %r8
    add $40, %r8              /* r8 = fr = flux + 5*(i+1) */
    
    /* Load u0[5] = {a[DENS], a[DENS]*a[VELX], a[DENS]*a[VELY], a[DENS]*a[VELZ], a[DENS]*a[ENER]} */
    movsd 0(%rbx), %xmm0      /* a[DENS] */
    movsd %xmm0, -0x48(%rbp)  /* u0[0] = a[DENS] */
    
    movsd 8(%rbx), %xmm1      /* a[VELX] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x50(%rbp)  /* u0[1] = a[DENS] * a[VELX] */
    
    movsd 16(%rbx), %xmm1     /* a[VELY] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x58(%rbp)  /* u0[2] = a[DENS] * a[VELY] */
    
    movsd 24(%rbx), %xmm1     /* a[VELZ] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x60(%rbp)  /* u0[3] = a[DENS] * a[VELZ] */
    
    movsd 32(%rbx), %xmm1     /* a[ENER] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x68(%rbp)  /* u0[4] = a[DENS] * a[ENER] */
    
    /* Load us[5] = {b[DENS], b[DENS]*b[VELX], b[DENS]*b[VELY], b[DENS]*b[VELZ], b[DENS]*b[ENER]} */
    movsd 0(%rcx), %xmm0      /* b[DENS] */
    movsd %xmm0, -0x70(%rbp)  /* us[0] = b[DENS] */
    
    movsd 8(%rcx), %xmm1      /* b[VELX] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x78(%rbp)  /* us[1] = b[DENS] * b[VELX] */
    
    movsd 16(%rcx), %xmm1     /* b[VELY] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x80(%rbp)  /* us[2] = b[DENS] * b[VELY] */
    
    movsd 24(%rcx), %xmm1     /* b[VELZ] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x88(%rbp)  /* us[3] = b[DENS] * b[VELZ] */
    
    movsd 32(%rcx), %xmm1     /* b[ENER] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x90(%rbp)  /* us[4] = b[DENS] * b[ENER] */
    
    /* Compute u[5] for each component v */
    movsd -0x40(%rbp), %xmm10 /* r */
    movsd -0x18(%rbp), %xmm11 /* c1 */
    movsd -0x20(%rbp), %xmm12 /* c2 */
    movsd -0x28(%rbp), %xmm13 /* c3 */
    
    /* v = 0: u[0] = c1*u0[0] + c2*us[0] + c3*-(r*(fr[0]-fl[0])) */
    movsd -0x48(%rbp), %xmm0
    mulsd %xmm11, %xmm0       /* c1 * u0[0] */
    movsd -0x70(%rbp), %xmm1
    mulsd %xmm12, %xmm1       /* c2 * us[0] */
    addsd %xmm1, %xmm0
    movsd 0(%r8), %xmm1
    subsd 0(%rdx), %xmm1      /* fr[0] - fl[0] */
    mulsd %xmm10, %xmm1       /* r * (fr[0] - fl[0]) */
    mulsd %xmm13, %xmm1       /* c3 * r * (fr[0] - fl[0]) */
    subsd %xmm1, %xmm0        /* c3 * -(r * (fr[0] - fl[0])) */
    movsd %xmm0, -0x98(%rbp)  /* u[0] */
    
    /* v = 1: u[1] = c1*u0[1] + c2*us[1] + c3*-(r*(fr[1]-fl[1])) */
    movsd -0x50(%rbp), %xmm0
    mulsd %xmm11, %xmm0
    movsd -0x78(%rbp), %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%r8), %xmm1
    subsd 8(%rdx), %xmm1
    mulsd %xmm10, %xmm1
    mulsd %xmm13, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -0xa0(%rbp)  /* u[1] */
    
    /* v = 2: u[2] = c1*u0[2] + c2*us[2] + c3*-(r*(fr[2]-fl[2])) */
    movsd -0x58(%rbp), %xmm0
    mulsd %xmm11, %xmm0
    movsd -0x80(%rbp), %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    movsd 16(%r8), %xmm1
    subsd 16(%rdx), %xmm1
    mulsd %xmm10, %xmm1
    mulsd %xmm13, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -0xa8(%rbp)  /* u[2] */
    
    /* v = 3: u[3] = c1*u0[3] + c2*us[3] + c3*-(r*(fr[3]-fl[3])) */
    movsd -0x60(%rbp), %xmm0
    mulsd %xmm11, %xmm0
    movsd -0x88(%rbp), %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r8), %xmm1
    subsd 24(%rdx), %xmm1
    mulsd %xmm10, %xmm1
    mulsd %xmm13, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -0xb0(%rbp)  /* u[3] */
    
    /* v = 4: u[4] = c1*u0[4] + c2*us[4] + c3*-(r*(fr[4]-fl[4])) */
    movsd -0x68(%rbp), %xmm0
    mulsd %xmm11, %xmm0
    movsd -0x90(%rbp), %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%r8), %xmm1
    subsd 32(%rdx), %xmm1
    mulsd %xmm10, %xmm1
    mulsd %xmm13, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -0xb8(%rbp)  /* u[4] */
    
    /* Compute rho = (u[0] > smalldens) ? u[0] : smalldens */
    movsd -0x98(%rbp), %xmm0
    movsd -0x30(%rbp), %xmm1  /* smalldens */
    comisd %xmm1, %xmm0
    ja .rho_ok
    movsd %xmm1, %xmm0
.rho_ok:
    movsd %xmm0, -0xc0(%rbp)  /* rho */
    
    /* Compute vx = u[1] / rho, vy = u[2] / rho, vz = u[3] / rho, e = u[4] / rho */
    movsd -0xa0(%rbp), %xmm1  /* u[1] */
    divsd %xmm0, %xmm1
    movsd %xmm1, -0xc8(%rbp)  /* vx */
    
    movsd -0xa8(%rbp), %xmm1  /* u[2] */
    divsd %xmm0, %xmm1
    movsd %xmm1, -0xd0(%rbp)  /* vy */
    
    movsd -0xb0(%rbp), %xmm1  /* u[3] */
    divsd %xmm0, %xmm1
    movsd %xmm1, -0xd8(%rbp)  /* vz */
    
    movsd -0xb8(%rbp), %xmm1  /* u[4] */
    divsd %xmm0, %xmm1
    movsd %xmm1, -0xe0(%rbp)  /* e */
    
    /* e = (smalle > e) ? smalle : e */
    movsd -0x38(%rbp), %xmm0  /* smalle */
    movsd -0xe0(%rbp), %xmm1  /* e */
    comisd %xmm1, %xmm0
    ja .e_ok
    movsd %xmm1, %xmm0
.e_ok:
    movsd %xmm0, -0xe0(%rbp)  /* e */
    
    /* Compute ei = e - 0.5 * (vx*vx + vy*vy + vz*vz) */
    movsd -0xc8(%rbp), %xmm0  /* vx */
    mulsd %xmm0, %xmm0
    movsd -0xd0(%rbp), %xmm1  /* vy */
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -0xd8(%rbp), %xmm1  /* vz */
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd .half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd -0xe0(%rbp), %xmm1  /* e */
    subsd %xmm0, %xmm1
    movsd %xmm1, -0xe8(%rbp)  /* ei */
    
    /* ei = (smalle > ei) ? smalle : ei */
    movsd -0x38(%rbp), %xmm0  /* smalle */
    movsd -0xe8(%rbp), %xmm1  /* ei */
    comisd %xmm1, %xmm0
    ja .ei_ok
    movsd %xmm1, %xmm0
.ei_ok:
    movsd %xmm0, -0xe8(%rbp)  /* ei */
    
    /* Store results back */
    movsd -0xc0(%rbp), %xmm0
    movsd %xmm0, 0(%rcx)      /* b[DENS] = rho */
    
    movsd -0xc8(%rbp), %xmm0
    movsd %xmm0, 8(%rcx)      /* b[VELX] = vx */
    
    movsd -0xd0(%rbp), %xmm0
    movsd %xmm0, 16(%rcx)     /* b[VELY] = vy */
    
    movsd -0xd8(%rbp), %xmm0
    movsd %xmm0, 24(%rcx)     /* b[VELZ] = vz */
    
    movsd -0xe0(%rbp), %xmm0
    movsd %xmm0, 32(%rcx)     /* b[ENER] = e */
    
    movsd -0xe8(%rbp), %xmm0
    movsd %xmm0, 40(%rcx)     /* b[EINT] = ei */
    
    inc %r11                  /* i++ */
    jmp .loop_start
    
.loop_end:
    add $0x100, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.half: .double 0.5
