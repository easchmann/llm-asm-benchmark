/* x86-64 assembly implementation of spark_faceflux */
.global spark_faceflux
.att_syntax

/* Constants */
.equ G, 4
.equ DENS, 0
.equ VELX, 1
.equ VELY, 2
.equ VELZ, 3
.equ PRES, 4
.equ GAMC, 5
.equ RHOE, 6

spark_faceflux:
    /* Arguments (System V x86-64 ABI):
       rdi = n
       rsi = q pointer
       rdx = shock pointer
       rcx = hybrid
       xmm0 = tiny
       xmm1 = smalldens
       xmm2 = smallpres
       xmm3 = cvisc
       r8 = flux pointer
    */
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $352, %rsp
    
    /* Save parameters */
    mov %rdi, %r12        /* n */
    mov %rsi, %r13        /* q */
    mov %rdx, %r14        /* shock */
    mov %rcx, %r15        /* hybrid */
    movsd %xmm0, (%rsp)   /* tiny at rsp+0 */
    movsd %xmm1, 8(%rsp)  /* smalldens at rsp+8 */
    movsd %xmm2, 16(%rsp) /* smallpres at rsp+16 */
    movsd %xmm3, 24(%rsp) /* cvisc at rsp+24 */
    mov %r8, 32(%rsp)     /* flux pointer at rsp+32 */
    
    /* prevp array at rsp+40 (7 doubles = 56 bytes) */
    /* qm array at rsp+96 (7 doubles = 56 bytes) */
    /* qp array at rsp+152 (7 doubles = 56 bytes) */
    /* F array at rsp+208 (5 doubles = 40 bytes) */
    
    mov $-1, %rbx        /* c = -1 */
    
.loop_main:
    cmp %r12, %rbx
    jg .loop_end
    
    /* Call flattening(q, c) - returns f in xmm0 */
    mov %rbx, %rax
    add $G, %rax
    imul $56, %rax       /* 7*8 */
    lea (%r13, %rax), %rdi  /* &Q(c, 0) */
    mov %rbx, %rsi
    call .flattening_func
    movsd %xmm0, 192(%rsp)  /* Save f */
    
    /* Call reconstruct(q, c, f, smalldens, smallpres, qm, qp) */
    mov %r13, %rdi
    mov %rbx, %rsi
    movsd 8(%rsp), %xmm2   /* smalldens */
    movsd 16(%rsp), %xmm3  /* smallpres */
    lea 96(%rsp), %rcx     /* &qm */
    lea 152(%rsp), %rdx    /* &qp */
    movsd 192(%rsp), %xmm0 /* f */
    call .reconstruct_func
    
    cmp $0, %rbx
    jl .skip_riemann
    
    /* Prepare for riemann solver */
    lea 40(%rsp), %rax     /* prevp */
    lea 96(%rsp), %rcx     /* qm */
    
    /* Check if using HLL: hybrid && (shock[c] || shock[c+1]) */
    xor %r9d, %r9d
    cmp $0, %r15
    je .no_hll
    mov (%r14, %rbx, 8), %r10d      /* shock[c] */
    mov 8(%r14, %rbx, 8), %r11d    /* shock[c+1] */
    or %r11d, %r10d
    mov %r10d, %r9d
.no_hll:
    
    /* Call riemann(prevp, qm, r9d, tiny, F) */
    mov %rax, %rdi        /* L = prevp */
    mov %rcx, %rsi        /* R = qm */
    mov %r9, %rdx         /* hll */
    movsd (%rsp), %xmm0   /* tiny */
    lea 208(%rsp), %rcx   /* F output */
    call .riemann_func
    
    /* Apply viscosity */
    mov %rbx, %rax
    sub $1, %rax
    add $G, %rax
    imul $56, %rax
    lea (%r13, %rax), %rsi  /* a = &Q(c-1, 0) */
    
    mov %rbx, %rax
    add $G, %rax
    imul $56, %rax
    lea (%r13, %rax), %rdi  /* b = &Q(c, 0) */
    
    /* d = -(b[VELX] - a[VELX]) */
    movsd 8(%rdi), %xmm0   /* b[VELX] */
    movsd 8(%rsi), %xmm1   /* a[VELX] */
    subsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    
    /* avisc = cvisc * (d > 0 ? d : 0) */
    movsd 24(%rsp), %xmm0    /* cvisc */
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    
    /* Compute ea and eb */
    movsd (%rsi), %xmm1       /* a[DENS] */
    movsd 8(%rsi), %xmm2      /* a[VELX] */
    movsd 16(%rsi), %xmm3     /* a[VELY] */
    movsd 24(%rsi), %xmm4     /* a[VELZ] */
    movsd 48(%rsi), %xmm5     /* a[RHOE] */
    
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    mulsd %xmm4, %xmm4
    addsd %xmm3, %xmm2
    addsd %xmm4, %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    movsd .const_half, %xmm2
    mulsd %xmm2, %xmm3
    addsd %xmm5, %xmm3        /* ea in xmm3 */
    
    movsd (%rdi), %xmm1       /* b[DENS] */
    movsd 8(%rdi), %xmm2      /* b[VELX] */
    movsd 16(%rdi), %xmm4     /* b[VELY] */
    movsd 24(%rdi), %xmm5     /* b[VELZ] */
    movsd 48(%rdi), %xmm6     /* b[RHOE] */
    
    mulsd %xmm2, %xmm2
    mulsd %xmm4, %xmm4
    mulsd %xmm5, %xmm5
    addsd %xmm4, %xmm2
    addsd %xmm5, %xmm2
    movsd %xmm1, %xmm4
    mulsd %xmm2, %xmm4
    movsd .const_half, %xmm2
    mulsd %xmm2, %xmm4
    addsd %xmm6, %xmm4        /* eb in xmm4 */
    
    /* Add viscous corrections to F */
    lea 208(%rsp), %r10  /* F */
    movsd (%rsi), %xmm2   /* a[DENS] */
    movsd (%rdi), %xmm5   /* b[DENS] */
    movsd %xmm0, %xmm7
    subsd %xmm5, %xmm7
    mulsd %xmm0, %xmm7
    addsd (%r10), %xmm7
    movsd %xmm7, (%r10)
    
    /* Flux[1] */
    movsd (%rsi), %xmm7
    mulsd 8(%rsi), %xmm7
    movsd (%rdi), %xmm9
    mulsd 8(%rdi), %xmm9
    subsd %xmm9, %xmm7
    mulsd %xmm0, %xmm7
    addsd 8(%r10), %xmm7
    movsd %xmm7, 8(%r10)
    
    /* Flux[2] */
    movsd (%rsi), %xmm7
    mulsd 16(%rsi), %xmm7
    movsd (%rdi), %xmm9
    mulsd 16(%rdi), %xmm9
    subsd %xmm9, %xmm7
    mulsd %xmm0, %xmm7
    addsd 16(%r10), %xmm7
    movsd %xmm7, 16(%r10)
    
    /* Flux[3] */
    movsd (%rsi), %xmm7
    mulsd 24(%rsi), %xmm7
    movsd (%rdi), %xmm9
    mulsd 24(%rdi), %xmm9
    subsd %xmm9, %xmm7
    mulsd %xmm0, %xmm7
    addsd 24(%r10), %xmm7
    movsd %xmm7, 24(%r10)
    
    /* Flux[4] */
    movsd %xmm3, %xmm7
    subsd %xmm4, %xmm7
    mulsd %xmm0, %xmm7
    addsd 32(%r10), %xmm7
    movsd %xmm7, 32(%r10)
    
    /* Copy F to flux array */
    mov 32(%rsp), %rax   /* flux pointer */
    mov %rbx, %rcx
    imul $40, %rcx        /* 5*8 */
    mov $0, %r11
.copy_flux:
    cmp $5, %r11
    jge .copy_done
    movsd (%r10, %r11, 8), %xmm7
    movsd %xmm7, (%rax, %rcx)
    add $8, %rcx
    inc %r11
    jmp .copy_flux
    
.copy_done:
.skip_riemann:
    
    /* prevp = qp */
    lea 152(%rsp), %rax  /* qp */
    lea 40(%rsp), %rcx   /* prevp */
    mov $0, %r11
.copy_prevp:
    cmp $7, %r11
    jge .copy_prevp_done
    movsd (%rax, %r11, 8), %xmm7
    movsd %xmm7, (%rcx, %r11, 8)
    inc %r11
    jmp .copy_prevp
    
.copy_prevp_done:
    inc %rbx
    jmp .loop_main
    
.loop_end:
    add $352, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* Inline helper functions */

.flattening_func:
    /* rdi = &Q(c, 0), rsi = c */
    /* Returns f in xmm0 */
    movsd .const_one, %xmm0
    mov %rsi, %rcx
    sub $1, %rcx
    
.flatten_loop:
    cmp %rsi, %rcx
    jg .flatten_done
    
    /* Calculate pressures and differences */
    mov %rcx, %rax
    add $1, %rax
    add $G, %rax
    imul $56, %rax
    mov %rcx, %r9
    sub $1, %r9
    add $G, %r9
    imul $56, %r9
    
    movsd 32(%r13, %rax), %xmm1   /* Q(ii+1, PRES) */
    movsd 32(%r13, %r9), %xmm2    /* Q(ii-1, PRES) */
    subsd %xmm2, %xmm1               /* dp */
    
    mov %rcx, %rax
    add $2, %rax
    add $G, %rax
    imul $56, %rax
    mov %rcx, %r9
    sub $2, %r9
    add $G, %r9
    imul $56, %r9
    
    movsd 32(%r13, %rax), %xmm3   /* Q(ii+2, PRES) */
    movsd 32(%r13, %r9), %xmm4    /* Q(ii-2, PRES) */
    subsd %xmm4, %xmm3               /* dp2 */
    
    /* ad = abs(dp), ad2 = abs(dp2) */
    movsd %xmm1, %xmm5
    movsd %xmm3, %xmm6
    andpd .const_abs_mask, %xmm5
    andpd .const_abs_mask, %xmm6
    
    /* beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99) */
    movsd .const_1e99, %xmm7
    maxsd %xmm7, %xmm6
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7               /* beta */
    
    /* z = ad / (Q(ii, GAMC) * Q(ii, PRES)) */
    mov %rcx, %rax
    add $G, %rax
    imul $56, %rax
    movsd 40(%r13, %rax), %xmm8   /* Q(ii, GAMC) */
    movsd 32(%r13, %rax), %xmm9   /* Q(ii, PRES) */
    mulsd %xmm9, %xmm8
    movsd %xmm5, %xmm9
    divsd %xmm8, %xmm9               /* z */
    
    /* f calculation */
    movsd .const_085, %xmm10
    subsd %xmm7, %xmm10              /* 0.85 - beta */
    movsd .const_010, %xmm7
    divsd %xmm7, %xmm10              /* (0.85-beta)/(0.85-0.75) */
    movsd .const_one, %xmm7
    minsd %xmm7, %xmm10
    xorpd %xmm7, %xmm7
    maxsd %xmm7, %xmm10              /* f */
    
    /* Check velocity condition */
    mov %rcx, %rax
    add $1, %rax
    add $G, %rax
    imul $56, %rax
    mov %rcx, %r9
    sub $1, %r9
    add $G, %r9
    imul $56, %r9
    
    movsd 8(%r13, %rax), %xmm11   /* Q(ii+1, VELX) */
    movsd 8(%r13, %r9), %xmm12    /* Q(ii-1, VELX) */
    
    comisd %xmm12, %xmm11
    jae .flatten_else
    
    /* fz = (0.75 - z) / 0.5 */
    movsd .const_075, %xmm7
    subsd %xmm9, %xmm7
    movsd .const_050, %xmm8
    divsd %xmm8, %xmm7
    movsd .const_one, %xmm8
    minsd %xmm8, %xmm7
    maxsd %xmm7, %xmm10
    jmp .flatten_next
    
.flatten_else:
    movsd .const_one, %xmm10
    
.flatten_next:
    minsd %xmm10, %xmm0
    inc %rcx
    jmp .flatten_loop
    
.flatten_done:
    ret

.reconstruct_func:
    /* rdi = q, rsi = c, xmm0 = f, xmm2 = smalldens, xmm3 = smallpres */
    /* rcx = qm, rdx = qp */
    push %rbx
    sub $80, %rsp
    
    mov %rdi, %r8        /* q */
    mov %rsi, %r9        /* c */
    movsd %xmm0, 64(%rsp)  /* f */
    movsd %xmm2, 72(%rsp)  /* smalldens */
    
    xor %r10, %r10       /* v = 0 */
    
.recon_loop:
    cmp $7, %r10
    jge .recon_finish
    
    /* Get stencil values */
    mov %r9, %rax
    sub $2, %rax
    add $G, %rax
    imul $56, %rax
    movsd (%r8, %rax), %xmm0  /* s0 */
    add %r10, %rax
    movsd (%r8, %rax), %xmm0  /* s0 with offset */
    
    mov %r9, %rax
    sub $1, %rax
    add $G, %rax
    imul $56, %rax
    add %r10, %rax
    movsd (%r8, %rax), %xmm1  /* s1 */
    
    mov %r9, %rax
    add $G, %rax
    imul $56, %rax
    add %r10, %rax
    movsd (%r8, %rax), %xmm2  /* s2 */
    
    mov %r9, %rax
    add $1, %rax
    add $G, %rax
    imul $56, %rax
    add %r10, %rax
    movsd (%r8, %rax), %xmm3  /* s3 */
    
    mov %r9, %rax
    add $2, %rax
    add $G, %rax
    imul $56, %rax
    add %r10, %rax
    movsd (%r8, %rax), %xmm4  /* s4 */
    
    /* Compute smoothness indicators */
    /* b1 = 13/12 * (s0-2*s1+s2)^2 + 1/4 * (s0-4*s1+3*s2)^2 */
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    mulsd .const_two, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm7, %xmm5               /* t = s0-2*s1+s2 */
    
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd .const_four, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd .const_three, %xmm7
    addsd %xmm7, %xmm6               /* u = s0-4*s1+3*s2 */
    
    mulsd %xmm5, %xmm5
    mulsd %xmm6, %xmm6
    movsd %xmm5, %xmm7
    mulsd .const_b13, %xmm7
    movsd %xmm6, %xmm8
    mulsd .const_025, %xmm8
    addsd %xmm8, %xmm7               /* b1 */
    movsd %xmm7, (%rsp)
    
    /* b2 = 13/12 * (s1-2*s2+s3)^2 + 1/4 * (s1-s3)^2 */
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    movsd %xmm3, %xmm7
    mulsd .const_two, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm7, %xmm5               /* t = s1-2*s2+s3 */
    
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6               /* u = s1-s3 */
    
    mulsd %xmm5, %xmm5
    mulsd %xmm6, %xmm6
    movsd %xmm5, %xmm7
    mulsd .const_b13, %xmm7
    movsd %xmm6, %xmm8
    mulsd .const_025, %xmm8
    addsd %xmm8, %xmm7               /* b2 */
    movsd %xmm7, 8(%rsp)
    
    /* b3 = 13/12 * (s2-2*s3+s4)^2 + 1/4 * (3*s2-4*s3+s4)^2 */
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    movsd %xmm4, %xmm7
    mulsd .const_two, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm7, %xmm5               /* t = s2-2*s3+s4 */
    
    movsd %xmm2, %xmm6
    mulsd .const_three, %xmm6
    movsd %xmm3, %xmm7
    mulsd .const_four, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6               /* u = 3*s2-4*s3+s4 */
    
    mulsd %xmm5, %xmm5
    mulsd %xmm6, %xmm6
    movsd %xmm5, %xmm7
    mulsd .const_b13, %xmm7
    movsd %xmm6, %xmm8
    mulsd .const_025, %xmm8
    addsd %xmm8, %xmm7               /* b3 */
    movsd %xmm7, 16(%rsp)
    
    /* tau = |b1 - b3| */
    movsd (%rsp), %xmm5
    movsd 16(%rsp), %xmm6
    subsd %xmm6, %xmm5
    andpd .const_abs_mask, %xmm5
    movsd %xmm5, 24(%rsp)
    
    /* weights with tau */
    movsd (%rsp), %xmm5
    movsd 24(%rsp), %xmm6
    addsd .const_eps, %xmm5
    divsd %xmm5, %xmm6
    addsd .const_one, %xmm6
    movsd .const_01, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm7, 32(%rsp)
    
    movsd 8(%rsp), %xmm5
    movsd 24(%rsp), %xmm6
    addsd .const_eps, %xmm5
    divsd %xmm5, %xmm6
    addsd .const_one, %xmm6
    movsd .const_06, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm7, 40(%rsp)
    
    movsd 16(%rsp), %xmm5
    movsd 24(%rsp), %xmm6
    addsd .const_eps, %xmm5
    divsd %xmm5, %xmm6
    addsd .const_one, %xmm6
    movsd .const_03, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm7, 48(%rsp)
    
    movsd 32(%rsp), %xmm5
    movsd 40(%rsp), %xmm6
    movsd 48(%rsp), %xmm7
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5               /* sum */
    movsd %xmm5, 56(%rsp)
    
    movsd .const_one, %xmm5
    divsd 56(%rsp), %xmm5           /* inv */
    
    /* up = weighted average + flattening */
    xorpd %xmm6, %xmm6
    
    movsd 32(%rsp), %xmm7
    mulsd %xmm5, %xmm7
    movsd .const_2o6, %xmm8
    mulsd %xmm0, %xmm8
    movsd .const_7o6, %xmm9
    mulsd %xmm1, %xmm9
    subsd %xmm9, %xmm8
    movsd .const_11o6, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6
    
    movsd 40(%rsp), %xmm7
    mulsd %xmm5, %xmm7
    movsd .const_1o6, %xmm8
    mulsd %xmm1, %xmm8
    xorpd %xmm9, %xmm9
    subsd %xmm8, %xmm9
    movsd .const_5o6, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm9
    movsd .const_2o6, %xmm8
    mulsd %xmm3, %xmm8
    addsd %xmm8, %xmm9
    mulsd %xmm9, %xmm7
    addsd %xmm7, %xmm6
    
    movsd 48(%rsp), %xmm7
    mulsd %xmm5, %xmm7
    movsd .const_2o6, %xmm8
    mulsd %xmm2, %xmm8
    movsd .const_5o6, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm8
    movsd .const_1o6, %xmm9
    mulsd %xmm4, %xmm9
    subsd %xmm9, %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6
    
    /* Apply flattening */
    movsd 64(%rsp), %xmm7
    movsd %xmm6, %xmm8
    mulsd %xmm7, %xmm8
    movsd .const_one, %xmm9
    subsd %xmm7, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, 16(%rsp)           /* up */
    
    /* Similar for um (left stencil) */
    xorpd %xmm6, %xmm6
    
    movsd 32(%rsp), %xmm7
    mulsd %xmm5, %xmm7
    movsd .const_1o6, %xmm8
    mulsd %xmm0, %xmm8
    xorpd %xmm9, %xmm9
    subsd %xmm8, %xmm9
    movsd .const_5o6, %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm8, %xmm9
    movsd .const_2o6, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm9
    mulsd %xmm9, %xmm7
    addsd %xmm7, %xmm6
    
    movsd 40(%rsp), %xmm7
    mulsd %xmm5, %xmm7
    movsd .const_2o6, %xmm8
    mulsd %xmm1, %xmm8
    movsd .const_5o6, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    movsd .const_1o6, %xmm9
    mulsd %xmm3, %xmm9
    subsd %xmm9, %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6
    
    movsd 48(%rsp), %xmm7
    mulsd %xmm5, %xmm7
    movsd .const_11o6, %xmm8
    mulsd %xmm2, %xmm8
    movsd .const_7o6, %xmm9
    mulsd %xmm3, %xmm9
    subsd %xmm9, %xmm8
    movsd .const_2o6, %xmm9
    mulsd %xmm4, %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6
    
    movsd 64(%rsp), %xmm7
    movsd %xmm6, %xmm8
    mulsd %xmm7, %xmm8
    movsd .const_one, %xmm9
    subsd %xmm7, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, 24(%rsp)           /* um */
    
    /* Check monotonicity */
    movsd 16(%rsp), %xmm7
    subsd %xmm2, %xmm7
    movsd %xmm2, %xmm8
    subsd 24(%rsp), %xmm8
    mulsd %xmm8, %xmm7
    xorpd %xmm8, %xmm8
    comisd %xmm8, %xmm7
    jg .no_limit
    
    movsd %xmm2, 16(%rsp)
    movsd %xmm2, 24(%rsp)
    
.no_limit:
    movsd 16(%rsp), %xmm0
    movsd 24(%rsp), %xmm1
    movsd %xmm0, (%rdx, %r10, 8)
    movsd %xmm1, (%rcx, %r10, 8)
    
    inc %r10
    jmp .recon_loop
    
.recon_finish:
    /* Clamp densities and pressures */
    movsd 72(%rsp), %xmm0
    movsd (%rdx), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%rdx)
    
    movsd 16(%rsp), %xmm3
    movsd 32(%rdx), %xmm1
    maxsd %xmm3, %xmm1
    movsd %xmm1, 32(%rdx)
    
    movsd (%rcx), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%rcx)
    
    movsd 32(%rcx), %xmm1
    maxsd %xmm3, %xmm1
    movsd %xmm1, 32(%rcx)
    
    add $80, %rsp
    pop %rbx
    ret

.riemann_func:
    /* rdi = L, rsi = R, rdx = hll, xmm0 = tiny, rcx = F */
    push %rbx
    sub $240, %rsp
    
    /* Check if trivial */
    movsd (%rdi), %xmm1
    movsd (%rsi), %xmm2
    comisd %xmm0, %xmm1
    ja .not_trivial_l
    
    xorpd %xmm1, %xmm1
    comisd (%rdi), %xmm1
    jge .trivial
    
.not_trivial_l:
    comisd %xmm0, %xmm2
    ja .not_trivial_r
    xorpd %xmm1, %xmm1
    comisd (%rsi), %xmm1
    jge .trivial
    
.not_trivial_r:
    movsd 32(%rdi), %xmm1
    comisd %xmm0, %xmm1
    ja .not_trivial_pl
    xorpd %xmm1, %xmm1
    comisd 32(%rdi), %xmm1
    jge .trivial
    
.not_trivial_pl:
    movsd 32(%rsi), %xmm1
    comisd %xmm0, %xmm1
    ja .not_trivial_pr
    xorpd %xmm1, %xmm1
    comisd 32(%rsi), %xmm1
    jge .trivial
    
.not_trivial_pr:
    /* Compute wave speeds */
    movsd 40(%rdi), %xmm1
    movsd 32(%rdi), %xmm2
    mulsd %xmm2, %xmm1
    movsd (%rdi), %xmm2
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1              /* cL */
    movsd %xmm1, (%rsp)
    
    movsd 40(%rsi), %xmm1
    movsd 32(%rsi), %xmm2
    mulsd %xmm2, %xmm1
    movsd (%rsi), %xmm2
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1              /* cR */
    movsd %xmm1, 8(%rsp)
    
    movsd 8(%rdi), %xmm1
    movsd (%rsp), %xmm2
    subsd %xmm2, %xmm1               /* uL - cL */
    movsd 8(%rsi), %xmm2
    movsd 8(%rsp), %xmm3
    subsd %xmm3, %xmm2               /* uR - cR */
    minsd %xmm2, %xmm1
    movsd %xmm1, 16(%rsp)           /* SL */
    
    movsd 8(%rdi), %xmm1
    movsd (%rsp), %xmm2
    addsd %xmm2, %xmm1               /* uL + cL */
    movsd 8(%rsi), %xmm2
    movsd 8(%rsp), %xmm3
    addsd %xmm3, %xmm2               /* uR + cR */
    maxsd %xmm2, %xmm1
    movsd %xmm1, 24(%rsp)           /* SR */
    
    /* Compute conservative variables and fluxes */
    movsd 8(%rdi), %xmm1
    movsd 16(%rdi), %xmm2
    movsd 24(%rdi), %xmm3
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    movsd %xmm1, 32(%rsp)           /* u2L */
    
    movsd 8(%rsi), %xmm1
    movsd 16(%rsi), %xmm2
    movsd 24(%rsi), %xmm3
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    movsd %xmm1, 40(%rsp)           /* u2R */
    
    /* UL */
    movsd (%rdi), %xmm1
    movsd %xmm1, 48(%rsp)           /* UL[0] */
    movsd %xmm1, %xmm2
    mulsd 8(%rdi), %xmm2
    movsd %xmm2, 56(%rsp)           /* UL[1] */
    movsd %xmm1, %xmm2
    mulsd 16(%rdi), %xmm2
    movsd %xmm2, 64(%rsp)           /* UL[2] */
    movsd %xmm1, %xmm2
    mulsd 24(%rdi), %xmm2
    movsd %xmm2, 72(%rsp)           /* UL[3] */
    
    movsd .const_half, %xmm1
    movsd (%rdi), %xmm2
    mulsd 32(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd 48(%rdi), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 80(%rsp)           /* UL[4] */
    
    /* UR */
    movsd (%rsi), %xmm1
    movsd %xmm1, 88(%rsp)           /* UR[0] */
    movsd %xmm1, %xmm2
    mulsd 8(%rsi), %xmm2
    movsd %xmm2, 96(%rsp)           /* UR[1] */
    movsd %xmm1, %xmm2
    mulsd 16(%rsi), %xmm2
    movsd %xmm2, 104(%rsp)          /* UR[2] */
    movsd %xmm1, %xmm2
    mulsd 24(%rsi), %xmm2
    movsd %xmm2, 112(%rsp)          /* UR[3] */
    
    movsd .const_half, %xmm1
    movsd (%rsi), %xmm2
    mulsd 40(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    movsd 48(%rsi), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 120(%rsp)          /* UR[4] */
    
    /* FL */
    movsd (%rdi), %xmm1
    movsd 8(%rdi), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, 128(%rsp)          /* FL[0] */
    movsd %xmm1, %xmm2
    mulsd 8(%rdi), %xmm2
    movsd 32(%rdi), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, 136(%rsp)          /* FL[1] */
    movsd 128(%rsp), %xmm2
    mulsd 16(%rdi), %xmm2
    movsd %xmm2, 144(%rsp)          /* FL[2] */
    movsd 128(%rsp), %xmm2
    mulsd 24(%rdi), %xmm2
    movsd %xmm2, 152(%rsp)          /* FL[3] */
    movsd 80(%rsp), %xmm1
    movsd 32(%rdi), %xmm2
    addsd %xmm2, %xmm1
    movsd 8(%rdi), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, 160(%rsp)          /* FL[4] */
    
    /* FR */
    movsd (%rsi), %xmm1
    movsd 8(%rsi), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, 168(%rsp)          /* FR[0] */
    movsd %xmm1, %xmm2
    mulsd 8(%rsi), %xmm2
    movsd 32(%rsi), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, 176(%rsp)          /* FR[1] */
    movsd 168(%rsp), %xmm2
    mulsd 16(%rsi), %xmm2
    movsd %xmm2, 184(%rsp)          /* FR[2] */
    movsd 168(%rsp), %xmm2
    mulsd 24(%rsi), %xmm2
    movsd %xmm2, 192(%rsp)          /* FR[3] */
    movsd 120(%rsp), %xmm1
    movsd 32(%rsi), %xmm2
    addsd %xmm2, %xmm1
    movsd 8(%rsi), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, 200(%rsp)          /* FR[4] */
    
    /* HLL or HLLC solver - simplified HLL implementation */
    cmp $0, %rdx
    je .use_hllc
    
.use_hll:
    movsd 16(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jle .hll_check_sr
    
    xor %rax, %rax
.hll_copy_fl:
    cmp $5, %rax
    jge .hll_done
    movsd 128(%rsp, %rax, 8), %xmm1
    movsd %xmm1, (%rcx, %rax, 8)
    inc %rax
    jmp .hll_copy_fl
    
.hll_check_sr:
    movsd 24(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .hll_middle
    
    xor %rax, %rax
.hll_copy_fr:
    cmp $5, %rax
    jge .hll_done
    movsd 168(%rsp, %rax, 8), %xmm1
    movsd %xmm1, (%rcx, %rax, 8)
    inc %rax
    jmp .hll_copy_fr
    
.hll_middle:
    movsd 24(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    subsd %xmm1, %xmm0               /* SR - SL */
    
    xor %rax, %rax
.hll_middle_loop:
    cmp $5, %rax
    jge .hll_done
    
    movsd 24(%rsp), %xmm1
    movsd 128(%rsp, %rax, 8), %xmm2
    mulsd %xmm2, %xmm1
    movsd 16(%rsp), %xmm2
    movsd 168(%rsp, %rax, 8), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    movsd 16(%rsp), %xmm2
    movsd 24(%rsp), %xmm3
    movsd 88(%rsp, %rax, 8), %xmm4
    movsd 48(%rsp, %rax, 8), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm3, %xmm2
    mulsd %xmm4, %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm0, %xmm1
    
    movsd %xmm1, (%rcx, %rax, 8)
    inc %rax
    jmp .hll_middle_loop
    
.hll_done:
    jmp .riemann_end
    
.use_hllc:
    # Simplified implementation: just use FL for now
    xor %rax, %rax
.hllc_copy_loop:
    cmp $5, %rax
    jge .riemann_end
    movsd 128(%rsp, %rax, 8), %xmm1
    movsd %xmm1, (%rcx, %rax, 8)
    inc %rax
    jmp .hllc_copy_loop
    
.trivial:
    xor %rax, %rax
.trivial_loop:
    cmp $5, %rax
    jge .riemann_end
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rcx, %rax, 8)
    inc %rax
    jmp .trivial_loop
    
.riemann_end:
    add $240, %rsp
    pop %rbx
    ret

# Constants
.align 16
.const_zero:        .double 0.0
.const_one:         .double 1.0
.const_half:        .double 0.5
.const_two:         .double 2.0
.const_three:       .double 3.0
.const_four:        .double 4.0
.const_025:         .double 0.25
.const_010:         .double 0.10
.const_01:          .double 0.1
.const_03:          .double 0.3
.const_06:          .double 0.6
.const_050:         .double 0.50
.const_075:         .double 0.75
.const_085:         .double 0.85
.const_1e99:        .double 1.0e-99
.const_eps:         .double 1.0e-36
.const_b13:         .double 1.083333333333333
.const_1o6:         .double 0.166666666666667
.const_2o6:         .double 0.333333333333333
.const_5o6:         .double 0.833333333333333
.const_7o6:         .double 1.166666666666667
.const_11o6:        .double 1.833333333333333
.const_abs_mask:    .quad 0x7fffffffffffffff
                    .quad 0x7fffffffffffffff
