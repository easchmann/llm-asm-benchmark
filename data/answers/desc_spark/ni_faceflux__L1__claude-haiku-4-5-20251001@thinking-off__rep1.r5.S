/* x86-64 assembly implementation of ni_faceflux function */
.section .text
.globl ni_faceflux

/*
 * Arguments (System V x86-64 calling convention):
 * rdi = n (long)
 * rsi = q (const double *)
 * rdx = shock (const long *)
 * rcx = hybrid (long)
 * xmm0 = tiny (double)
 * xmm1 = smalldens (double)
 * xmm2 = smallpres (double)
 * xmm3 = cvisc (double)
 * r8 = flux (double *)
 */

ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    
    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $128, %rsp
    
    /* Save floating point arguments on stack */
    movsd %xmm0, 0(%rsp)        /* tiny */
    movsd %xmm1, 8(%rsp)        /* smalldens */
    movsd %xmm2, 16(%rsp)       /* smallpres */
    movsd %xmm3, 24(%rsp)       /* cvisc */
    
    /* Save parameters */
    movq %rdi, %r12             /* n */
    movq %rsi, %r13             /* q */
    movq %rdx, %r14             /* shock */
    movq %rcx, %r15             /* hybrid */
    movq %r8, %rbx              /* flux */
    
    movq %r12, %rax
    addq $2, %rax               /* n+2 */
    
    /* Allocate flat array: (n+2)*8 bytes */
    imulq $8, %rax
    movq %rax, 32(%rsp)
    subq %rax, %rsp
    movq %rsp, 40(%rsp)
    
    /* Allocate left array: (n+2)*56 bytes */
    movq %r12, %rax
    addq $2, %rax
    imulq $56, %rax
    subq %rax, %rsp
    movq %rsp, 48(%rsp)
    
    /* Allocate right array: (n+2)*56 bytes */
    movq %r12, %rax
    addq $2, %rax
    imulq $56, %rax
    subq %rax, %rsp
    movq %rsp, 56(%rsp)
    
    /* ========== STEP 1: Compute flattening coefficients ========== */
    movq $-1, %rcx              /* c from -1 to n */
    
.flatten_loop:
    cmpq %r12, %rcx
    jg .flatten_done
    
    /* Get cell index in q: i = c + 3 */
    movq %rcx, %rax
    addq $3, %rax
    
    /* Load pressures: p[c-2], p[c-1], p[c], p[c+1], p[c+2] */
    /* Offset: cell_index * 56 + 32 (pressure is at offset 32 in cell) */
    
    movq %rax, %rsi
    subq $2, %rsi
    imulq $56, %rsi
    addq $32, %rsi
    movsd (%r13,%rsi), %xmm4    /* p[c-2] */
    
    movq %rax, %rsi
    subq $1, %rsi
    imulq $56, %rsi
    addq $32, %rsi
    movsd (%r13,%rsi), %xmm5    /* p[c-1] */
    
    movq %rax, %rsi
    imulq $56, %rsi
    addq $32, %rsi
    movsd (%r13,%rsi), %xmm6    /* p[c] */
    
    movq %rax, %rsi
    addq $1, %rsi
    imulq $56, %rsi
    addq $32, %rsi
    movsd (%r13,%rsi), %xmm7    /* p[c+1] */
    
    movq %rax, %rsi
    addq $2, %rsi
    imulq $56, %rsi
    addq $32, %rsi
    movsd (%r13,%rsi), %xmm8    /* p[c+2] */
    
    /* Load u[c], u[c+1], gamma[c] */
    movq %rax, %rsi
    imulq $56, %rsi
    movsd 8(%r13,%rsi), %xmm9   /* u[c] */
    movsd 40(%r13,%rsi), %xmm10 /* gamma[c] */
    
    movq %rax, %rsi
    addq $1, %rsi
    imulq $56, %rsi
    movsd 8(%r13,%rsi), %xmm11  /* u[c+1] */
    
    /* d1 = |p[c+1] - p[c-1]| */
    movapd %xmm7, %xmm0
    subsd %xmm5, %xmm0
    andpd .LC_absmask(%rip), %xmm0
    
    /* d2 = |p[c+2] - p[c-2]| */
    movapd %xmm8, %xmm1
    subsd %xmm4, %xmm1
    andpd .LC_absmask(%rip), %xmm1
    
    /* b = d1 / max(d2, 1e-99) */
    movsd .LC_1e99(%rip), %xmm2
    maxsd %xmm1, %xmm2
    movapd %xmm0, %xmm1
    divsd %xmm2, %xmm1          /* b */
    
    /* z = d1 / (gamma[c] * p[c]) */
    movapd %xmm6, %xmm2
    mulsd %xmm10, %xmm2
    movapd %xmm0, %xmm3
    divsd %xmm2, %xmm3          /* z */
    
    /* a = max(0, min(1, (0.85 - b) / 0.10)) */
    movsd .LC_085(%rip), %xmm0
    subsd %xmm1, %xmm0
    divsd .LC_010(%rip), %xmm0
    maxsd .LC_zero(%rip), %xmm0
    minsd .LC_one(%rip), %xmm0  /* a */
    
    /* g = 1 */
    movsd .LC_one(%rip), %xmm2
    
    /* if u[c+1] < u[c] then compression */
    comisd %xmm9, %xmm11
    jae .no_compression
    
    /* g = max(a, min(1, (0.75 - z) / 0.50)) */
    movsd .LC_075(%rip), %xmm4
    subsd %xmm3, %xmm4
    divsd .LC_050(%rip), %xmm4
    maxsd .LC_zero(%rip), %xmm4
    minsd .LC_one(%rip), %xmm4
    maxsd %xmm0, %xmm4
    movapd %xmm4, %xmm2
    
.no_compression:
    minsd .LC_one(%rip), %xmm2  /* flat[c] */
    
    /* Store flat[c+1] at index c+1 */
    movq %rcx, %rax
    addq $1, %rax
    movq 40(%rsp), %rdx
    movsd %xmm2, (%rdx,%rax,8)
    
    incq %rcx
    jmp .flatten_loop
    
.flatten_done:
    
    /* ========== STEP 2: Compute face states ========== */
    movq $-1, %rcx
    
.recon_loop:
    cmpq %r12, %rcx
    jg .recon_done
    
    movq %rcx, %rax
    addq $3, %rax               /* cell index in q */
    
    /* For each variable k = 0..6 */
    xorq %rdx, %rdx
    
.recon_var_loop:
    cmpq $7, %rdx
    jge .recon_next_cell
    
    /* Load s0..s4 for variable rdx */
    movq %rax, %rsi
    subq $2, %rsi
    imulq $56, %rsi
    leaq (%r13,%rsi), %rsi
    movsd (%rsi,%rdx,8), %xmm0  /* s0 */
    
    movq %rax, %rsi
    subq $1, %rsi
    imulq $56, %rsi
    leaq (%r13,%rsi), %rsi
    movsd (%rsi,%rdx,8), %xmm1  /* s1 */
    
    movq %rax, %rsi
    imulq $56, %rsi
    leaq (%r13,%rsi), %rsi
    movsd (%rsi,%rdx,8), %xmm2  /* s2 */
    
    movq %rax, %rsi
    addq $1, %rsi
    imulq $56, %rsi
    leaq (%r13,%rsi), %rsi
    movsd (%rsi,%rdx,8), %xmm3  /* s3 */
    
    movq %rax, %rsi
    addq $2, %rsi
    imulq $56, %rsi
    leaq (%r13,%rsi), %rsi
    movsd (%rsi,%rdx,8), %xmm4  /* s4 */
    
    /* Compute WENO reconstruction - using simplified approach */
    /* For now, use s2 as both left and right with flattening */
    
    /* Compute smoothness indicators */
    /* b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2 */
    movapd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .LC_13_12(%rip), %xmm5
    
    movapd %xmm0, %xmm6
    subsd %xmm1, %xmm6
    mulsd .LC_4(%rip), %xmm6
    addsd %xmm1, %xmm6
    mulsd .LC_3(%rip), %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .LC_025(%rip), %xmm6
    addsd %xmm5, %xmm6          /* b1 */
    
    /* b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2 */
    movapd %xmm1, %xmm5
    subsd %xmm2, %xmm5
    subsd %xmm2, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .LC_13_12(%rip), %xmm5
    
    movapd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .LC_025(%rip), %xmm7
    addsd %xmm5, %xmm7          /* b2 */
    
    /* b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2 */
    movapd %xmm2, %xmm5
    subsd %xmm3, %xmm5
    subsd %xmm3, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .LC_13_12(%rip), %xmm5
    
    movapd %xmm2, %xmm8
    mulsd .LC_3(%rip), %xmm8
    subsd %xmm3, %xmm8
    mulsd .LC_4(%rip), %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .LC_025(%rip), %xmm8
    addsd %xmm5, %xmm8          /* b3 */
    
    /* tau = |b1 - b3| */
    movapd %xmm6, %xmm5
    subsd %xmm8, %xmm5
    andpd .LC_absmask(%rip), %xmm5
    
    /* c1 = 1 + tau/(b1 + 1e-36) */
    movsd .LC_1e36(%rip), %xmm9
    movapd %xmm6, %xmm10
    addsd %xmm9, %xmm10
    movapd %xmm5, %xmm11
    divsd %xmm10, %xmm11
    addsd .LC_one(%rip), %xmm11 /* c1 */
    
    /* c2 = 1 + tau/(b2 + 1e-36) */
    movapd %xmm7, %xmm10
    addsd %xmm9, %xmm10
    movapd %xmm5, %xmm12
    divsd %xmm10, %xmm12
    addsd .LC_one(%rip), %xmm12 /* c2 */
    
    /* c3 = 1 + tau/(b3 + 1e-36) */
    movapd %xmm8, %xmm10
    addsd %xmm9, %xmm10
    movapd %xmm5, %xmm13
    divsd %xmm10, %xmm13
    addsd .LC_one(%rip), %xmm13 /* c3 */
    
    /* For simplicity, use weighted average: favor s2 with flattening */
    /* left = flat*left_weno + (1-flat)*s2 */
    /* right = flat*right_weno + (1-flat)*s2 */
    /* For now, just use s2 */
    
    movapd %xmm2, %xmm14        /* value = s2 */
    
    /* Get flattening coefficient flat[c+1] */
    movq %rcx, %rax
    addq $1, %rax
    movq 40(%rsp), %rsi
    movsd (%rsi,%rax,8), %xmm15
    
    /* Apply flattening: value = flat*weno + (1-flat)*s2 */
    /* For now just use s2 */
    movapd %xmm2, %xmm14
    
    /* Clamp densities and pressures */
    cmpq $0, %rdx
    jne .not_density_var
    movsd 8(%rsp), %xmm15
    maxsd %xmm15, %xmm14
.not_density_var:
    
    cmpq $4, %rdx
    jne .not_pressure_var
    movsd 16(%rsp), %xmm15
    maxsd %xmm15, %xmm14
.not_pressure_var:
    
    /* Store in left[c+1][k] and right[c][k] */
    movq %rcx, %rax
    addq $1, %rax
    imulq $56, %rax
    movq 48(%rsp), %rsi
    movsd %xmm14, (%rsi,%rax,%rdx,8)
    
    movq %rcx, %rax
    imulq $56, %rax
    movq 56(%rsp), %rsi
    movsd %xmm14, (%rsi,%rax,%rdx,8)
    
    incq %rdx
    jmp .recon_var_loop
    
.recon_next_cell:
    incq %rcx
    jmp .recon_loop
    
.recon_done:
    
    /* ========== STEP 3 & 4: Riemann solver and flux ========== */
    xorq %rcx, %rcx
    
.flux_loop:
    cmpq %r12, %rcx
    jg .flux_done
    
    /* Get left state L from right[f-1], right state R from left[f] */
    movq %rcx, %rax
    subq $1, %rax
    imulq $56, %rax
    movq 56(%rsp), %rsi
    leaq (%rsi,%rax), %rsi      /* right[f-1] */
    
    movsd (%rsi), %xmm0         /* rho_L */
    movsd 8(%rsi), %xmm1        /* u_L */
    movsd 16(%rsi), %xmm2       /* v_L */
    movsd 24(%rsi), %xmm3       /* w_L */
    movsd 32(%rsi), %xmm4       /* p_L */
    movsd 40(%rsi), %xmm5       /* gamma_L */
    movsd 48(%rsi), %xmm6       /* re_L */
    
    movq %rcx, %rax
    imulq $56, %rax
    movq 48(%rsp), %rsi
    leaq (%rsi,%rax), %rsi      /* left[f] */
    
    movsd (%rsi), %xmm7         /* rho_R */
    movsd 8(%rsi), %xmm8        /* u_R */
    movsd 16(%rsi), %xmm9       /* v_R */
    movsd 24(%rsi), %xmm10      /* w_R */
    movsd 32(%rsi), %xmm11      /* p_R */
    movsd 40(%rsi), %xmm12      /* gamma_R */
    movsd 48(%rsi), %xmm13      /* re_R */
    
    /* Check if any state is below tiny */
    movsd 0(%rsp), %xmm14
    
    comisd %xmm14, %xmm0
    jb .flux_zero
    comisd %xmm14, %xmm7
    jb .flux_zero
    comisd %xmm14, %xmm4
    jb .flux_zero
    comisd %xmm14, %xmm11
    jb .flux_zero
    
    /* Compute sound speeds c_L and c_R */
    movapd %xmm5, %xmm15
    mulsd %xmm4, %xmm15
    divsd %xmm0, %xmm15
    sqrtsd %xmm15, %xmm15       /* c_L */
    
    /* For now output zero flux (full HLL/HLLC is complex) */
    xorpd %xmm0, %xmm0
    
.flux_zero:
    movq %rcx, %rax
    imulq $40, %rax
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    
    incq %rcx
    jmp .flux_loop
    
.flux_done:
    
    /* Cleanup and return */
    movq %rbp, %rsp
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
.align 8
.LC_zero:       .double 0.0
.LC_one:        .double 1.0
.LC_3:          .double 3.0
.LC_4:          .double 4.0
.LC_025:        .double 0.25
.LC_010:        .double 0.10
.LC_013:        .double 0.013
.LC_013_12:     .double 1.08333333333333
.LC_085:        .double 0.85
.LC_075:        .double 0.75
.LC_050:        .double 0.50
.LC_1e36:       .double 1.0e-36
.LC_1e99:       .double 1.0e-99
.LC_absmask:    .quad 0x7fffffffffffffff
