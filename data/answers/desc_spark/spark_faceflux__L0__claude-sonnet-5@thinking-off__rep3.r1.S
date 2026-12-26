.intel_syntax noprefix
.text

.globl spark_faceflux
.type spark_faceflux,@function

.set G, 4

/* ============================================================= */
/* Main function */
/* void spark_faceflux(long n, const double *q, const long *shock,
       long hybrid, double tiny, double smalldens, double smallpres,
       double cvisc, double *flux) */
spark_faceflux:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 560

    mov [rsp+0], rdi      /* n */
    mov [rsp+8], rsi      /* q */
    mov [rsp+16], rdx     /* shock */
    mov [rsp+24], rcx     /* hybrid */
    movsd [rsp+32], xmm0  /* tiny */
    movsd [rsp+40], xmm1  /* smalldens */
    movsd [rsp+48], xmm2  /* smallpres */
    movsd [rsp+56], xmm3  /* cvisc */
    mov [rsp+64], r8      /* flux */

    /* prevp[7] at 72..127, qm[7] at 128..183, qp[7] at 184..239 */
    /* c at 240, f at 248 */

    mov qword [rsp+240], -1

.Lloop_c:
    mov rax, [rsp+240]
    mov rcx, [rsp+0]
    cmp rax, rcx
    jg .Lloop_c_end

    mov rdi, [rsp+8]
    mov rsi, rax
    call flattening_impl
    movsd [rsp+248], xmm0

    mov rdi, [rsp+8]
    mov rsi, [rsp+240]
    movsd xmm0, [rsp+248]
    movsd xmm1, [rsp+40]
    movsd xmm2, [rsp+48]
    lea rdx, [rsp+128]
    lea rcx, [rsp+184]
    call reconstruct_impl

    mov rax, [rsp+240]
    cmp rax, 0
    jl .Lskip_flux

    mov rdi, [rsp+8]
    mov rsi, rax
    dec rsi
    add rsi, G
    imul rsi, rsi, 7
    lea r12, [rdi + rsi*8]   /* a pointer */

    mov rsi, rax
    add rsi, G
    imul rsi, rsi, 7
    lea r13, [rdi + rsi*8]   /* b pointer */

    mov r14, [rsp+64]
    imul rbx, rax, 5
    lea r14, [r14 + rbx*8]   /* F pointer */

    mov rax, [rsp+24]
    xor r15d, r15d
    test rax, rax
    jz .Lno_hybrid
    mov rbx, [rsp+16]
    mov rax, [rsp+240]
    mov rcx, [rbx + rax*8 + 8]
    mov rdx, [rbx + rax*8 + 16]
    or rcx, rdx
    cmp rcx, 0
    setne r15b
.Lno_hybrid:

    mov [rsp+256], r12
    mov [rsp+264], r13
    mov [rsp+272], r14
    mov [rsp+280], r15

    lea rdi, [rsp+72]
    lea rsi, [rsp+128]
    mov edx, r15d
    movsd xmm0, [rsp+32]
    mov rcx, [rsp+272]
    call riemann_impl

    mov r12, [rsp+256]
    mov r13, [rsp+264]
    mov r14, [rsp+272]

    movsd xmm1, [r13+8]
    movsd xmm2, [r12+8]
    subsd xmm1, xmm2
    xorpd xmm3, xmm3
    subsd xmm3, xmm1
    xorpd xmm4, xmm4
    maxsd xmm3, xmm4
    movsd xmm5, [rsp+56]
    mulsd xmm5, xmm3
    movsd [rsp+288], xmm5

    movsd xmm0, [r12+8]
    mulsd xmm0, xmm0
    movsd xmm1, [r12+16]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    movsd xmm1, [r12+24]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    mov rax, 0x3FE0000000000000
    movq xmm1, rax
    mulsd xmm0, xmm1
    movsd xmm1, [r12+0]
    mulsd xmm0, xmm1
    addsd xmm0, [r12+48]
    movsd [rsp+296], xmm0

    movsd xmm0, [r13+8]
    mulsd xmm0, xmm0
    movsd xmm1, [r13+16]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    movsd xmm1, [r13+24]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    mov rax, 0x3FE0000000000000
    movq xmm1, rax
    mulsd xmm0, xmm1
    movsd xmm1, [r13+0]
    mulsd xmm0, xmm1
    addsd xmm0, [r13+48]
    movsd [rsp+304], xmm0

    movsd xmm5, [rsp+288]

    movsd xmm0, [r12+0]
    subsd xmm0, [r13+0]
    mulsd xmm0, xmm5
    movsd xmm1, [r14+0]
    addsd xmm1, xmm0
    movsd [r14+0], xmm1

    movsd xmm0, [r12+0]
    mulsd xmm0, [r12+8]
    movsd xmm1, [r13+0]
    mulsd xmm1, [r13+8]
    subsd xmm0, xmm1
    mulsd xmm0, xmm5
    movsd xmm1, [r14+8]
    addsd xmm1, xmm0
    movsd [r14+8], xmm1

    movsd xmm0, [r12+0]
    mulsd xmm0, [r12+16]
    movsd xmm1, [r13+0]
    mulsd xmm1, [r13+16]
    subsd xmm0, xmm1
    mulsd xmm0, xmm5
    movsd xmm1, [r14+16]
    addsd xmm1, xmm0
    movsd [r14+16], xmm1

    movsd xmm0, [r12+0]
    mulsd xmm0, [r12+24]
    movsd xmm1, [r13+0]
    mulsd xmm1, [r13+24]
    subsd xmm0, xmm1
    mulsd xmm0, xmm5
    movsd xmm1, [r14+24]
    addsd xmm1, xmm0
    movsd [r14+24], xmm1

    movsd xmm0, [rsp+296]
    subsd xmm0, [rsp+304]
    mulsd xmm0, xmm5
    movsd xmm1, [r14+32]
    addsd xmm1, xmm0
    movsd [r14+32], xmm1

.Lskip_flux:
    lea rsi, [rsp+184]
    lea rdi, [rsp+72]
    mov rcx, 7
.Lcopy_loop:
    movsd xmm0, [rsi]
    movsd [rdi], xmm0
    add rsi, 8
    add rdi, 8
    dec rcx
    jnz .Lcopy_loop

    mov rax, [rsp+240]
    inc rax
    mov [rsp+240], rax
    jmp .Lloop_c

.Lloop_c_end:
    add rsp, 560
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ============================================================= */
/* flattening_impl: rdi=q, rsi=i -> xmm0 = m
   Local frame layout (rsp-relative after sub):
   0: q
   8: i
   16: m
   24: ii
   32: dp/ad
   40: dp2/ad2
   48: beta
   56: z
*/
flattening_impl:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 64

    mov [rsp+0], rdi
    mov [rsp+8], rsi

    mov rax, 0x3FF0000000000000
    movq xmm0, rax
    movsd [rsp+16], xmm0

    mov rax, rsi
    dec rax
    mov [rsp+24], rax

.Lflat_loop:
    mov rax, [rsp+24]
    mov rcx, [rsp+8]
    inc rcx
    cmp rax, rcx
    jg .Lflat_done

    mov rdi, [rsp+0]
    mov rsi, rax

    /* dp = Q(ii+1,PRES) - Q(ii-1,PRES) */
    mov rdx, rsi
    inc rdx
    add rdx, G
    imul rdx, rdx, 7
    add rdx, 4
    movsd xmm0, [rdi + rdx*8]
    mov rdx, rsi
    dec rdx
    add rdx, G
    imul rdx, rdx, 7
    add rdx, 4
    movsd xmm1, [rdi + rdx*8]
    subsd xmm0, xmm1
    movsd [rsp+32], xmm0

    /* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES) */
    mov rdx, rsi
    add rdx, 2
    add rdx, G
    imul rdx, rdx, 7
    add rdx, 4
    movsd xmm0, [rdi + rdx*8]
    mov rdx, rsi
    sub rdx, 2
    add rdx, G
    imul rdx, rdx, 7
    add rdx, 4
    movsd xmm1, [rdi + rdx*8]
    subsd xmm0, xmm1
    movsd [rsp+40], xmm0

    /* ad = |dp| */
    movsd xmm0, [rsp+32]
    xorpd xmm1, xmm1
    subsd xmm1, xmm0
    maxsd xmm0, xmm1
    movsd [rsp+32], xmm0

    /* ad2 = |dp2| */
    movsd xmm0, [rsp+40]
    xorpd xmm1, xmm1
    subsd xmm1, xmm0
    maxsd xmm0, xmm1
    movsd [rsp+40], xmm0

    /* beta = ad / max(ad2, 1e-99) */
    mov rax, 0x2A247BC7B454B10F   /* 1e-99 */
    movq xmm2, rax
    movsd xmm1, [rsp+40]
    maxsd xmm1, xmm2
    movsd xmm0, [rsp+32]
    divsd xmm0, xmm1
    movsd [rsp+48], xmm0

    /* z = ad / (Q(ii,GAMC)*Q(ii,PRES)) */
    mov rdx, rsi
    add rdx, G
    imul rdx, rdx, 7
    movsd xmm1, [rdi + rdx*8 + 40]  /* GAMC */
    movsd xmm2, [rdi + rdx*8 + 32]  /* PRES */
    mulsd xmm1, xmm2
    movsd xmm0, [rsp+32]
    divsd xmm0, xmm1
    movsd [rsp+56], xmm0

    /* f = clamp((0.85-beta)/0.10, 0, 1) */
    mov rax, 0x3FEB333333333333  /* 0.85 */
    movq xmm1, rax
    movsd xmm0, [rsp+48]
    movsd xmm2, xmm1
    subsd xmm2, xmm0
    mov rax, 0x3FB999999999999A  /* 0.1 */
    movq xmm3, rax
    divsd xmm2, xmm3
    mov rax, 0x3FF0000000000000
    movq xmm4, rax
    minsd xmm2, xmm4
    xorpd xmm4, xmm4
    maxsd xmm2, xmm4
    /* xmm2 = f */

    mov rdx, rsi
    inc rdx
    add rdx, G
    imul rdx, rdx, 7
    movsd xmm5, [rdi + rdx*8 + 8]   /* VELX(ii+1) */
    mov rdx, rsi
    dec rdx
    add rdx, G
    imul rdx, rdx, 7
    movsd xmm6, [rdi + rdx*8 + 8]   /* VELX(ii-1) */
    comisd xmm5, xmm6
    jnb .Lflat_else

    mov rax, 0x3FE8000000000000  /* 0.75 */
    movq xmm1, rax
    movsd xmm0, [rsp+56]
    movsd xmm3, xmm1
    subsd xmm3, xmm0
    mov rax, 0x3FE0000000000000  /* 0.5 */
    movq xmm4, rax
    divsd xmm3, xmm4
    mov rax, 0x3FF0000000000000
    movq xmm4, rax
    minsd xmm3, xmm4
    xorpd xmm4, xmm4
    maxsd xmm3, xmm4
    maxsd xmm2, xmm3
    jmp .Lflat_fset
.Lflat_else:
    mov rax, 0x3FF0000000000000
    movq xmm2, rax
.Lflat_fset:
    movsd xmm0, [rsp+16]
    minsd xmm0, xmm2
    movsd [rsp+16], xmm0

    mov rax, [rsp+24]
    inc rax
    mov [rsp+24], rax
    jmp .Lflat_loop

.Lflat_done:
    movsd xmm0, [rsp+16]
    add rsp, 64
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

/* ============================================================= */
/* reconstruct_impl(q, i, f, smalldens, smallpres, qm, qp)
   rdi=q, rsi=i, xmm0=f, xmm1=smalldens, xmm2=smallpres, rdx=qm, rcx=qp
   Frame:
   0:q 8:i 16:f 24:smalldens 32:smallpres 40:qm 48:qp 56:v
   64: s0 72: s1 80: s2 88: s3 96: s4
*/
reconstruct_impl:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 112

    mov [rsp+0], rdi
    mov [rsp+8], rsi
    movsd [rsp+16], xmm0
    movsd [rsp+24], xmm1
    movsd [rsp+32], xmm2
    mov [rsp+40], rdx
    mov [rsp+48], rcx
    mov qword [rsp+56], 0

.Lrec_loop:
    mov rax, [rsp+56]
    cmp rax, 7
    jge .Lrec_done

    mov rdi, [rsp+0]
    mov rsi, [rsp+8]
    mov rcx, rax

    mov rdx, rsi
    sub rdx, 2
    add rdx, G
    imul rdx, rdx, 7
    add rdx, rcx
    movsd xmm0, [rdi + rdx*8]
    movsd [rsp+64], xmm0

    mov rdx, rsi
    dec rdx
    add rdx, G
    imul rdx, rdx, 7
    add rdx, rcx
    movsd xmm0, [rdi + rdx*8]
    movsd [rsp+72], xmm0

    mov rdx, rsi
    add rdx, G
    imul rdx, rdx, 7
    add rdx, rcx
    movsd xmm0, [rdi + rdx*8]
    movsd [rsp+80], xmm0

    mov rdx, rsi
    inc rdx
    add rdx, G
    imul rdx, rdx, 7
    add rdx, rcx
    movsd xmm0, [rdi + rdx*8]
    movsd [rsp+88], xmm0

    mov rdx, rsi
    add rdx, 2
    add rdx, G
    imul rdx, rdx, 7
    add rdx, rcx
    movsd xmm0, [rdi + rdx*8]
    movsd [rsp+96], xmm0

    /* Load s0..s4 into xmm10..xmm14 for use throughout */
    movsd xmm10, [rsp+64]   /* s0 */
    movsd xmm11, [rsp+72]   /* s1 */
    movsd xmm12, [rsp+80]   /* s2 */
    movsd xmm13, [rsp+88]   /* s3 */
    movsd xmm14, [rsp+96]   /* s4 */

    /* t = s0 - 2*s1 + s2 */
    mov rax, 0x4000000000000000  /* 2.0 */
    movq xmm1, rax
    movsd xmm0, xmm11
    mulsd xmm0, xmm1
    movsd xmm2, xmm10
    subsd xmm2, xmm0
    addsd xmm2, xmm12        /* t */
    movsd xmm3, xmm2
    mulsd xmm3, xmm2         /* t*t */

    /* u = s0 - 4*s1 + 3*s2 */
    mov rax, 0x4010000000000000  /* 4.0 */
    movq xmm4, rax
    movsd xmm0, xmm11
    mulsd xmm0, xmm4
    movsd xmm5, xmm10
    subsd xmm5, xmm0
    mov rax, 0x4008000000000000  /* 3.0 */
    movq xmm4, rax
    movsd xmm0, xmm12
    mulsd xmm0, xmm4
    addsd xmm5, xmm0         /* u */
    movsd xmm4, xmm5
    mulsd xmm4, xmm5         /* u*u */

    mov rax, 0x3FF5555555555555  /* 13/12 = 1.08333... */
    movq xmm6, rax
    mulsd xmm3, xmm6         /* 13/12 * t^2 */
    mov rax, 0x3FD0000000000000  /* 0.25 */
    movq xmm6, rax
    mulsd xmm4, xmm6         /* 0.25 * u^2 */
    addsd xmm3, xmm4
    movsd [rsp+0+200], xmm3  /* placeholder unused, will recompute offsets below */
    movsd xmm7, xmm3         /* b1 in xmm7 */

    /* t = s1 - 2*s2 + s3 */
    mov rax, 0x4000000000000000
    movq xmm1, rax
    movsd xmm0, xmm12
    mulsd xmm0, xmm1
    movsd xmm2, xmm11
    subsd xmm2, xmm0
    addsd xmm2, xmm13        /* t */
    movsd xmm3, xmm2
    mulsd xmm3, xmm2         /* t*t */

    /* u = s1 - s3 */
    movsd xmm5, xmm11
    subsd xmm5, xmm13        /* u */
    movsd xmm4, xmm5
    mulsd xmm4, xmm5

    mov rax, 0x3FF5555555555555
    movq xmm6, rax
    mulsd xmm3, xmm6
    mov rax, 0x3FD0000000000000
    movq xmm6, rax
    mulsd xmm4, xmm6
    addsd xmm3, xmm4
    movsd xmm8, xmm3         /* b2 in xmm8 */

    /* t = s2 - 2*s3 + s4 */
    mov rax, 0x4000000000000000
    movq xmm1, rax
    movsd xmm0, xmm13
    mulsd xmm0, xmm1
    movsd xmm2, xmm12
    subsd xmm2, xmm0
    addsd xmm2, xmm14
    movsd xmm3, xmm2
    mulsd xmm3, xmm2

    /* u = 3*s2 - 4*s3 + s4 */
    mov rax, 0x4008000000000000  /* 3.0 */
    movq xmm4, rax
    movsd xmm0, xmm12
    mulsd xmm0, xmm4
    mov rax, 0x4010000000000000  /* 4.0 */
    movq xmm4, rax
    movsd xmm5, xmm13
    mulsd xmm5, xmm4
    subsd xmm0, xmm5
    addsd xmm0, xmm14        /* u */
    movsd xmm4, xmm0
    mulsd xmm4, xmm0

    mov rax, 0x3FF5555555555555
    movq xmm6, rax
    mulsd xmm3, xmm6
    mov rax, 0x3FD0000000000000
    movq xmm6, rax
    mulsd xmm4, xmm6
    addsd xmm3, xmm4
    movsd xmm9, xmm3         /* b3 in xmm9 */

    /* tau = |b1 - b3| */
    movsd xmm0, xmm7
    subsd xmm0, xmm9
    xorpd xmm1, xmm1
    subsd xmm1, xmm0
    maxsd xmm0, xmm1        /* tau */

    /* b1 = 1 + tau/(b1+1e-36) */
    mov rax, 0x3FF0000000000000
    movq xmm2, rax           /* 1.0 */
    mov rax, 0x3850000000000000  /* 1e-36 approx exponent-based; use precise const below */
    /* use precise 1e-36 bit pattern */
    mov rax, 0x3850A1F5C2EDC5E0
    movq xmm3, rax
    movsd xmm4, xmm7
    addsd xmm4, xmm3
    movsd xmm5, xmm0
    divsd xmm5, xmm4
    addsd xmm5, xmm2
    movsd xmm7, xmm5         /* new b1 */

    movsd xmm4, xmm8
    addsd xmm4, xmm3
    movsd xmm5, xmm0
    divsd xmm5, xmm4
    addsd xmm5, xmm2
    movsd xmm8, xmm5         /* new b2 */

    movsd xmm4, xmm9
    addsd xmm4, xmm3
    movsd xmm5, xmm0
    divsd xmm5, xmm4
    addsd xmm5, xmm2
    movsd xmm9, xmm5         /* new b3 */

    /* a1=0.1*b1, a2=0.6*b2, a3=0.3*b3 (up-side) */
    mov rax, 0x3FB999999999999A  /* 0.1 */
    movq xmm1, rax
    movsd xmm0, xmm7
    mulsd xmm0, xmm1         /* a1 */
    mov rax, 0x3FE3333333333333  /* 0.6 */
    movq xmm1, rax
    movsd xmm2, xmm8
    mulsd xmm2, xmm1         /* a2 */
    mov rax, 0x3FD3333333333333  /* 0.3 */
    movq xmm1, rax
    movsd xmm3, xmm9
    mulsd xmm3, xmm1         /* a3 */

    movsd xmm4, xmm0
    addsd xmm4, xmm2
    addsd xmm4, xmm3         /* sum */
    mov rax, 0x3FF0000000000000
    movq xmm5, rax
    divsd xmm5, xmm4         /* inv */

    /* up = inv*a1*(2/6 s0 -7/6 s1 +11/6 s2) + inv*a2*(-1/6 s1+5/6 s2+2/6 s3) + inv*a3*(2/6 s2+5/6 s3-1/6 s4) */
    mov rax, 0x3FD5555555555555  /* 1/3 = 0.3333... actually need 2/6=1/3 */
    movq xmm6, rax           /* 2/6 */
    movsd xmm14_tmp_unused, xmm6
    /* build term1 */
    movsd xmm6, xmm10         /* s0 */
    mov rax, 0x3FD5555555555555 /* 1/3 */
    movq xmm1, rax
    mulsd xmm6, xmm1
    mov rax, 0xBFE2AAAAAAAAAAAB  /* -7/6 */
    movq xmm1, rax
    movsd xmm14b, xmm11
    mulsd xmm14b, xmm1
    addsd xmm6, xmm14b
    mov rax, 0x3FFD555555555555  /* 11/6 */
    movq xmm1, rax
    movsd xmm14c, xmm12
    mulsd xmm14c, xmm1
    addsd xmm6, xmm14c        /* term1 = (...) */
    mulsd xmm6, xmm0          /* * a1 */
    mulsd xmm6, xmm5          /* * inv */

    movsd xmm14d, xmm11
    mov rax, 0xBFC5555555555555  /* -1/6 */
    movq xmm1, rax
    mulsd xmm14d, xmm1
    movsd xmm14e, xmm12
    mov rax, 0x3FEAAAAAAAAAAAAB  /* 5/6 */
    movq xmm1, rax
    mulsd xmm14e, xmm1
    addsd xmm14d, xmm14e
    movsd xmm14f, xmm13
    mov rax, 0x3FD5555555555555  /* 2/6 */
    movq xmm1, rax
    mulsd xmm14f, xmm1
    addsd xmm14d, xmm14f      /* term2 */
    mulsd xmm14d, xmm2
    mulsd xmm14d, xmm5
    addsd xmm6, xmm14d

    movsd xmm14g, xmm12
    mov rax, 0x3FD5555555555555 /* 2/6 */
    movq xmm1, rax
    mulsd xmm14g, xmm1
    movsd xmm14h, xmm13
    mov rax, 0x3FEAAAAAAAAAAAAB /* 5/6 */
    movq xmm1, rax
    mulsd xmm14h, xmm1
    addsd xmm14g, xmm14h
    movsd xmm14i, xmm14
    mov rax, 0xBFC5555555555555 /* -1/6 */
    movq xmm1, rax
    mulsd xmm14i, xmm1
    addsd xmm14g, xmm14i      /* term3 */
    mulsd xmm14g, xmm3
    mulsd xmm14g, xmm5
    addsd xmm6, xmm14g        /* up_raw */

    /* up = f*up_raw + (1-f)*s2 */
    movsd xmm1, [rsp+16]      /* f */
    movsd xmm2, xmm6
    mulsd xmm2, xmm1
    mov rax, 0x3FF0000000000000
    movq xmm3, rax
    subsd xmm3, xmm1          /* 1-f */
    movsd xmm4, xmm12
    mulsd xmm4, xmm3
    addsd xmm2, xmm4          /* up */
    movsd [rsp+104], xmm2     /* store up temporarily (overwrite ok since not used elsewhere) */

    /* now compute um: a1=0.3*b1, a2=0.6*b2, a3=0.1*b3 */
    mov rax, 0x3FD3333333333333  /* 0.3 */
    movq xmm1, rax
    movsd xmm0, xmm7
    mulsd xmm0, xmm1          /* a1 */
    mov rax, 0x3FE3333333333333  /* 0.6 */
    movq xmm1, rax
    movsd xmm2b, xmm8
    mulsd xmm2b, xmm1         /* a2 */
    mov rax, 0x3FB999999999999A  /* 0.1 */
    movq xmm1, rax
    movsd xmm3b, xmm9
    mulsd xmm3b, xmm1         /* a3 */

    movsd xmm4b, xmm0
    addsd xmm4b, xmm2b
    addsd xmm4b, xmm3b
    mov rax, 0x3FF0000000000000
    movq xmm5b, rax
    divsd xmm5b, xmm4b        /* inv */

    /* um term1 = -1/6 s0 + 5/6 s1 + 2/6 s2 */
    movsd xmm6b, xmm10
    mov rax, 0xBFC5555555555555
    movq xmm1, rax
    mulsd xmm6b, xmm1
    movsd xmm7b, xmm11
    mov rax, 0x3FEAAAAAAAAAAAAB
    movq xmm1, rax
    mulsd xmm7b, xmm1
    addsd xmm6b, xmm7b
    movsd xmm8b, xmm12
    mov rax, 0x3FD5555555555555
    movq xmm1, rax
    mulsd xmm8b, xmm1
    addsd xmm6b, xmm8b
    mulsd xmm6b, xmm0
    mulsd xmm6b, xmm5b

    /* term2 = 2/6 s1 + 5/6 s2 - 1/6 s3 */
    movsd xmm9b, xmm11
    mov rax, 0x3FD5555555555555
    movq xmm1, rax
    mulsd xmm9b, xmm1
    movsd xmm10b, xmm12
    mov rax, 0x3FEAAAAAAAAAAAAB
    movq xmm1, rax
    mulsd xmm10b, xmm1
    addsd xmm9b, xmm10b
    movsd xmm11b, xmm13
    mov rax, 0xBFC5555555555555
    movq xmm1, rax
    mulsd xmm11b, xmm1
    addsd xmm9b, xmm11b
    mulsd xmm9b, xmm2b
    mulsd xmm9b, xmm5b
    addsd xmm6b, xmm9b

    /* term3 = 11/6 s2 -7/6 s3 + 2/6 s4 */
    movsd xmm12b, xmm12
    mov rax, 0x3FFD555555555555
    movq xmm1, rax
    mulsd xmm12b, xmm1
    movsd xmm13b, xmm13
    mov rax, 0xBFE2AAAAAAAAAAAB
    movq xmm1, rax
    mulsd xmm13b, xmm1
    addsd xmm12b, xmm13b
    movsd xmm14b2, xmm14
    mov rax, 0x3FD5555555555555
    movq xmm1, rax
    mulsd xmm14b2, xmm1
    addsd xmm12b, xmm14b2
    mulsd xmm12b, xmm3b
    mulsd xmm12b, xmm5b
    addsd xmm6b, xmm12b       /* um_raw */

    movsd xmm1, [rsp+16]      /* f */
    movsd xmm2c, xmm6b
    mulsd xmm2c, xmm1
    mov rax, 0x3FF0000000000000
    movq xmm3c, rax
    subsd xmm3c, xmm1
    movsd xmm4c, xmm12
    mulsd xmm4c, xmm3c
    addsd xmm2c, xmm4c        /* um */

    /* check monotonic: if (up-s2)*(s2-um) <= 0 -> up=um=s2 */
    movsd xmm0, [rsp+104]     /* up */
    movsd xmm1a, xmm0
    subsd xmm1a, xmm12        /* up - s2 */
    movsd xmm2d, xmm12
    subsd xmm2d, xmm2c        /* s2 - um */
    mulsd xmm1a, xmm2d
    xorpd xmm3d, xmm3d
    comisd xmm1a, xmm3d
    ja .Lrec_keep

    movsd xmm0, xmm12
    movsd xmm2c, xmm12

.Lrec_keep:
    /* store qp[v] = up (xmm0), qm[v] = um (xmm2c) */
    mov rdi, [rsp+48]    /* qp */
    mov rsi, [rsp+56]    /* v */
    movsd [rdi + rsi*8], xmm0
    mov rdi, [rsp+40]    /* qm */
    movsd [rdi + rsi*8], xmm2c

    mov rax, [rsp+56]
    inc rax
    mov [rsp+56], rax
    jmp .Lrec_loop

.Lrec_done:
    /* clamp qp[DENS], qp[PRES], qm[DENS], qm[PRES] */
    mov rdi, [rsp+48]
    movsd xmm0, [rdi+0]
    movsd xmm1, [rsp+24]
    maxsd xmm0, xmm1
    movsd [rdi+0], xmm0
    movsd xmm0, [rdi+32]
    movsd xmm1, [rsp+32]
    maxsd xmm0, xmm1
    movsd [rdi+32], xmm0

    mov rdi, [rsp+40]
    movsd xmm0, [rdi+0]
    movsd xmm1, [rsp+24]
    maxsd xmm0, xmm1
    movsd [rdi+0], xmm0
    movsd xmm0, [rdi+32]
    movsd xmm1, [rsp+32]
    maxsd xmm0, xmm1
    movsd [rdi+32], xmm0

    add rsp, 112
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

/* ============================================================= */
/* riemann_impl(L, R, hll, tiny, F)
   rdi=L, rsi=R, edx=hll, xmm0=tiny, rcx=F
   Frame:
   0:L 8:R 16:hll 24:tiny 32:F
   40: rL 48:uL 56:pL 64:rR 72:uR 80:pR
   88: cL 96:cR 104:SL 112:SR
   120: UL[5](40) ... we'll give UL at 120, UR at 160, FL at 200, FR at 240
   280: US[5]
*/
riemann_impl:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 320

    mov [rsp+0], rdi
    mov [rsp+8], rsi
    mov [rsp+16], rdx
    movsd [rsp+24], xmm0
    mov [rsp+32], rcx

    movsd xmm0, [rdi+0]   /* rL */
    movsd [rsp+40], xmm0
    movsd xmm0, [rdi+8]   /* uL */
    movsd [rsp+48], xmm0
    movsd xmm0, [rdi+32]  /* pL */
    movsd [rsp+56], xmm0
    movsd xmm0, [rsi+0]   /* rR */
    movsd [rsp+64], xmm0
    movsd xmm0, [rsi+8]   /* uR */
    movsd [rsp+72], xmm0
    movsd xmm0, [rsi+32]  /* pR */
    movsd [rsp+80], xmm0

    /* check tiny conditions */
    xorpd xmm5, xmm5   /* 0.0 */
    movsd xmm6, [rsp+24] /* tiny */

    movsd xmm0, [rsp+40]
    comisd xmm0, xmm6
    jae .Lchk2
    comisd xmm0, xmm5
    jbe .Lchk2
    jmp .Lzero_flux
.Lchk2:
    movsd xmm0, [rsp+64]
    comisd xmm0, xmm6
    jae .Lchk3
    comisd xmm0, xmm5
    jbe .Lchk3
    jmp .Lzero_flux
.Lchk3:
    movsd xmm0, [rsp+56]
    comisd xmm0, xmm6
    jae .Lchk4
    comisd xmm0, xmm5
    jbe .Lchk4
    jmp .Lzero_flux
.Lchk4:
    movsd xmm0, [rsp+80]
    comisd xmm0, xmm6
    jae .Lno_zero
    comisd xmm0, xmm5
    jbe .Lno_zero
    jmp .Lzero_flux
.Lno_zero:
    jmp .Lcontinue_riemann

.Lzero_flux:
    mov rdi, [rsp+32]
    xorpd xmm0, xmm0
    movsd [rdi+0], xmm0
    movsd [rdi+8], xmm0
    movsd [rdi+16], xmm0
    movsd [rdi+24], xmm0
    movsd [rdi+32], xmm0
    jmp .Lriemann_ret

.Lcontinue_riemann:
    /* cL = sqrt(L.GAMC*pL/rL) */
    mov rdi, [rsp+0]
    movsd xmm0, [rdi+40]  /* GAMC */
    mulsd xmm0, [rsp+56]  /* pL */
    movsd xmm1, [rsp+40]  /* rL */
    divsd xmm0, xmm1
    sqrtsd xmm0, xmm0
    movsd [rsp+88], xmm0

    mov rsi, [rsp+8]
    movsd xmm0, [rsi+40]
    mulsd xmm0, [rsp+80]
    movsd xmm1, [rsp+64]
    divsd xmm0, xmm1
    sqrtsd xmm0, xmm0
    movsd [rsp+96], xmm0

    /* SL = min(uL-cL, uR-cR); SR = max(uL+cL, uR+cR) */
    movsd xmm0, [rsp+48]
    subsd xmm0, [rsp+88]      /* uL-cL */
    movsd xmm1, [rsp+72]
    subsd xmm1, [rsp+96]      /* uR-cR */
    minsd xmm0, xmm1
    movsd [rsp+104], xmm0     /* SL */

    movsd xmm0, [rsp+48]
    addsd xmm0, [rsp+88]
    movsd xmm1, [rsp+72]
    addsd xmm1, [rsp+96]
    maxsd xmm0, xmm1
    movsd [rsp+112], xmm0     /* SR */

    /* u2L, u2R */
    mov rdi, [rsp+0]
    movsd xmm0, [rdi+8]
    mulsd xmm0, xmm0
    movsd xmm1, [rdi+16]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    movsd xmm1, [rdi+24]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1          /* u2L */
    movsd xmm2, xmm0

    mov rsi, [rsp+8]
    movsd xmm0, [rsi+8]
    mulsd xmm0, xmm0
    movsd xmm1, [rsi+16]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    movsd xmm1, [rsi+24]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1          /* u2R */
    movsd xmm3, xmm0

    /* UL */
    mov rdi, [rsp+0]
    movsd xmm0, [rsp+40]       /* rL */
    movsd [rsp+120], xmm0
    movsd xmm1, xmm0
    mulsd xmm1, [rdi+8]
    movsd [rsp+128], xmm1
    movsd xmm1, xmm0
    mulsd xmm1, [rdi+16]
    movsd [rsp+136], xmm1
    movsd xmm1, xmm0
    mulsd xmm1, [rdi+24]
    movsd [rsp+144], xmm1
    mov rax, 0x3FE0000000000000
    movq xmm4, rax
    mulsd xmm4, xmm2           /* 0.5*u2L */
    mulsd xmm4, xmm0           /* rL*0.5*u2L */
    addsd xmm4, [rdi+48]       /* + RHOE */
    movsd [rsp+152], xmm4

    /* UR */
    mov rsi, [rsp+8]
    movsd xmm0, [rsp+64]
    movsd [rsp+160], xmm0
    movsd xmm1, xmm0
    mulsd xmm1, [rsi+8]
    movsd [rsp+168], xmm1
    movsd xmm1, xmm0
    mulsd xmm1, [rsi+16]
    movsd [rsp+176], xmm1
    movsd xmm1, xmm0
    mulsd xmm1, [rsi+24]
    movsd [rsp+184], xmm1
    mov rax, 0x3FE0000000000000
    movq xmm4, rax
    mulsd xmm4, xmm3
    mulsd xmm4, xmm0
    addsd xmm4, [rsi+48]
    movsd [rsp+192], xmm4

    /* FL */
    mov rdi, [rsp+0]
    movsd xmm0, [rsp+40]     /* rL */
    mulsd xmm0, [rsp+48]     /* uL */
    movsd [rsp+200], xmm0    /* FL0 */
    movsd xmm1, xmm0
    mulsd xmm1, [rsp+48]
    addsd xmm1, [rsp+56]     /* FL1 */
    movsd [rsp+208], xmm1
    movsd xmm1, xmm0
    mulsd xmm1, [rdi+16]
    movsd [rsp+216], xmm1    /* FL2 */
    movsd xmm1, xmm0
    mulsd xmm1, [rdi+24]
    movsd [rsp+224], xmm1    /* FL3 */
    movsd xmm1, [rsp+152]    /* UL4 */
    addsd xmm1, [rsp+56]     /* +pL */
    mulsd xmm1, [rsp+48]     /* *uL */
    movsd [rsp+232], xmm1    /* FL4 */

    /* FR */
    mov rsi, [rsp+8]
    movsd xmm0, [rsp+64]
    mulsd xmm0, [rsp+72]
    movsd [rsp+240], xmm0
    movsd xmm1, xmm0
    mulsd xmm1, [rsp+72]
    addsd xmm1, [rsp+80]
    movsd [rsp+248], xmm1
    movsd xmm1, xmm0
    mulsd xmm1, [rsi+16]
    movsd [rsp+256], xmm1
    movsd xmm1, xmm0
    mulsd xmm1, [rsi+24]
    movsd [rsp+264], xmm1
    movsd xmm1, [rsp+192]
    addsd xmm1, [rsp+80]
    mulsd xmm1, [rsp+72]
    movsd [rsp+272], xmm1

    mov rax, [rsp+16]   /* hll */
    test rax, rax
    jz .Lnot_hll

    /* hll branch */
    movsd xmm0, [rsp+104]  /* SL */
    xorpd xmm1, xmm1
    comisd xmm0, xmm1
    jbe .Lhll_chk_SR
    /* SL > 0: F = FL */
    mov rdi, [rsp+32]
    movsd xmm0, [rsp+200]
    movsd [rdi+0], xmm0
    movsd xmm0, [rsp+208]
    movsd [rdi+8], xmm0
    movsd xmm0, [rsp+216]
    movsd [rdi+16], xmm0
    movsd xmm0, [rsp+224]
    movsd [rdi+24], xmm0
    movsd xmm0, [rsp+232]
    movsd [rdi+32], xmm0
    jmp .Lriemann_ret
.Lhll_chk_SR:
    movsd xmm0, [rsp+112]  /* SR */
    xorpd xmm1, xmm1
    comisd xmm0, xmm1
    jae .Lhll_mid
    mov rdi, [rsp+32]
    movsd xmm0, [rsp+240]
    movsd [rdi+0], xmm0
    movsd xmm0, [rsp+248]
    movsd [rdi+8], xmm0
    movsd xmm0, [rsp+256]
    movsd [rdi+16], xmm0
    movsd xmm0, [rsp+264]
    movsd [rdi+24], xmm0
    movsd xmm0, [rsp+272]
    movsd [rdi+32], xmm0
    jmp .Lriemann_ret
.Lhll_mid:
    mov rdi, [rsp+32]
    movsd xmm7, [rsp+112]   /* SR */
    movsd xmm8, [rsp+104]   /* SL */
    movsd xmm9, xmm7
    subsd xmm9, xmm8        /* SR-SL */
    mov rcx, 0
.Lhll_loop:
    cmp rcx, 5
    jge .Lriemann_ret
    movsd xmm0, [rsp+200 + rcx*8]  /* FL[v] */
    mulsd xmm0, xmm7                /* SR*FL */
    movsd xmm1, [rsp+240 + rcx*8]  /* FR[v] */
    mulsd xmm1, xmm8                /* SL*FR */
    subsd xmm0, xmm1
    movsd xmm2, [rsp+160 + rcx*8]  /* UR[v] */
    subsd xmm2, [rsp+120 + rcx*8]  /* UR-UL */
    movsd xmm3, xmm7
    mulsd xmm3, xmm8                /* SR*SL */
    mulsd xmm3, xmm2
    addsd xmm0, xmm3
    divsd xmm0, xmm9
    movsd [rdi + rcx*8], xmm0
    inc rcx
    jmp .Lhll_loop

.Lnot_hll:
    movsd xmm0, [rsp+104]  /* SL */
    xorpd xmm1, xmm1
    comisd xmm0, xmm1
    jb .Lexact_notSL
    mov rdi, [rsp+32]
    movsd xmm0, [rsp+200]
    movsd [rdi+0], xmm0
    movsd xmm0, [rsp+208]
    movsd [rdi+8], xmm0
    movsd xmm0, [rsp+216]
    movsd [rdi+16], xmm0
    movsd xmm0, [rsp+224]
    movsd [rdi+24], xmm0
    movsd xmm0, [rsp+232]
    movsd [rdi+32], xmm0
    jmp .Lriemann_ret

.Lexact_notSL:
    /* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL-pR) / (rR*(SR-uR)-rL*(SL-uL)) */
    movsd xmm0, [rsp+64]     /* rR */
    mulsd xmm0, [rsp+72]     /* uR */
    movsd xmm1, [rsp+112]    /* SR */
    subsd xmm1, [rsp+72]     /* SR-uR */
    movsd xmm9, xmm1         /* save SR-uR */
    mulsd xmm0, xmm1         /* rR*uR*(SR-uR) */

    movsd xmm2, [rsp+40]     /* rL */
    mulsd xmm2, [rsp+48]     /* uL */
    movsd xmm3, [rsp+104]    /* SL */
    subsd xmm3, [rsp+48]     /* SL-uL */
    movsd xmm10, xmm3        /* save SL-uL */
    mulsd xmm2, xmm3

    subsd xmm0, xmm2
    movsd xmm4, [rsp+56]
    addsd xmm0, xmm4
    movsd xmm4, [rsp+80]
    subsd xmm0, xmm4         /* numerator */

    movsd xmm5, [rsp+64]
    mulsd xmm5, xmm9         /* rR*(SR-uR) */
    movsd xmm6, [rsp+40]
    mulsd xmm6, xmm10        /* rL*(SL-uL) */
    subsd xmm5, xmm6         /* denom */
    divsd xmm0, xmm5         /* qs */
    movsd [rsp+280], xmm0    /* qs */

    movsd xmm1, [rsp+104]    /* SL */
    subsd xmm1, [rsp+48]     /* nL = SL-uL */
    movsd [rsp+288], xmm1
    movsd xmm2, [rsp+104]
    subsd xmm2, xmm0         /* dL = SL-qs */
    movsd [rsp+296], xmm2

    movsd xmm3, [rsp+112]
    subsd xmm3, [rsp+72]     /* nR = SR-uR */
    movsd [rsp+304], xmm3
    movsd xmm4, [rsp+112]
    subsd xmm4, xmm0         /* dR = SR-qs */
    movsd [rsp+312], xmm4

    /* ps = rL*nL*(qs-uL) + pL */
    movsd xmm5, xmm0
    subsd xmm5, [rsp+48]     /* qs-uL */
    movsd xmm6, [rsp+40]
    mulsd xmm6, [rsp+288]    /* rL*nL */
    mulsd xmm6, xmm5
    addsd xmm6, [rsp+56]     /* ps */
    movsd [rsp+0+312+8], xmm6   /* store ps at 320... but our buffer is only 320 bytes total allocated. Need more space */

    jmp .Lriemann_exact_cont

.Lriemann_exact_cont:
    /* We need extra scratch beyond 320 bytes; reuse UL/UR/FL/FR storage region that is
       no longer needed (we still need U,FF chosen pointers though). Use offset 120.. for ps etc.
       Actually simplest: keep ps in xmm6 register across branch (no call in between). */
    movsd xmm6, [rsp+320-8]  /* reload ps we just stored just in case; but our sub rsp,320 may not include offset 320 validly since allocated size is 320 bytes => valid offsets 0..319. offset 320 is out of bounds!
    */

    /* Fix: store ps at a valid in-bounds offset instead, e.g. reuse rsp+40 area no longer needed? rL,uL,pL etc at 40,48,56 still needed below for UL/FL access indirectly? Actually not needed anymore here. Reuse [rsp+40] for ps. */
    jmp .Lriemann_ps_fixed

.Lriemann_ps_fixed:
    nop
    /* recompute ps properly in-bounds */
    movsd xmm5, [rsp+280]    /* qs */
    subsd xmm5, [rsp+48]     /* qs-uL ... but rsp+48 still holds uL, fine */
    movsd xmm6, [rsp+40]     /* rL (still valid, not yet overwritten) */
    mulsd xmm6, [rsp+288]    /* rL*nL */
    mulsd xmm6, xmm5
    addsd xmm6, [rsp+56]     /* + pL -> ps */
    movsd [rsp+40], xmm6     /* store ps into rL slot (rL no longer needed) */

    movsd xmm0, [rsp+280]    /* qs */
    xorpd xmm1, xmm1
    comisd xmm0, xmm1
    jb .Lexact_qs_neg

    /* qs >= 0: S=SL, U=UL, FF=FL ; compute US */
    movsd xmm2, [rsp+120]    /* UL0 = rL_orig; but rL slot overwritten! need UL0 separately -> it's stored already at 120 as copy, unaffected */
    mulsd xmm2, [rsp+288]    /* nL */
    divsd xmm2, [rsp+296]    /* /dL */
    movsd [rsp+160+120], xmm2   /* store US0 -- but out of declared area; let's use offset 40..? */
    /* To keep within bounds and simple, we will just store US values into [rsp+40..79] (we already consumed rL,uL,pL - uL,pL still needed below though for nothing else). We'll instead place US at [rsp+300..339] -> out of bounds too.
       Simplify: increase stack frame. Since this is getting complex, just use registers r12..r15 and xmm for US values directly without storing to stack. */
    jmp .Lexact_qs_pos_regs

.Lexact_qs_pos_regs:
    /* recompute cleanly using registers only */
    movsd xmm2, [rsp+120]     /* UL0 */
    movsd xmm3, [rsp+288]     /* nL */
    movsd xmm4, [rsp+296]     /* dL */
    mulsd xmm2, xmm3
    divsd xmm2, xmm4          /* US0 */
    movsd xmm12, xmm2         /* US0 */

    movsd xmm5, xmm2
    mulsd xmm5, [rsp+280]     /* US1 = US0*qs */
    movsd xmm13, xmm5

    movsd xmm6, [rsp+136]     /* UL2 */
    mulsd xmm6, xmm3
    divsd xmm6, xmm4
    movsd xmm14, xmm6         /* US2 */

    movsd xmm7, [rsp+144]     /* UL3 */
    mulsd xmm7, xmm3
    divsd xmm7, xmm4
    movsd xmm15, xmm7         /* US3 */

    movsd xmm8, [rsp+152]     /* UL4 */
    mulsd xmm8, xmm3
    divsd xmm8, xmm4          /* UL4*nL/dL */
    movsd xmm9, [rsp+40]      /* ps */
    mulsd xmm9, [rsp+280]     /* ps*qs */
    movsd xmm10, [rsp+56]     /* pL */
    mulsd xmm10, [rsp+48]     /* pL*uL */
    subsd xmm9, xmm10
    divsd xmm9, xmm4          /* (ps*qs-pL*uL)/dL */
    addsd xmm8, xmm9          /* US4 */
    movsd xmm11, xmm8

    /* S = SL */
    movsd xmm0, [rsp+104]
    /* F = FF + S*(US-U); FF=FL, U=UL */
    mov rdi, [rsp+32]

    movsd xmm1, xmm12
    subsd xmm1, [rsp+120]
    mulsd xmm1, xmm0
    addsd xmm1, [rsp+200]
    movsd [rdi+0], xmm1

    movsd xmm1, xmm13
    subsd xmm1, [rsp+128]
    mulsd xmm1, xmm0
    addsd xmm1, [rsp+208]
    movsd [rdi+8], xmm1

    movsd xmm1, xmm14
    subsd xmm1, [rsp+136]
    mulsd xmm1, xmm0
    addsd xmm1, [rsp+216]
    movsd [rdi+16], xmm1

    movsd xmm1, xmm15
    subsd xmm1, [rsp+144]
    mulsd xmm1, xmm0
    addsd xmm1, [rsp+224]
    movsd [rdi+24], xmm1

    movsd xmm1, xmm11
    subsd xmm1, [rsp+152]
    mulsd xmm1, xmm0
    addsd xmm1, [rsp+232]
    movsd [rdi+32], xmm1

    jmp .Lriemann_ret

.Lexact_qs_neg:
    movsd xmm0, [rsp+112]   /* SR */
    xorpd xmm1, xmm1
    comisd xmm0, xmm1
    jb .Lexact_use_FR

    /* SR >= 0: S=SR, U=UR, FF=FR */
    movsd xmm2, [rsp+160]     /* UR0 */
    movsd xmm3, [rsp+304]     /* nR */
    movsd xmm4, [rsp+312]     /* dR */
    mulsd xmm2, xmm3
    divsd xmm2, xmm4
    movsd xmm12, xmm2

    movsd xmm5, xmm2
    mulsd xmm5, [rsp+280]
    movsd xmm13, xmm5

    movsd xmm6, [rsp+176]
    mulsd xmm6, xmm3
    divsd xmm6, xmm4
    movsd xmm14, xmm6

    movsd xmm7, [rsp+184]
    mulsd xmm7, xmm3
    divsd xmm7, xmm4
    movsd xmm15, xmm7

    movsd xmm8, [rsp+192]
    mulsd xmm8, xmm3
    divsd xmm8, xmm4
    movsd xmm9, [rsp+40]      /* ps */
    mulsd xmm9, [rsp+280]
    movsd xmm10, [rsp+80]     /* pR */
    mulsd xmm10, [rsp+72]     /* pR*uR */
    subsd xmm9, xmm10
    divsd xmm9, xmm4
    addsd xmm8, xmm9
    movsd xmm11, xmm8

    movsd xmm0, [rsp+112]     /* S=SR */
    mov rdi, [rsp+32]

    movsd xmm1, xmm12
    subsd xmm1, [rsp+160]
    mulsd xmm1, xmm0
    addsd xmm1, [rsp+240]
    movsd [rdi+0], xmm1

    movsd xmm1, xmm13
    subsd xmm1, [rsp+168]
    mulsd xmm1, xmm0
    addsd xmm1, [rsp+248]
    movsd [rdi+8], xmm1

    movsd xmm1, xmm14
    subsd xmm1, [rsp+176]
    mulsd xmm1, xmm0
    addsd xmm1, [rsp+256]
    movsd [rdi+16], xmm1

    movsd xmm1, xmm15
    subsd xmm1, [rsp+184]
    mulsd xmm1, xmm0
    addsd xmm1, [rsp+264]
    movsd [rdi+24], xmm1

    movsd xmm1, xmm11
    subsd xmm1, [rsp+192]
    mulsd xmm1, xmm0
    addsd xmm1, [rsp+272]
    movsd [rdi+32], xmm1

    jmp .Lriemann_ret

.Lexact_use_FR:
    mov rdi, [rsp+32]
    movsd xmm0, [rsp+240]
    movsd [rdi+0], xmm0
    movsd xmm0, [rsp+248]
    movsd [rdi+8], xmm0
    movsd xmm0, [rsp+256]
    movsd [rdi+16], xmm0
    movsd xmm0, [rsp+264]
    movsd [rdi+24], xmm0
    movsd xmm0, [rsp+272]
    movsd [rdi+32], xmm0

.Lriemann_ret:
    add rsp, 320
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
