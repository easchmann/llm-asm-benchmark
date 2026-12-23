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
    sub $0xf8, %rsp          /* Adjust stack to maintain 16-byte alignment */

    /* Save arguments in callee-saved registers */
    mov %rdi, %r12            /* r12 = n */
    mov %rsi, %r13            /* r13 = s0 */
    mov %rdx, %r14            /* r14 = s */
    mov %rcx, %r15            /* r15 = flux */
    
    /* Save floating point arguments on stack */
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
    lea (%r13,%rax,1), %rbx   /* rbx = a = s0 + 6*i */
    lea (%r14,%rax,1), %rcx   /* rcx = b = s + 6*i */
    
    mov %r11, %rax
    imul $40, %rax            /* 5 * 8 bytes per flux */
    lea (%r15,%rax,1), %rdx   /* rdx = fl = flux + 5*i */
    lea 40(%r15,%rax,1), %r8  /* r8 = fr = flux + 5*(i+1) */
    
    /* Load u0[5] */
    movsd 0(%rbx), %xmm0      /* a[DENS] */
    movsd %xmm0, -0x48(%rbp)  /* u0[0] */
    
    movsd 8(%rbx), %xmm1      /* a[VELX] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x50(%rbp)  /* u0[1] */
    
    movsd 16(%rbx), %xmm1     /* a[VELY] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x58(%rbp)  /* u0[2] */
    
    movsd 24(%rbx), %xmm1     /* a[VELZ] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x60(%rbp)  /* u0[3] */
    
    movsd 32(%rbx), %xmm1     /* a[ENER] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x68(%rbp)  /* u0[4] */
    
    /* Load us[5] */
    movsd 0(%rcx), %xmm0      /* b[DENS] */
    movsd %xmm0, -0x70(%rbp)  /* us[0] */
    
    movsd 8(%rcx), %xmm1      /* b[VELX] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x78(%rbp)  /* us[1] */
    
    movsd 16(%rcx), %xmm1     /* b[VELY] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x80(%rbp)  /* us[2] */
    
    movsd 24(%rcx), %xmm1     /* b[VELZ] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x88(%rbp)  /* us[3] */
    
    movsd 32(%rcx), %xmm1     /* b[ENER] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, -0x90(%rbp)  /* us[4] */
    
    /* Load coefficients */
    movsd -0x40(%rbp), %xmm10 /* r */
    movsd -0x18(%rbp), %xmm11 /* c1 */
    movsd -0x20(%rbp), %xmm12 /* c2 */
    movsd -0x28(%rbp), %xmm13 /* c3 */
    
    /* Compute u[5] for each component */
    movsd -0x48(%rbp), %xmm0
    mulsd %xmm11, %xmm0
    movsd -0x70(%rbp), %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    movsd 0(%r8), %xmm1
    subsd 0(%rdx), %xmm1
    mulsd %xmm10, %xmm1
    mulsd %xmm13, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -0x98(%rbp)  /* u[0] */
    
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
    
    /* Compute rho */
    movsd -0x98(%rbp), %xmm0
    movsd -0x30(%rbp), %xmm1  /* smalldens */
    comisd %xmm1, %xmm0
    ja .rho_ok
    movsd %xmm1, %xmm0
.rho_ok:
    movsd %xmm0, -0xc0(%rbp)  /* rho */
    
    /* Compute velocities and e */
    movsd -0xa0(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -0xc8(%rbp)  /* vx */
    
    movsd -0xa8(%rbp), %xmm1
    movsd -0xc0(%rbp), %xmm0
    divsd %xmm0, %xmm1
    movsd %xmm1, -0xd0(%rbp)  /* vy */
    
    movsd -0xb0(%rbp), %xmm1
    movsd -0xc0(%rbp), %xmm0
    divsd %xmm0, %xmm1
    movsd %xmm1, -0xd8(%rbp)  /* vz */
    
    movsd -0xb8(%rbp), %xmm1
    movsd -0xc0(%rbp), %xmm0
    divsd %xmm0, %xmm1
    movsd %xmm1, -0xe0(%rbp)  /* e */
    
    /* e = max(smalle, e) */
    movsd -0x38(%rbp), %xmm0  /* smalle */
    movsd -0xe0(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jbe .e_ok
    movsd %xmm0, -0xe0(%rbp)
.e_ok:
    
    /* Compute ei = e - 0.5 * (vx^2 + vy^2 + vz^2) */
    movsd -0xc8(%rbp), %xmm0  /* vx */
    mulsd %xmm0, %xmm0        /* vx^2 */
    movsd -0xd0(%rbp), %xmm1  /* vy */
    mulsd %xmm1, %xmm1        /* vy^2 */
    addsd %xmm1, %xmm0
    movsd -0xd8(%rbp), %xmm1  /* vz */
    mulsd %xmm1, %xmm1        /* vz^2 */
    addsd %xmm1, %xmm0
    movsd .LC0(%rip), %xmm1   /* 0.5 */
    mulsd %xmm1, %xmm0
    movsd -0xe0(%rbp), %xmm1  /* e */
    subsd %xmm0, %xmm1
    movsd %xmm1, -0xe8(%rbp)  /* ei */
    
    /* ei = max(smalle, ei) */
    movsd -0x38(%rbp), %xmm0  /* smalle */
    movsd -0xe8(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jbe .ei_ok
    movsd %xmm0, -0xe8(%rbp)
.ei_ok:
    
    /* Store results */
    movsd -0xc0(%rbp), %xmm0
    movsd %xmm0, 0(%rcx)      /* b[DENS] */
    
    movsd -0xc8(%rbp), %xmm0
    movsd %xmm0, 8(%rcx)      /* b[VELX] */
    
    movsd -0xd0(%rbp), %xmm0
    movsd %xmm0, 16(%rcx)     /* b[VELY] */
    
    movsd -0xd8(%rbp), %xmm0
    movsd %xmm0, 24(%rcx)     /* b[VELZ] */
    
    movsd -0xe0(%rbp), %xmm0
    movsd %xmm0, 32(%rcx)     /* b[ENER] */
    
    movsd -0xe8(%rbp), %xmm0
    movsd %xmm0, 40(%rcx)     /* b[EINT] */
    
    inc %r11
    jmp .loop_start
    
.loop_end:
    add $0xf8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC0: .double 0.5
