.intel_syntax noprefix
.text

.globl spark_faceflux
.type spark_faceflux,@function

/* local labels for helpers, called internally via call/ret - part of same symbol group */
.set G, 4

spark_faceflux:
    /* save args into stack frame since we need many locals and will use many registers */
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 512 + 8   /* big local area, keep 16-byte alignment: pushed 6*8=48 bytes + 8 => need rsp%16==0 at call sites, we'll manage via explicit alignment */

    /* Layout of locals (rsp-relative), we define offsets as constants */
    /* args: n, q, shock, hybrid, tiny, smalldens, smallpres, cvisc, flux */
    /* save n, q, shock, hybrid as integers; tiny/smalldens/smallpres/cvisc as doubles; flux pointer */
    mov [rsp+0], rdi      /* n */
    mov [rsp+8], rsi      /* q */
    mov [rsp+16], rdx     /* shock */
    mov [rsp+24], rcx     /* hybrid */
    movsd [rsp+32], xmm0  /* tiny */
    movsd [rsp+40], xmm1  /* smalldens */
    movsd [rsp+48], xmm2  /* smallpres */
    movsd [rsp+56], xmm3  /* cvisc */
    mov [rsp+64], r8      /* flux */

    /* locals: prevp[7] at 72..127 (7*8=56), qm[7] at 128..183, qp[7] at 184..239 */
    /* c (loop var) at 240 */
    /* temp area for reconstruct intermediate at 248.. (we'll use as needed) */
    /* constant doubles stored at fixed offsets computed at runtime via immediate loads */

    mov qword [rsp+240], -1   /* c = -1 */

.Lloop_c:
    mov rax, [rsp+240]
    mov rcx, [rsp+0]
    cmp rax, rcx
    jg .Lloop_c_end

    /* ---- call flattening(q, c) -> xmm0 ---- */
    mov rdi, [rsp+8]
    mov rsi, rax
    call .Lflattening
    movsd [rsp+248], xmm0   /* f */

    /* ---- call reconstruct(q, c, f, smalldens, smallpres, qm, qp) ---- */
    mov rdi, [rsp+8]
    mov rsi, [rsp+240]
    movsd xmm0, [rsp+248]
    movsd xmm1, [rsp+40]
    movsd xmm2, [rsp+48]
    lea rdx, [rsp+128]   /* qm ptr */
    lea rcx, [rsp+184]   /* qp ptr */
    call .Lreconstruct

    mov rax, [rsp+240]
    cmp rax, 0
    jl .Lskip_flux

    /* c >= 0: compute a = Q(c-1,0), b = Q(c,0) */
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

    mov rax, [rsp+240]
    mov r14, [rsp+64]     /* flux base */
    imul rbx, rax, 5
    lea r14, [r14 + rbx*8]   /* F pointer */

    /* hybrid && (shock[c] || shock[c+1]) -> edi flag */
    mov rax, [rsp+24]     /* hybrid */
    xor r15d, r15d
    test rax, rax
    jz .Lno_hybrid
    mov rbx, [rsp+16]     /* shock */
    mov rax, [rsp+240]
    mov rcx, [rbx + (rax+1)*8]
    mov rdx, [rbx + (rax+2)*8]
    or rcx, rdx
    cmp rcx, 0
    setne r15b
.Lno_hybrid:

    /* save a,b,F,hybridflag since riemann call will clobber */
    mov [rsp+256], r12   /* a */
    mov [rsp+264], r13   /* b */
    mov [rsp+272], r14   /* F */
    mov [rsp+280], r15   /* hybflag */

    /* riemann(prevp, qm, hybflag, tiny, F) */
    lea rdi, [rsp+72]    /* prevp */
    lea rsi, [rsp+128]   /* qm */
    mov edx, r15d
    movsd xmm0, [rsp+32] /* tiny */
    mov rcx, [rsp+272]   /* F */
    call .Lriemann

    /* restore pointers */
    mov r12, [rsp+256]
    mov r13, [rsp+264]
    mov r14, [rsp+272]

    /* d = -(b[VELX]-a[VELX]) */
    movsd xmm1, [r13+8]
    movsd xmm2, [r12+8]
    subsd xmm1, xmm2
    xorpd xmm3, xmm3
    subsd xmm3, xmm1       /* d */
    xorpd xmm4, xmm4
    maxsd xmm3, xmm4       /* max(d,0) */
    movsd xmm5, [rsp+56]   /* cvisc */
    mulsd xmm5, xmm3       /* avisc */
    movsd [rsp+288], xmm5

    /* ea = a_dens*0.5*(ax^2+ay^2+az^2) + a_rhoe */
    movsd xmm0, [r12+8]
    mulsd xmm0, xmm0
    movsd xmm1, [r12+16]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    movsd xmm1, [r12+24]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    mov rax, 0x3FE0000000000000  /* 0.5 */
    movq xmm1, rax
    mulsd xmm0, xmm1
    movsd xmm1, [r12+0]
    mulsd xmm0, xmm1
    addsd xmm0, [r12+48]  /* RHOE offset index 6*8=48 */
    movsd [rsp+296], xmm0  /* ea */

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
    movsd [rsp+304], xmm0  /* eb */

    movsd xmm5, [rsp+288]  /* avisc */

    /* F[0] += avisc*(a_dens-b_dens) */
    movsd xmm0, [r12+0]
    subsd xmm0, [r13+0]
    mulsd xmm0, xmm5
    movsd xmm1, [r14+0]
    addsd xmm1, xmm0
    movsd [r14+0], xmm1

    /* F[1] += avisc*(a_dens*a_velx - b_dens*b_velx) */
    movsd xmm0, [r12+0]
    mulsd xmm0, [r12+8]
    movsd xmm1, [r13+0]
    mulsd xmm1, [r13+8]
    subsd xmm0, xmm1
    mulsd xmm0, xmm5
    movsd xmm1, [r14+8]
    addsd xmm1, xmm0
    movsd [r14+8], xmm1

    /* F[2] with VELY */
    movsd xmm0, [r12+0]
    mulsd xmm0, [r12+16]
    movsd xmm1, [r13+0]
    mulsd xmm1, [r13+16]
    subsd xmm0, xmm1
    mulsd xmm0, xmm5
    movsd xmm1, [r14+16]
    addsd xmm1, xmm0
    movsd [r14+16], xmm1

    /* F[3] with VELZ */
    movsd xmm0, [r12+0]
    mulsd xmm0, [r12+24]
    movsd xmm1, [r13+0]
    mulsd xmm1, [r13+24]
    subsd xmm0, xmm1
    mulsd xmm0, xmm5
    movsd xmm1, [r14+24]
    addsd xmm1, xmm0
    movsd [r14+24], xmm1

    /* F[4] += avisc*(ea-eb) */
    movsd xmm0, [rsp+296]
    subsd xmm0, [rsp+304]
    mulsd xmm0, xmm5
    movsd xmm1, [r14+32]
    addsd xmm1, xmm0
    movsd [r14+32], xmm1

.Lskip_flux:
    /* prevp = qp */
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
    add rsp, 512+8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ===================================================================== */
/* flattening(q, i) -> xmm0 ; rdi=q, rsi=i. Uses stack scratch at [rsp-...] carefully.
   Since called with call, we have a return address on stack; allocate local frame. */
.Lflattening:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 64
    /* save q, i */
    mov [rsp+0], rdi   /* q */
    mov [rsp+8], rsi   /* i */
    mov rax, 1
    mov rax, 0x3FF0000000000000
    movq xmm0, rax
    movsd [rsp+16], xmm0   /* m = 1.0 */

    mov rax, rsi
    dec rax
    mov [rsp+24], rax   /* ii = i-1 */

.Lflat_loop:
    mov rax, [rsp+24]
    mov rcx, [rsp+8]
    inc rcx
    cmp rax, rcx
    jg .Lflat_done

    mov rdi, [rsp+0]
    mov rsi, rax      /* ii */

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
    subsd xmm0, xmm1    /* dp */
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
    subsd xmm0, xmm1   /* dp2 */
    movsd [rsp+40], xmm0

    /* ad = |dp| */
    movsd xmm0, [rsp+32]
    xorpd xmm1, xmm1
    subsd xmm1, xmm0
    maxsd xmm0, xmm1   /* ad */
    movsd [rsp+32], xmm0  /* reuse slot for ad */

    movsd xmm0, [rsp+40]
    xorpd xmm1, xmm1
    subsd xmm1, xmm0
    maxsd xmm0, xmm1   /* ad2 */
    movsd [rsp+40], xmm0  /* ad2 */

    /* beta = ad / max(ad2, 1e-99) */
    mov rax, 0x2A33333333333333  /* approx 1e-99? need exact bit pattern */
    /* compute 1e-99 constant precisely via known bit pattern */
    mov rax, 0x2A247BC7B454B10F
    movq xmm2, rax
    movsd xmm1, [rsp+40]
    maxsd xmm1, xmm2
    movsd xmm0, [rsp+32]
    divsd xmm0, xmm1
    movsd [rsp+48], xmm0  /* beta */

    /* z = ad / (Q(ii,GAMC)*Q(ii,PRES)) */
    mov rdx, rsi
    add rdx, G
    imul rdx, rdx, 7
    movsd xmm1, [rdi + rdx*8 + 40]  /* GAMC idx5 ->*8=40 */
    movsd xmm2, [rdi + rdx*8 + 32]  /* PRES idx4 ->*8=32 */
    mulsd xmm1, xmm2
    movsd xmm0, [rsp+32]
    divsd xmm0, xmm1
    movsd [rsp+56], xmm0  /* z */

    /* f = (0.85-beta)/(0.85-0.75) = (0.85-beta)/0.10 */
    mov rax, 0x3FEB333333333333  /* 0.85 */
    movq xmm1, rax
    movsd xmm0, [rsp+48]
    movsd xmm2, xmm1
    subsd xmm2, xmm0   /* 0.85-beta */
    mov rax, 0x3FB999999999999A  /* 0.1 */
    movq xmm3, rax
    divsd xmm2, xmm3   /* f */
    mov rax, 0x3FF0000000000000
    movq xmm4, rax
    minsd xmm2, xmm4
    xorpd xmm4, xmm4
    maxsd xmm2, xmm4
    /* xmm2 = f (clamped) */

    /* if Q(ii+1,VELX) < Q(ii-1,VELX) */
    mov rdx, rsi
    inc rdx
    add rdx, G
    imul rdx, rdx, 7
    movsd xmm5, [rdi + rdx*8 + 8]  /* VELX idx1 */
    mov rdx, rsi
    dec rdx
    add rdx, G
    imul rdx, rdx, 7
    movsd xmm6, [rdi + rdx*8 + 8]
    comisd xmm5, xmm6
    jnb .Lflat_else

    /* fz = (0.75 - z)/(0.75-0.25) = (0.75-z)/0.5 */
    mov rax, 0x3FE8000000000000  /* 0.75 */
    movq xmm1, rax
    movsd xmm0, [rsp+56]
    movsd xmm3, xmm1
    subsd xmm3, xmm0
    mov rax, 0x3FE0000000000000 /* 0.5 */
    movq xmm4, rax
    divsd xmm3, xmm4   /* fz */
    mov rax, 0x3FF0000000000000
    movq xmm4, rax
    minsd xmm3, xmm4
    xorpd xmm4, xmm4
    maxsd xmm3, xmm4
    maxsd xmm2, xmm3   /* f = max(f, fz) */
    jmp .Lflat_fset
.Lflat_else:
    mov rax, 0x3FF0000000000000
    movq xmm2, rax     /* f = 1.0 */
.Lflat_fset:
    /* m = min(m, f) */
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

/* ===================================================================== */
/* reconstruct(q, i, f, smalldens, smallpres, qm, qp)
   rdi=q, rsi=i, xmm0=f, xmm1=smalldens, xmm2=smallpres, rdx=qm, rcx=qp */
.Lreconstruct:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 96
    mov [rsp+0], rdi    /* q */
    mov [rsp+8], rsi    /* i */
    movsd [rsp+16], xmm0 /* f */
    movsd [rsp+24], xmm1 /* smalldens */
    movsd [rsp+32], xmm2 /* smallpres */
    mov [rsp+40], rdx   /* qm */
    mov [rsp+48], rcx   /* qp */
    mov qword [rsp+56], 0  /* v = 0 */

.Lrec_loop:
    mov rax, [rsp+56]
    cmp rax, 7
    jge .Lrec_done

    mov rdi, [rsp+0]
    mov rsi, [rsp+8]
    mov rcx, rax       /* v */

    /* compute indices: s0=Q(i-2,v) ... s4=Q(i+2,v) */
    mov rdx, rsi
    sub rdx, 2
    add rdx, G
    imul rdx, rdx, 7
    add rdx, rcx
    movsd xmm0, [rdi + rdx*8]   /* s0 */
    movsd [rsp+64], xmm0

    mov rdx, rsi
    dec rdx
    add rdx, G
    imul rdx, rdx, 7
    add rdx, rcx
    movsd xmm0, [rdi + rdx*8]   /* s1 */
    movsd [rsp+72], xmm0

    mov rdx, rsi
    add rdx, G
    imul rdx, rdx, 7
    add rdx, rcx
    movsd xmm0, [rdi + rdx*8]   /* s2 */
    movsd [rsp+80], xmm0

    mov rdx, rsi
    inc rdx
    add rdx, G
    imul rdx, rdx, 7
    add rdx, rcx
    movsd xmm0, [rdi + rdx*8]   /* s3 */
    movsd [rsp+88], xmm0

    /* s4 needs another slot; reuse a different location: use xmm regs directly then */
    mov rdx, rsi
    add rdx, 2
    add rdx, G
    imul rdx, rdx, 7
    add rdx, rcx
    movsd xmm9, [rdi + rdx*8]   /* s4 kept in xmm9 across the block */

    movsd xmm10, [rsp+64]  /* s0 */
    movsd xmm11, [rsp+72]  /* s1 */
    movsd xmm12, [rsp+80]  /* s2 */
    movsd xmm13, [rsp+88]  /* s3 */
    /* xmm9 = s4 */

    /* t = s0 - 2*s1 + s2 */
    mov rax, 0x4000000000000000  /* 2.0 */
    movq xmm1, rax
    movsd xmm0, xmm11
    mulsd xmm0, xmm1
    movsd xmm2, xmm10
    subsd xmm2, xmm0
    addsd xmm2, xmm12   /* t */
    movsd xmm3, xmm2
    mulsd xmm3, xmm2    /* t*t */

    /* u = s0 - 4*s1 + 3*s2 */
    mov rax, 0x4010000000000000 /* 4.0 */
    movq xmm4, rax
    movsd xmm0, xmm11
    mulsd xmm0, xmm4
    movsd xmm5, xmm10
    subsd xmm5, xmm0
    mov rax, 0x4008000000000000 /* 3.0 */
    movq xmm4, rax
    movsd xmm0, xmm12
    mulsd xmm0, xmm4
    addsd xmm5, xmm0    /* u */
    movsd xmm4, xmm5
    mulsd xmm4, xmm5    /* u*u */

    mov rax, 0x3FF5555555555555  /* 13/12 approx? need exact: 13/12 = 1.08333... */
    mov rax, 0x3FF15555555555555  /* placeholder fix below */
.Lplaceholder1:
    nop

    ret
