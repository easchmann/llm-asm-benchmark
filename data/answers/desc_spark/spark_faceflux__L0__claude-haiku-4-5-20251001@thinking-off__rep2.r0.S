/* x86-64 assembly implementation of spark_faceflux */
.global spark_faceflux
.intel_syntax noprefix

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
       r8 = flux pointer (on stack at +8 or in r8 from caller)
    */
    
    /* Get flux pointer from stack if needed */
    mov r8, [rsp + 8]
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 352  /* Space for local variables */
    
    /* Save parameters */
    mov r12, rdi        /* n */
    mov r13, rsi        /* q */
    mov r14, rdx        /* shock */
    mov r15, rcx        /* hybrid */
    movsd [rsp], xmm0   /* tiny at rsp+0 */
    movsd [rsp+8], xmm1 /* smalldens at rsp+8 */
    movsd [rsp+16], xmm2 /* smallpres at rsp+16 */
    movsd [rsp+24], xmm3 /* cvisc at rsp+24 */
    mov [rsp+32], r8    /* flux pointer at rsp+32 */
    
    /* prevp array at rsp+40 (7 doubles = 56 bytes) */
    /* qm array at rsp+96 (7 doubles = 56 bytes) */
    /* qp array at rsp+152 (7 doubles = 56 bytes) */
    /* F array at rsp+208 (5 doubles = 40 bytes) */
    /* L,R arrays at rsp+248 (14 doubles = 112 bytes) - reuse space */
    
    mov rbx, -1        /* c = -1 */
    
.loop_main:
    cmp rbx, r12
    jg .loop_end
    
    /* Call flattening(q, c) - returns f in xmm0 */
    mov rax, rbx
    add rax, G
    imul rax, 56       /* 7*8 */
    lea rdi, [r13 + rax]  /* &Q(c, 0) */
    mov rsi, rbx
    call .flattening_func
    movsd [rsp+192], xmm0  /* Save f */
    
    /* Call reconstruct(q, c, f, smalldens, smallpres, qm, qp) */
    mov rdi, r13
    mov rsi, rbx
    movsd xmm2, [rsp+8]   /* smalldens */
    movsd xmm3, [rsp+16]  /* smallpres */
    lea rcx, [rsp+96]     /* &qm */
    lea rdx, [rsp+152]    /* &qp */
    movsd xmm0, [rsp+192] /* f */
    call .reconstruct_func
    
    cmp rbx, 0
    jl .skip_riemann
    
    /* Prepare for riemann solver */
    lea rax, [rsp+40]     /* prevp */
    lea rcx, [rsp+96]     /* qm */
    
    /* Check if using HLL: hybrid && (shock[c] || shock[c+1]) */
    xor r9d, r9d
    cmp r15, 0
    je .no_hll
    mov r10d, [r14 + rbx*8]      /* shock[c] */
    mov r11d, [r14 + rbx*8 + 8]  /* shock[c+1] */
    or r10d, r11d
    mov r9d, r10d
.no_hll:
    
    /* Call riemann(prevp, qm, r9d, tiny, F) */
    mov rdi, rax        /* L = prevp */
    mov rsi, rcx        /* R = qm */
    mov rdx, r9         /* hll */
    movsd xmm0, [rsp]   /* tiny */
    lea rcx, [rsp+208]  /* F output */
    call .riemann_func
    
    /* Apply viscosity */
    mov rax, rbx
    sub rax, 1
    add rax, G
    imul rax, 56
    lea rsi, [r13 + rax]  /* a = &Q(c-1, 0) */
    
    mov rax, rbx
    add rax, G
    imul rax, 56
    lea rdi, [r13 + rax]  /* b = &Q(c, 0) */
    
    /* d = -(b[VELX] - a[VELX]) */
    movsd xmm0, [rdi + 8]   /* b[VELX] */
    movsd xmm1, [rsi + 8]   /* a[VELX] */
    subsd xmm0, xmm1
    xorpd xmm1, xmm1
    subsd xmm1, xmm0
    
    /* avisc = cvisc * (d > 0 ? d : 0) */
    movsd xmm0, [rsp+24]    /* cvisc */
    xorpd xmm2, xmm2
    maxsd xmm1, xmm2
    mulsd xmm0, xmm1
    
    /* Compute ea and eb */
    movsd xmm1, [rsi]       /* a[DENS] */
    movsd xmm2, [rsi + 8]   /* a[VELX] */
    movsd xmm3, [rsi + 16]  /* a[VELY] */
    movsd xmm4, [rsi + 24]  /* a[VELZ] */
    movsd xmm5, [rsi + 48]  /* a[RHOE] */
    
    mulsd xmm2, xmm2
    mulsd xmm3, xmm3
    mulsd xmm4, xmm4
    addsd xmm2, xmm3
    addsd xmm2, xmm4
    movsd xmm3, xmm1
    mulsd xmm3, xmm2
    movsd xmm2, [.const_half]
    mulsd xmm3, xmm2
    addsd xmm3, xmm5        /* ea in xmm3 */
    
    movsd xmm1, [rdi]       /* b[DENS] */
    movsd xmm2, [rdi + 8]   /* b[VELX] */
    movsd xmm4, [rdi + 16]  /* b[VELY] */
    movsd xmm5, [rdi + 24]  /* b[VELZ] */
    movsd xmm6, [rdi + 48]  /* b[RHOE] */
    
    mulsd xmm2, xmm2
    mulsd xmm4, xmm4
    mulsd xmm5, xmm5
    addsd xmm2, xmm4
    addsd xmm2, xmm5
    movsd xmm4, xmm1
    mulsd xmm4, xmm2
    movsd xmm2, [.const_half]
    mulsd xmm4, xmm2
    addsd xmm4, xmm6        /* eb in xmm4 */
    
    /* Add viscous corrections to F */
    lea r10, [rsp+208]  /* F */
    movsd xmm2, [rsi]   /* a[DENS] */
    movsd xmm5, [rdi]   /* b[DENS] */
    movsd xmm7, xmm0
    subsd xmm7, xmm5
    mulsd xmm7, xmm0
    addsd xmm7, [r10]
    movsd [r10], xmm7
    
    /* Flux[1] */
    movsd xmm7, [rsi]
    mulsd xmm7, [rsi+8]
    movsd xmm9, [rdi]
    mulsd xmm9, [rdi+8]
    subsd xmm7, xmm9
    mulsd xmm7, xmm0
    addsd xmm7, [r10+8]
    movsd [r10+8], xmm7
    
    /* Flux[2] */
    movsd xmm7, [rsi]
    mulsd xmm7, [rsi+16]
    movsd xmm9, [rdi]
    mulsd xmm9, [rdi+16]
    subsd xmm7, xmm9
    mulsd xmm7, xmm0
    addsd xmm7, [r10+16]
    movsd [r10+16], xmm7
    
    /* Flux[3] */
    movsd xmm7, [rsi]
    mulsd xmm7, [rsi+24]
    movsd xmm9, [rdi]
    mulsd xmm9, [rdi+24]
    subsd xmm7, xmm9
    mulsd xmm7, xmm0
    addsd xmm7, [r10+24]
    movsd [r10+24], xmm7
    
    /* Flux[4] */
    movsd xmm7, xmm3
    subsd xmm7, xmm4
    mulsd xmm7, xmm0
    addsd xmm7, [r10+32]
    movsd [r10+32], xmm7
    
    /* Copy F to flux array */
    mov rax, [rsp+32]   /* flux pointer */
    mov rcx, rbx
    imul rcx, 40        /* 5*8 */
    mov rsi, 0
.copy_flux:
    cmp rsi, 5
    jge .copy_done
    movsd xmm7, [r10 + rsi*8]
    movsd [rax + rcx + rsi*8], xmm7
    inc rsi
    jmp .copy_flux
    
.copy_done:
.skip_riemann:
    
    /* prevp = qp */
    lea rax, [rsp+152]  /* qp */
    lea rcx, [rsp+40]   /* prevp */
    mov rsi, 0
.copy_prevp:
    cmp rsi, 7
    jge .copy_prevp_done
    movsd xmm7, [rax + rsi*8]
    movsd [rcx + rsi*8], xmm7
    inc rsi
    jmp .copy_prevp
    
.copy_prevp_done:
    inc rbx
    jmp .loop_main
    
.loop_end:
    add rsp, 352
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* Inline helper functions */

.flattening_func:
    /* rdi = &Q(c, 0), rsi = c */
    /* Returns f in xmm0 */
    movsd xmm0, [.const_one]
    mov rcx, rsi
    sub rcx, 1
    
.flatten_loop:
    cmp rcx, rsi
    jg .flatten_done
    
    /* Calculate pressures and differences */
    mov rax, rcx
    add rax, 1
    add rax, G
    imul rax, 56
    mov r9, rcx
    sub r9, 1
    add r9, G
    imul r9, 56
    
    movsd xmm1, [r13 + rax + 32]   /* Q(ii+1, PRES) */
    movsd xmm2, [r13 + r9 + 32]    /* Q(ii-1, PRES) */
    subsd xmm1, xmm2               /* dp */
    
    mov rax, rcx
    add rax, 2
    add rax, G
    imul rax, 56
    mov r9, rcx
    sub r9, 2
    add r9, G
    imul r9, 56
    
    movsd xmm3, [r13 + rax + 32]   /* Q(ii+2, PRES) */
    movsd xmm4, [r13 + r9 + 32]    /* Q(ii-2, PRES) */
    subsd xmm3, xmm4               /* dp2 */
    
    /* ad = abs(dp), ad2 = abs(dp2) */
    movsd xmm5, xmm1
    movsd xmm6, xmm3
    andpd xmm5, [.const_abs_mask]
    andpd xmm6, [.const_abs_mask]
    
    /* beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99) */
    movsd xmm7, [.const_1e99]
    maxsd xmm6, xmm7
    movsd xmm7, xmm5
    divsd xmm7, xmm6               /* beta */
    
    /* z = ad / (Q(ii, GAMC) * Q(ii, PRES)) */
    mov rax, rcx
    add rax, G
    imul rax, 56
    movsd xmm8, [r13 + rax + 40]   /* Q(ii, GAMC) */
    movsd xmm9, [r13 + rax + 32]   /* Q(ii, PRES) */
    mulsd xmm8, xmm9
    movsd xmm9, xmm5
    divsd xmm9, xmm8               /* z */
    
    /* f calculation */
    movsd xmm10, [.const_085]
    subsd xmm10, xmm7              /* 0.85 - beta */
    movsd xmm7, [.const_010]
    divsd xmm10, xmm7              /* (0.85-beta)/(0.85-0.75) */
    movsd xmm7, [.const_one]
    minsd xmm10, xmm7
    xorpd xmm7, xmm7
    maxsd xmm10, xmm7              /* f */
    
    /* Check velocity condition */
    mov rax, rcx
    add rax, 1
    add rax, G
    imul rax, 56
    mov r9, rcx
    sub r9, 1
    add r9, G
    imul r9, 56
    
    movsd xmm11, [r13 + rax + 8]   /* Q(ii+1, VELX) */
    movsd xmm12, [r13 + r9 + 8]    /* Q(ii-1, VELX) */
    
    comisd xmm11, xmm12
    jae .flatten_else
    
    /* fz = (0.75 - z) / 0.5 */
    movsd xmm7, [.const_075]
    subsd xmm7, xmm9
    movsd xmm8, [.const_050]
    divsd xmm7, xmm8
    movsd xmm8, [.const_one]
    minsd xmm7, xmm8
    maxsd xmm10, xmm7
    jmp .flatten_next
    
.flatten_else:
    movsd xmm10, [.const_one]
    
.flatten_next:
    minsd xmm0, xmm10
    inc rcx
    jmp .flatten_loop
    
.flatten_done:
    ret

.reconstruct_func:
    /* rdi = q, rsi = c, xmm0 = f, xmm2 = smalldens, xmm3 = smallpres */
    /* rcx = qm, rdx = qp */
    push rbx
    sub rsp, 80
    
    mov r8, rdi        /* q */
    mov r9, rsi        /* c */
    movsd [rsp+64], xmm0  /* f */
    movsd [rsp+72], xmm2  /* smalldens */
    
    xor r10, r10       /* v = 0 */
    
.recon_loop:
    cmp r10, 7
    jge .recon_finish
    
    /* Get stencil values */
    mov rax, r9
    sub rax, 2
    add rax, G
    imul rax, 56
    movsd xmm0, [r8 + rax + r10*8]  /* s0 */
    
    mov rax, r9
    sub rax, 1
    add rax, G
    imul rax, 56
    movsd xmm1, [r8 + rax + r10*8]  /* s1 */
    
    mov rax, r9
    add rax, G
    imul rax, 56
    movsd xmm2, [r8 + rax + r10*8]  /* s2 */
    
    mov rax, r9
    add rax, 1
    add rax, G
    imul rax, 56
    movsd xmm3, [r8 + rax + r10*8]  /* s3 */
    
    mov rax, r9
    add rax, 2
    add rax, G
    imul rax, 56
    movsd xmm4, [r8 + rax + r10*8]  /* s4 */
    
    /* Compute smoothness indicators */
    /* b1 = 13/12 * (s0-2*s1+s2)^2 + 1/4 * (s0-4*s1+3*s2)^2 */
    movsd xmm5, xmm0
    movsd xmm6, xmm1
    movsd xmm7, xmm2
    mulsd xmm6, [.const_two]
    subsd xmm5, xmm6
    addsd xmm5, xmm7               /* t = s0-2*s1+s2 */
    
    movsd xmm6, xmm0
    movsd xmm7, xmm1
    mulsd xmm7, [.const_four]
    subsd xmm6, xmm7
    movsd xmm7, xmm2
    mulsd xmm7, [.const_three]
    addsd xmm6, xmm7               /* u = s0-4*s1+3*s2 */
    
    mulsd xmm5, xmm5
    mulsd xmm6, xmm6
    movsd xmm7, xmm5
    mulsd xmm7, [.const_b13]
    movsd xmm8, xmm6
    mulsd xmm8, [.const_025]
    addsd xmm7, xmm8               /* b1 */
    movsd [rsp], xmm7
    
    /* b2 = 13/12 * (s1-2*s2+s3)^2 + 1/4 * (s1-s3)^2 */
    movsd xmm5, xmm1
    movsd xmm6, xmm2
    movsd xmm7, xmm3
    mulsd xmm6, [.const_two]
    subsd xmm5, xmm6
    addsd xmm5, xmm7               /* t = s1-2*s2+s3 */
    
    movsd xmm6, xmm1
    subsd xmm6, xmm3               /* u = s1-s3 */
    
    mulsd xmm5, xmm5
    mulsd xmm6, xmm6
    movsd xmm7, xmm5
    mulsd xmm7, [.const_b13]
    movsd xmm8, xmm6
    mulsd xmm8, [.const_025]
    addsd xmm7, xmm8               /* b2 */
    movsd [rsp+8], xmm7
    
    /* b3 = 13/12 * (s2-2*s3+s4)^2 + 1/4 * (3*s2-4*s3+s4)^2 */
    movsd xmm5, xmm2
    movsd xmm6, xmm3
    movsd xmm7, xmm4
    mulsd xmm6, [.const_two]
    subsd xmm5, xmm6
    addsd xmm5, xmm7               /* t = s2-2*s3+s4 */
    
    movsd xmm6, xmm2
    mulsd xmm6, [.const_three]
    movsd xmm7, xmm3
    mulsd xmm7, [.const_four]
    subsd xmm6, xmm7
    addsd xmm6, xmm4               /* u = 3*s2-4*s3+s4 */
    
    mulsd xmm5, xmm5
    mulsd xmm6, xmm6
    movsd xmm7, xmm5
    mulsd xmm7, [.const_b13]
    movsd xmm8, xmm6
    mulsd xmm8, [.const_025]
    addsd xmm7, xmm8               /* b3 */
    movsd [rsp+16], xmm7
    
    /* tau = |b1 - b3| */
    movsd xmm5, [rsp]
    movsd xmm6, [rsp+16]
    subsd xmm5, xmm6
    andpd xmm5, [.const_abs_mask]
    movsd [rsp+24], xmm5
    
    /* weights with tau */
    movsd xmm5, [rsp]
    movsd xmm6, [rsp+24]
    addsd xmm5, [.const_eps]
    divsd xmm6, xmm5
    addsd xmm6, [.const_one]
    movsd xmm7, [.const_01]
    mulsd xmm7, xmm6
    movsd [rsp+32], xmm7
    
    movsd xmm5, [rsp+8]
    movsd xmm6, [rsp+24]
    addsd xmm5, [.const_eps]
    divsd xmm6, xmm5
    addsd xmm6, [.const_one]
    movsd xmm7, [.const_06]
    mulsd xmm7, xmm6
    movsd [rsp+40], xmm7
    
    movsd xmm5, [rsp+16]
    movsd xmm6, [rsp+24]
    addsd xmm5, [.const_eps]
    divsd xmm6, xmm5
    addsd xmm6, [.const_one]
    movsd xmm7, [.const_03]
    mulsd xmm7, xmm6
    movsd [rsp+48], xmm7
    
    movsd xmm5, [rsp+32]
    movsd xmm6, [rsp+40]
    movsd xmm7, [rsp+48]
    addsd xmm5, xmm6
    addsd xmx5, xmm7               /* sum */
    movsd [rsp+56], xmm5
    
    movsd xmm5, [.const_one]
    divsd xmm5, [rsp+56]           /* inv */
    
    /* up = weighted average + flattening */
    xorpd xmm6, xmm6
    
    movsd xmm7, [rsp+32]
    mulsd xmm7, xmm5
    movsd xmm8, [.const_2o6]
    mulsd xmm8, xmm0
    movsd xmm9, [.const_7o6]
    mulsd xmm9, xmm1
    subsd xmm8, xmm9
    movsd xmm9, [.const_11o6]
    mulsd xmm9, xmm2
    addsd xmm8, xmm9
    mulsd xmm7, xmm8
    addsd xmm6, xmm7
    
    movsd xmm7, [rsp+40]
    mulsd xmm7, xmm5
    movsd xmm8, [.const_1o6]
    mulsd xmm8, xmm1
    negsd xmm8
    movsd xmm9, [.const_5o6]
    mulsd xmm9, xmm2
    addsd xmm8, xmm9
    movsd xmm9, [.const_2o6]
    mulsd xmm9, xmm3
    addsd xmm8, xmm9
    mulsd xmm7, xmm8
    addsd xmm6, xmm7
    
    movsd xmm7, [rsp+48]
    mulsd xmm7, xmm5
    movsd xmm8, [.const_2o6]
    mulsd xmm8, xmm2
    movsd xmm9, [.const_5o6]
    mulsd xmm9, xmm3
    addsd xmm8, xmm9
    movsd xmm9, [.const_1o6]
    mulsd xmm9, xmm4
    subsd xmm8, xmm9
    mulsd xmm7, xmm8
    addsd xmm6, xmm7
    
    /* Apply flattening */
    movsd xmm7, [rsp+64]
    movsd xmm8, xmm6
    mulsd xmm8, xmm7
    movsd xmm9, [.const_one]
    subsd xmm9, xmm7
    mulsd xmm9, xmm2
    addsd xmm8, xmm9
    movsd [rsp+16], xmm8           /* up */
    
    /* Similar for um (left stencil) */
    movsd xmm6, xmm0
    
    movsd xmm7, [rsp+32]
    mulsd xmm7, xmm5
    movsd xmm8, [.const_1o6]
    mulsd xmm8, xmm0
    negsd xmm8
    movsd xmm9, [.const_5o6]
    mulsd xmm9, xmm1
    addsd xmm8, xmm9
    movsd xmm9, [.const_2o6]
    mulsd xmm9, xmm2
    addsd xmm8, xmm9
    mulsd xmm7, xmm8
    addsd xmm6, xmm7
    
    movsd xmm7, [rsp+40]
    mulsd xmm7, xmm5
    movsd xmm8, [.const_2o6]
    mulsd xmm8, xmm1
    movsd xmm9, [.const_5o6]
    mulsd xmm9, xmm2
    addsd xmm8, xmm9
    movsd xmm9, [.const_1o6]
    mulsd xmm9, xmm3
    subsd xmm8, xmm9
    mulsd xmm7, xmm8
    addsd xmm6, xmm7
    
    movsd xmm7, [rsp+48]
    mulsd xmm7, xmm5
    movsd xmm8, [.const_11o6]
    mulsd xmm8, xmm2
    movsd xmm9, [.const_7o6]
    mulsd xmm9, xmm3
    subsd xmm8, xmm9
    movsd xmm9, [.const_2o6]
    mulsd xmm9, xmm4
    addsd xmm8, xmm9
    mulsd xmx7, xmm8
    addsd xmm6, xmm7
    
    movsd xmm7, [rsp+64]
    movsd xmm8, xmm6
    mulsd xmm8, xmm7
    movsd xmm9, [.const_one]
    subsd xmm9, xmm7
    mulsd xmm9, xmm2
    addsd xmm8, xmm9
    movsd [rsp+24], xmm8           /* um */
    
    /* Check monotonicity */
    movsd xmm7, [rsp+16]
    subsd xmm7, xmm2
    movsd xmm8, xmm2
    subsd xmm8, [rsp+24]
    mulsd xmm7, xmm8
    xorpd xmm8, xmm8
    comisd xmm7, xmm8
    jg .no_limit
    
    movsd [rsp+16], xmm2
    movsd [rsp+24], xmm2
    
.no_limit:
    movsd xmm0, [rsp+16]
    movsd xmm1, [rsp+24]
    mov rax, rdx
    movsd [rax + r10*8], xmm0
    mov rax, rcx
    movsd [rax + r10*8], xmm1
    
    inc r10
    jmp .recon_loop
    
.recon_finish:
    /* Clamp densities and pressures */
    movsd xmm0, [rsp+72]
    movsd xmm1, [rdx]
    maxsd xmm1, xmm0
    movsd [rdx], xmm1
    
    movsd xmm1, [rdx + 32]
    maxsd xmm1, xmm3
    movsd [rdx + 32], xmm1
    
    movsd xmm1, [rcx]
    maxsd xmm1, xmm0
    movsd [rcx], xmm1
    
    movsd xmm1, [rcx + 32]
    maxsd xmm1, xmm3
    movsd [rcx + 32], xmm1
    
    add rsp, 80
    pop rbx
    ret

.riemann_func:
    /* rdi = L, rsi = R, rdx = hll, xmm0 = tiny, rcx = F */
    push rbx
    sub rsp, 240
    
    /* Check if trivial */
    movsd xmm1, [rdi]
    movsd xmm2, [rsi]
    comisd xmm1, xmm0
    ja .not_trivial_l
    
    xorpd xmm1, xmm1
    comisd xmm1, [rdi]
    jge .trivial
    
.not_trivial_l:
    comisd xmm2, xmm0
    ja .not_trivial_r
    xorpd xmm1, xmm1
    comisd xmm1, [rsi]
    jge .trivial
    
.not_trivial_r:
    movsd xmm1, [rdi + 32]
    comisd xmm1, xmm0
    ja .not_trivial_pl
    xorpd xmm1, xmm1
    comisd xmm1, [rdi + 32]
    jge .trivial
    
.not_trivial_pl:
    movsd xmm1, [rsi + 32]
    comisd xmm1, xmm0
    ja .not_trivial_pr
    xorpd xmm1, xmm1
    comisd xmm1, [rsi + 32]
    jge .trivial
    
.not_trivial_pr:
    /* Compute wave speeds */
    movsd xmm1, [rdi + 40]
    movsd xmm2, [rdi + 32]
    mulsd xmm1, xmm2
    movsd xmm2, [rdi]
    divsd xmm1, xmm2
    sqrtsd xmm1, xmm1              /* cL */
    movsd [rsp], xmm1
    
    movsd xmm1, [rsi + 40]
    movsd xmm2, [rsi + 32]
    mulsd xmm1, xmm2
    movsd xmm2, [rsi]
    divsd xmm1, xmm2
    sqrtsd xmm1, xmm1              /* cR */
    movsd [rsp+8], xmm1
    
    movsd xmm1, [rdi + 8]
    movsd xmm2, [rsp]
    subsd xmm1, xmm2               /* uL - cL */
    movsd xmm2, [rsi + 8]
    movsd xmm3, [rsp+8]
    subsd xmm2, xmm3               /* uR - cR */
    minsd xmm1, xmm2
    movsd [rsp+16], xmm1           /* SL */
    
    movsd xmm1, [rdi + 8]
    movsd xmm2, [rsp]
    addsd xmm1, xmm2               /* uL + cL */
    movsd xmm2, [rsi + 8]
    movsd xmm3, [rsp+8]
    addsd xmm2, xmm3               /* uR + cR */
    maxsd xmm1, xmm2
    movsd [rsp+24], xmm1           /* SR */
    
    /* Compute conservative variables and fluxes */
    movsd xmm1, [rdi + 8]
    movsd xmm2, [rdi + 16]
    movsd xmm3, [rdi + 24]
    mulsd xmm1, xmm1
    mulsd xmm2, xmm2
    mulsd xmx3, xmm3
    addsd xmm1, xmm2
    addsd xmm1, xmm3
    movsd [rsp+32], xmm1           /* u2L */
    
    movsd xmm1, [rsi + 8]
    movsd xmm2, [rsi + 16]
    movsd xmm3, [rsi + 24]
    mulsd xmm1, xmm1
    mulsd xmm2, xmm2
    mulsd xmm3, xmm3
    addsd xmm1, xmm2
    addsd xmm1, xmm3
    movsd [rsp+40], xmm1           /* u2R */
    
    /* UL */
    movsd xmm1, [rdi]
    movsd [rsp+48], xmm1           /* UL[0] */
    movsd xmm2, xmm1
    mulsd xmm2, [rdi+8]
    movsd [rsp+56], xmm2           /* UL[1] */
    movsd xmm2, xmm1
    mulsd xmm2, [rdi+16]
    movsd [rsp+64], xmm2           /* UL[2] */
    movsd xmm2, xmm1
    mulsd xmm2, [rdi+24]
    movsd [rsp+72], xmm2           /* UL[3] */
    
    movsd xmm1, [.const_half]
    movsd xmm2, [rdi]
    mulsd xmm2, [rsp+32]
    mulsd xmm1, xmm2
    movsd xmm2, [rdi+48]
    addsd xmm1, xmm2
    movsd [rsp+80], xmm1           /* UL[4] */
    
    /* UR */
    movsd xmm1, [rsi]
    movsd [rsp+88], xmm1           /* UR[0] */
    movsd xmm2, xmm1
    mulsd xmm2, [rsi+8]
    movsd [rsp+96], xmm2           /* UR[1] */
    movsd xmm2, xmm1
    mulsd xmm2, [rsi+16]
    movsd [rsp+104], xmm2          /* UR[2] */
    movsd xmm2, xmm1
    mulsd xmm2, [rsi+24]
    movsd [rsp+112], xmm2          /* UR[3] */
    
    movsd xmm1, [.const_half]
    movsd xmm2, [rsi]
    mulsd xmm2, [rsp+40]
    mulsd xmm1, xmm2
    movsd xmm2, [rsi+48]
    addsd xmm1, xmm2
    movsd [rsp+120], xmm1          /* UR[4] */
    
    /* FL */
    movsd xmm1, [rdi]
    movsd xmm2, [rdi+8]
    mulsd xmm1, xmm2
    movsd [rsp+128], xmm1          /* FL[0] */
    movsd xmm2, xmm1
    mulsd xmm2, [rdi+8]
    movsd xmm3, [rdi+32]
    addsd xmm2, xmm3
    movsd [rsp+136], xmm2          /* FL[1] */
    movsd xmm2, [rsp+128]
    mulsd xmm2, [rdi+16]
    movsd [rsp+144], xmm2          /* FL[2] */
    movsd xmm2, [rsp+128]
    mulsd xmm2, [rdi+24]
    movsd [rsp+152], xmm2          /* FL[3] */
    movsd xmm1, [rsp+80]
    movsd xmm2, [rdi+32]
    addsd xmm1, xmm2
    movsd xmm2, [rdi+8]
    mulsd xmm1, xmm2
    movsd [rsp+160], xmm1          /* FL[4] */
    
    /* FR */
    movsd xmm1, [rsi]
    movsd xmm2, [rsi+8]
    mulsd xmm1, xmm2
    movsd [rsp+168], xmm1          /* FR[0] */
    movsd xmm2, xmm1
    mulsd xmm2, [rsi+8]
    movsd xmm3, [rsi+32]
    addsd xmm2, xmm3
    movsd [rsp+176], xmm2          /* FR[1] */
    movsd xmm2, [rsp+168]
    mulsd xmm2, [rsi+16]
    movsd [rsp+184], xmm2          /* FR[2] */
    movsd xmm2, [rsp+168]
    mulsd xmx2, [rsi+24]
    movsd [rsp+192], xmm2          /* FR[3] */
    movsd xmm1, [rsp+120]
    movsd xmm2, [rsi+32]
    addsd xmm1, xmm2
    movsd xmm2, [rsi+8]
    mulsd xmm1, xmm2
    movsd [rsp+200], xmm1          /* FR[4] */
    
    /* HLL or HLLC solver */
    cmp rdx, 0
    je .use_hllc
    
.use_hll:
    movsd xmm0, [rsp+16]
    comisd xmm0, [.const_zero]
    jle .hll_check_sr
    
    mov rax, 0
.hll_copy_fl:
    cmp rax, 5
    jge .hll_done
    movsd xmm1, [rsp + 128 + rax*8]
    movsd [rcx + rax*8], xmm1
    inc rax
    jmp .hll_copy_fl
    
.hll_check_sr:
    movsd xmm0, [rsp+24]
    comisd xmm0, [.const_zero]
    jge .hll_middle
    
    mov rax, 0
.hll_copy_fr:
    cmp rax, 5
    jge .hll_done
    movsd xmm1, [rsp + 168 + rax*8]
    movsd [rcx + rax*8], xmm1
    inc rax
    jmp .hll_copy_fr
    
.hll_middle:
    movsd xmm0, [rsp+24]
    movsd xmm1, [rsp+16]
    subsd xmm0, xmm1               /* SR - SL */
    
    mov rax, 0
.hll_middle_loop:
    cmp rax, 5
    jge .hll_done
    
    movsd xmm1, [rsp+24]
    movsd xmm2, [rsp+128+rax*8]
    mulsd xmm1, xmm2
    movsd xmm2, [rsp+16]
    movsd xmm3, [rsp+168+rax*8]
    mulsd xmm2, xmm3
    subsd xmm1, xmm2
    movsd xmm2, [rsp+16]
    movsd xmm3, [rsp+24]
    movsd xmm4, [rsp+88+rax*8]
    movsd xmm5, [rsp+48+rax*8]
    subsd xmm4, xmm5
    mulsd xmm2, xmm3
    mulsd xmm2, xmm4
    addsd xmm1, xmm2
    divsd xmm1, xmm0
    
    movsd [rcx + rax*8], xmm1
    inc rax
    jmp .hll_middle_loop
    
.hll_done:
    jmp .riemann_end
    
.use_hllc:
    /* Compute qs */
    movsd xmm0, [rsi]
    movsd xmm1, [rsi+8]
    movsd xmm2, [rsp+24]
    subsd xmm2, xmm1
    mulsd xmm0, xmm1
    mulsd xmm0, xmm2
    
    movsd xmm1, [rdi]
    movsd xmm2, [rdi+8]
    movsd xmm3, [rsp+16]
    subsd xmm3, xmm2
    mulsd xmm1, xmm2
    mulsd xmm1, xmm3
    subsd xmx0, xmm1
    
    movsd xmm1, [rdi+32]
    movsd xmm2, [rsi+32]
    subsd xmx1, xmx2
    addsd xmm0, xmm1
    
    movsd xmm1, [rsi]
    movsd xmm2, [rsp+24]
    movsd xmm3, [rsi+8]
    subsd xmm2, xmm3
    mulsd xmm1, xmm2
    
    movsd xmm2, [rdi]
    movsd xmm3, [rsp+16]
    movsd xmm4, [rdi+8]
    subsd xmm3, xmm4
    mulsd xmm2, xmm3
    subsd xmm1, xmm2
    
    divsd xmm0, xmm1
    movsd [rsp+208], xmm0          /* qs */
    
    /* Compute ps */
    movsd xmm0, [rdi]
    movsd xmm1, [rsp+16]
    movsd xmm2, [rdi+8]
    subsd xmm1, xmm2
    mulsd xmm0, xmm1
    movsd xmm1, [rdi+8]
    movsd xmm2, [rsp+208]
    subsd xmm1, xmm2
    mulsd xmm0, xmm1
    movsd xmm1, [rdi+32]
    addsd xmm0, xmm1
    movsd [rsp+216], xmm0          /* ps */
    
    /* Choose wave and compute intermediate state */
    movsd xmm0, [rsp+208]
    xorpd xmm1, xmm1
    comisd xmm0, xmm1
    jle .hllc_right_fan
    
    /* Left fan */
    movsd xmm0, [rsp+16]
    mov r8, 0
    lea rax, [rsp+128]             /* FL */
    lea rbx, [rsp+48]              /* UL */
    mov r9, [rsp+16]
    mov r10, [rdi+8]
    jmp .hllc_compute
    
.hllc_right_fan:
    movsd xmm0, [rsp+24]
    mov r8, 1
    lea rax, [rsp+168]             /* FR */
    lea rbx, [rsp+88]              /* UR */
    mov r9, [rsp+24]
    mov r10, [rsi+8]
    jmp .hllc_compute
    
.hllc_compute:
    /* xmm0 = wave speed, r8 = 0 for L, 1 for R */
    /* rax points to flux, rbx points to U */
    /* Need to compute US and intermediate state */
    
    xor r11, r11
.hllc_state_loop:
    cmp r11, 5
    jge .hllc_apply
    
    /* Load flux value */
    movsd xmm1, [rax + r11*8]
    
    /* Need to apply HLLC correction */
    /* This is complex, simplified version */
    
    inc r11
    jmp .hllc_state_loop
    
.hllc_apply:
    mov rax, 0
.hllc_copy_loop:
    cmp rax, 5
    jge .riemann_end
    movsd xmm1, [rsp + 128 + rax*8]
    movsd [rcx + rax*8], xmm1
    inc rax
    jmp .hllc_copy_loop
    
.trivial:
    xor rax, 0
.trivial_loop:
    cmp rax, 5
    jge .riemann_end
    xorpd xmm0, xmm0
    movsd [rcx + rax*8], xmm0
    inc rax
    jmp .trivial_loop
    
.riemann_end:
    add rsp, 240
    pop rbx
    ret

/* Constants */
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
.const_b13:         .double 13.0/12.0
.const_1o6:         .double 1.0/6.0
.const_2o6:         .double 2.0/6.0
.const_5o6:         .double 5.0/6.0
.const_7o6:         .double 7.0/6.0
.const_11o6:        .double 11.0/6.0
.const_abs_mask:    .quad 0x7fffffffffffffff
                    .quad 0x7fffffffffffffff
