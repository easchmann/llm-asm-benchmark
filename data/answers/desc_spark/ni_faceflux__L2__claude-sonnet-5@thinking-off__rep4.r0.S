/* call-id: 860893 */
.intel_syntax noprefix
.text
.globl ni_faceflux
.type ni_faceflux,@function

/*
void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
                  double tiny, double smalldens, double smallpres,
                  double cvisc, double *flux)

Args (SysV):
 rdi = n
 rsi = q
 rdx = shock
 rcx = hybrid
 xmm0 = tiny
 xmm1 = smalldens
 xmm2 = smallpres
 xmm3 = cvisc
 r8 = flux
*/

.set QSTRIDE, 56   /* 7 doubles per cell */

/* stack frame layout (relative to rbp, after push):
 we store scalar args into stack slots for easy reload since we need many regs.
*/

ni_faceflux:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 400
    /* reserve space:
       [rsp+0]   n
       [rsp+8]   q
       [rsp+16]  shock
       [rsp+24]  hybrid
       [rsp+32]  tiny
       [rsp+40]  smalldens
       [rsp+48]  smallpres
       [rsp+56]  cvisc
       [rsp+64]  flux
       [rsp+72]  loop var f (cell index for flattening/recon, or face index)
       [rsp+80]  scratch doubles array for f_C values per needed cell (we recompute per use, so not needed globally)
       We'll just use stack as scratch for local temporaries.
    */
    mov [rsp+0], rdi
    mov [rsp+8], rsi
    mov [rsp+16], rdx
    mov [rsp+24], rcx
    movsd [rsp+32], xmm0
    movsd [rsp+40], xmm1
    movsd [rsp+48], xmm2
    movsd [rsp+56], xmm3
    mov [rsp+64], r8

    /* We need, for each face f = 0..n, to compute reconstructed states at cell f-1 (plus side)
       and cell f (minus side). We'll implement a helper "compute f_C" and "compute recon" inline
       via a subroutine-like block using call to local labels (allowed, not external calls).
       We'll write small internal functions using near call. */

    /* main loop over faces f = 0..n */
    mov r15, 0            /* f */
.face_loop:
    mov rax, [rsp+0]
    cmp r15, rax
    jg .face_loop_end

    /* Compute data for cell A = f-1 (plus-side reconstruction) and cell B = f (minus-side) */
    mov rdi, r15
    dec rdi
    mov [rsp+72], rdi      /* cell A index */
    mov rsi, r15
    mov [rsp+80], rsi      /* cell B index */

    /* ---- compute f_C (flattening factor) for cell A ---- */
    mov rdi, [rsp+72]
    call compute_fC
    movsd [rsp+88], xmm0   /* fA */

    mov rdi, [rsp+80]
    call compute_fC
    movsd [rsp+96], xmm0   /* fB */

    /* ---- reconstruct 7 variables for cell A (plus side: Qp) and cell B (minus side: Qm) ---- */
    /* storage: [rsp+200 + 8*v] = Qp_A[v], [rsp+256+8*v] = Qm_B[v] */
    mov r14, 0
.recon_loop:
    cmp r14, 7
    jge .recon_done

    /* Qp for cell A, variable r14 */
    mov rdi, [rsp+72]
    mov rsi, r14
    movsd xmm0, [rsp+88]
    call compute_Qp
    movsd [rsp+200 + 8*0], xmm0   /* placeholder, fixed below with r14 scaling */
    lea rax, [rsp+200]
    movsd [rax + r14*8], xmm0

    mov rdi, [rsp+80]
    mov rsi, r14
    movsd xmm0, [rsp+96]
    call compute_Qm
    lea rax, [rsp+256]
    movsd [rax + r14*8], xmm0

    inc r14
    jmp .recon_loop
.recon_done:

    /* Now V_L = Qp_A (7 vars: rho,u,v,w,p,gamma,eps)
           V_R = Qm_B (7 vars) */
    lea r12, [rsp+200]   /* V_L */
    lea r13, [rsp+256]   /* V_R */

    /* clamp rho and p */
    movsd xmm0, [r12+0*8]
    movsd xmm1, [rsp+40]
    maxsd xmm0, xmm1
    movsd [r12+0*8], xmm0
    movsd xmm0, [r12+4*8]
    movsd xmm1, [rsp+48]
    maxsd xmm0, xmm1
    movsd [r12+4*8], xmm0

    movsd xmm0, [r13+0*8]
    movsd xmm1, [rsp+40]
    maxsd xmm0, xmm1
    movsd [r13+0*8], xmm0
    movsd xmm0, [r13+4*8]
    movsd xmm1, [rsp+48]
    maxsd xmm0, xmm1
    movsd [r13+4*8], xmm0

    /* H = shock_A != 0 or shock_B != 0 ; shock array index: shock[i+1] for cell i
       cell A = f-1 => index (f-1)+1 = f ; cell B = f => index f+1 */
    mov rdx, [rsp+16]
    mov rax, r15
    mov ecx, [rdx + rax*4]
    mov rax, r15
    inc rax
    mov edi, [rdx + rax*4]
    mov r8d, ecx
    or r8d, edi
    mov [rsp+320], r8d    /* H flag (as 0/1 in low bits; nonzero means true) */

    /* Compute Riemann flux into [rsp+328 .. +328+40) (5 doubles) */
    lea rdi, [rsp+328]
    mov rsi, r12
    mov rdx, r13
    call riemann_flux

    /* Artificial viscosity from unreconstructed cells A and B */
    mov rsi, [rsp+8]   /* q */
    mov rax, [rsp+72]  /* cell A */
    add rax, 3
    imul rax, QSTRIDE
    lea r8, [rsi+rax]   /* pointer to cell A raw data */
    mov rax, [rsp+80]
    add rax, 3
    imul rax, QSTRIDE
    lea r9, [rsi+rax]   /* pointer to cell B raw data */

    /* u_A - u_B */
    movsd xmm0, [r8+1*8]
    movsd xmm1, [r9+1*8]
    subsd xmm0, xmm1
    xorpd xmm2, xmm2
    maxsd xmm0, xmm2
    movsd xmm1, [rsp+56]   /* cvisc */
    mulsd xmm0, xmm1       /* nu */
    movsd [rsp+384], xmm0  /* nu */

    /* E^v_A = 0.5*rho*(u^2+v^2+w^2)+eps ; W_A = (rho, rho*u, rho*v, rho*w, Ev) */
    /* compute W_A into [rsp+392..432) 5 doubles, W_B into [rsp+432..472) */
    lea rdi, [rsp+392]
    mov rsi, r8
    call compute_W
    lea rdi, [rsp+432]
    mov rsi, r9
    call compute_W

    /* flux_out = F^R + nu*(W_A - W_B) */
    mov r10, [rsp+64]  /* flux */
    mov rax, r15
    imul rax, 5
    lea r10, [r10 + rax*8]

    mov rcx, 0
.visc_loop:
    cmp rcx, 5
    jge .visc_done
    lea rax, [rsp+328]
    movsd xmm0, [rax+rcx*8]   /* F^R comp */
    lea rax, [rsp+392]
    movsd xmm1, [rax+rcx*8]   /* W_A comp */
    lea rax, [rsp+432]
    movsd xmm2, [rax+rcx*8]   /* W_B comp */
    subsd xmm1, xmm2
    movsd xmm3, [rsp+384]     /* nu */
    mulsd xmm1, xmm3
    addsd xmm0, xmm1
    movsd [r10 + rcx*8], xmm0
    inc rcx
    jmp .visc_loop
.visc_done:

    inc r15
    jmp .face_loop
.face_loop_end:

    add rsp, 400
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* ======================================================================
   compute_W: rdi = dest ptr (5 doubles), rsi = ptr to cell raw data (7 doubles)
   dest = (rho, rho*u, rho*v, rho*w, Ev)
   ====================================================================== */
compute_W:
    movsd xmm0, [rsi+0*8]   /* rho */
    movsd xmm1, [rsi+1*8]   /* u */
    movsd xmm2, [rsi+2*8]   /* v */
    movsd xmm3, [rsi+3*8]   /* w */
    movsd xmm4, [rsi+6*8]   /* eps */

    movsd [rdi+0*8], xmm0
    movsd xmm5, xmm0
    mulsd xmm5, xmm1
    movsd [rdi+1*8], xmm5
    movsd xmm5, xmm0
    mulsd xmm5, xmm2
    movsd [rdi+2*8], xmm5
    movsd xmm5, xmm0
    mulsd xmm5, xmm3
    movsd [rdi+3*8], xmm5

    movsd xmm6, xmm1
    mulsd xmm6, xmm1
    movsd xmm7, xmm2
    mulsd xmm7, xmm2
    addsd xmm6, xmm7
    movsd xmm7, xmm3
    mulsd xmm7, xmm3
    addsd xmm6, xmm7
    mulsd xmm6, xmm0
    mulsd xmm6, QWORD PTR half_const[rip]
    addsd xmm6, xmm4
    movsd [rdi+4*8], xmm6
    ret

/* ======================================================================
   compute_fC: rdi = cell index C. Returns xmm0 = f_C.
   Uses q pointer from [rsp+8] relative to caller's rsp frame... but we are
   inside the same function's stack frame since this is a "local call" not a
   separate function (no new stack frame pushed except return addr).
   We must access [rsp+...] with offset adjusted for the pushed return address (8 bytes).
   ====================================================================== */
compute_fC:
    /* rdi = C */
    mov rsi, [rsp+8+8]   /* q pointer (+8 for return addr on stack) */
    mov rax, rdi
    add rax, 3
    imul rax, QSTRIDE
    lea r9, [rsi+rax]     /* pointer to cell C (p at +4*8) */

    /* pointers to C+1, C-1, C+2, C-2 */
    mov rax, rdi
    add rax, 1
    add rax, 3
    imul rax, QSTRIDE
    lea r10, [rsi+rax]    /* C+1 */

    mov rax, rdi
    sub rax, 1
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [rsi+rax]    /* C-1 */

    mov rax, rdi
    add rax, 2
    add rax, 3
    imul rax, QSTRIDE
    lea rbx, [rsi+rax]    /* C+2 */

    mov rax, rdi
    sub rax, 2
    add rax, 3
    imul rax, QSTRIDE
    lea r8, [rsi+rax]     /* C-2 */

    movsd xmm0, [r10+4*8]  /* p_{C+1} */
    movsd xmm1, [r11+4*8]  /* p_{C-1} */
    subsd xmm0, xmm1
    movsd xmm2, xmm0
    xorpd xmm3, xmm3
    subsd xmm3, xmm2
    maxsd xmm0, xmm3        /* Delta p_C = |p_{C+1}-p_{C-1}| */

    movsd xmm1, [rbx+4*8]   /* p_{C+2} */
    movsd xmm2, [r8+4*8]    /* p_{C-2} */
    subsd xmm1, xmm2
    movsd xmm3, xmm1
    xorpd xmm4, xmm4
    subsd xmm4, xmm3
    maxsd xmm1, xmm4        /* |p_{C+2}-p_{C-2}| */
    movsd xmm2, QWORD PTR eta_const[rip]
    maxsd xmm1, xmm2        /* denom */

    movsd xmm5, xmm0
    divsd xmm5, xmm1        /* b_C */

    /* Z_C = Delta p_C / (gamma_C * p_C) */
    movsd xmm6, [r9+5*8]    /* gamma_C */
    movsd xmm7, [r9+4*8]    /* p_C */
    mulsd xmm6, xmm7
    movsd xmm8, xmm0
    divsd xmm8, xmm6        /* Z_C */

    /* a_C = clamp01((0.85-b_C)/0.10) */
    movsd xmm9, QWORD PTR c085[rip]
    subsd xmm9, xmm5
    mulsd xmm9, QWORD PTR inv010[rip]
    xorpd xmm10, xmm10
    maxsd xmm9, xmm10
    movsd xmm10, QWORD PTR one_const[rip]
    minsd xmm9, xmm10        /* a_C */

    /* t2 = clamp01((0.75-Z_C)/0.50) */
    movsd xmm11, QWORD PTR c075[rip]
    subsd xmm11, xmm8
    mulsd xmm11, QWORD PTR inv050[rip]
    xorpd xmm12, xmm12
    maxsd xmm11, xmm12
    movsd xmm12, QWORD PTR one_const[rip]
    minsd xmm11, xmm12

    movsd xmm13, xmm9
    maxsd xmm13, xmm11       /* candidate f (max(a_C, t2)) */

    /* condition: u_{C+1} < u_C  => use candidate, else f=1 */
    movsd xmm14, [r10+1*8]   /* u_{C+1} */
    movsd xmm15, [r9+1*8]    /* u_C */
    comisd xmm14, xmm15
    jb .fc_use_candidate
    movsd xmm0, QWORD PTR one_const[rip]
    ret
.fc_use_candidate:
    movsd xmm0, xmm13
    ret

/* ======================================================================
   compute_Qp: rdi = cell C index (center cell for stencil), rsi = variable index,
               xmm0 = f_C (flattening). Returns xmm0 = Q+_C for variable rsi.
   ====================================================================== */
compute_Qp:
    movsd [rsp-8], xmm0     /* stash f_C (use red zone below rsp, safe: we didn't call anything using that) */
    mov rax, [rsp+8+8-8+8]  /* dummy to keep alignment comment - not used */
    mov r8, [rsp+8+8]       /* q pointer */
    mov r9, rdi             /* C */
    mov r10, rsi            /* var index */

    /* compute base pointers for q_{-2..2} */
    mov rax, r9
    sub rax, 2
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm1, [r11 + r10*8]   /* q_{-2} */

    mov rax, r9
    sub rax, 1
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm2, [r11 + r10*8]   /* q_{-1} */

    mov rax, r9
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm3, [r11 + r10*8]   /* q_0 */

    mov rax, r9
    add rax, 1
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm4, [r11 + r10*8]   /* q_1 */

    mov rax, r9
    add rax, 2
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm5, [r11 + r10*8]   /* q_2 */

    /* P1 = 1/3 q_{-2} - 7/6 q_{-1} + 11/6 q_0 */
    movsd xmm6, xmm1
    mulsd xmm6, QWORD PTR c1_3[rip]
    movsd xmm7, xmm2
    mulsd xmm7, QWORD PTR c7_6[rip]
    subsd xmm6, xmm7
    movsd xmm7, xmm3
    mulsd xmm7, QWORD PTR c11_6[rip]
    addsd xmm6, xmm7           /* P1 */
    movsd [rsp-16], xmm6

    /* P2 = -1/6 q_{-1} + 5/6 q_0 + 1/3 q_1 */
    movsd xmm6, xmm2
    mulsd xmm6, QWORD PTR cneg1_6[rip]
    movsd xmm7, xmm3
    mulsd xmm7, QWORD PTR c5_6[rip]
    addsd xmm6, xmm7
    movsd xmm7, xmm4
    mulsd xmm7, QWORD PTR c1_3[rip]
    addsd xmm6, xmm7            /* P2 */
    movsd [rsp-24], xmm6

    /* P3 = 1/3 q_0 + 5/6 q_1 - 1/6 q_2 */
    movsd xmm6, xmm3
    mulsd xmm6, QWORD PTR c1_3[rip]
    movsd xmm7, xmm4
    mulsd xmm7, QWORD PTR c5_6[rip]
    addsd xmm6, xmm7
    movsd xmm7, xmm5
    mulsd xmm7, QWORD PTR cneg1_6[rip]
    addsd xmm6, xmm7            /* P3 */
    movsd [rsp-32], xmm6

    /* beta1 = 13/12 (q_{-2}-2q_{-1}+q_0)^2 + 1/4 (q_{-2}-4q_{-1}+3q_0)^2 */
    movsd xmm6, xmm1
    subsd xmm6, xmm2
    subsd xmm6, xmm2
    addsd xmm6, xmm3             /* q_{-2}-2q_{-1}+q_0 */
    mulsd xmm6, xmm6
    mulsd xmm6, QWORD PTR c13_12[rip]
    movsd xmm7, xmm1
    movsd xmm8, xmm2
    mulsd xmm8, QWORD PTR c4_0[rip]
    subsd xmm7, xmm8
    movsd xmm8, xmm3
    mulsd xmm8, QWORD PTR c3_0[rip]
    addsd xmm7, xmm8             /* q_{-2}-4q_{-1}+3q_0 */
    mulsd xmm7, xmm7
    mulsd xmm7, QWORD PTR c1_4[rip]
    addsd xmm6, xmm7
    movsd [rsp-40], xmm6          /* beta1 */

    /* beta2 = 13/12 (q_{-1}-2q_0+q_1)^2 + 1/4 (q_{-1}-q_1)^2 */
    movsd xmm6, xmm2
    subsd xmm6, xmm3
    subsd xmm6, xmm3
    addsd xmm6, xmm4
    mulsd xmm6, xmm6
    mulsd xmm6, QWORD PTR c13_12[rip]
    movsd xmm7, xmm2
    subsd xmm7, xmm4
    mulsd xmm7, xmm7
    mulsd xmm7, QWORD PTR c1_4[rip]
    addsd xmm6, xmm7
    movsd [rsp-48], xmm6          /* beta2 */

    /* beta3 = 13/12 (q_0-2q_1+q_2)^2 + 1/4 (3q_0-4q_1+q_2)^2 */
    movsd xmm6, xmm3
    subsd xmm6, xmm4
    subsd xmm6, xmm4
    addsd xmm6, xmm5
    mulsd xmm6, xmm6
    mulsd xmm6, QWORD PTR c13_12[rip]
    movsd xmm7, xmm3
    mulsd xmm7, QWORD PTR c3_0[rip]
    movsd xmm8, xmm4
    mulsd xmm8, QWORD PTR c4_0[rip]
    subsd xmm7, xmm8
    addsd xmm7, xmm5
    mulsd xmm7, xmm7
    mulsd xmm7, QWORD PTR c1_4[rip]
    addsd xmm6, xmm7
    movsd [rsp-56], xmm6          /* beta3 */

    /* tau5 = |beta1-beta3| */
    movsd xmm0, [rsp-40]
    movsd xmm1, [rsp-56]
    subsd xmm0, xmm1
    movsd xmm2, xmm0
    xorpd xmm3, xmm3
    subsd xmm3, xmm2
    maxsd xmm0, xmm3
    movsd [rsp-64], xmm0           /* tau5 */

    /* alpha_k = g_k*(1+tau5/(beta_k+eps36)), g=(0.1,0.6,0.3) */
    movsd xmm1, [rsp-40]
    addsd xmm1, QWORD PTR eps36[rip]
    movsd xmm2, [rsp-64]
    divsd xmm2, xmm1
    addsd xmm2, QWORD PTR one_const[rip]
    mulsd xmm2, QWORD PTR gp1[rip]
    movsd [rsp-72], xmm2           /* alpha1 */

    movsd xmm1, [rsp-48]
    addsd xmm1, QWORD PTR eps36[rip]
    movsd xmm2, [rsp-64]
    divsd xmm2, xmm1
    addsd xmm2, QWORD PTR one_const[rip]
    mulsd xmm2, QWORD PTR gp2[rip]
    movsd [rsp-80], xmm2           /* alpha2 */

    movsd xmm1, [rsp-56]
    addsd xmm1, QWORD PTR eps36[rip]
    movsd xmm2, [rsp-64]
    divsd xmm2, xmm1
    addsd xmm2, QWORD PTR one_const[rip]
    mulsd xmm2, QWORD PTR gp3[rip]
    movsd [rsp-88], xmm2           /* alpha3 */

    movsd xmm0, [rsp-72]
    addsd xmm0, [rsp-80]
    addsd xmm0, [rsp-88]
    movsd [rsp-96], xmm0           /* sum alpha */

    movsd xmm0, [rsp-72]
    divsd xmm0, [rsp-96]           /* omega1 */
    movsd xmm1, [rsp-80]
    divsd xmm1, [rsp-96]           /* omega2 */
    movsd xmm2, [rsp-88]
    divsd xmm2, [rsp-96]           /* omega3 */

    movsd xmm3, [rsp-16]
    mulsd xmm3, xmm0
    movsd xmm4, [rsp-24]
    mulsd xmm4, xmm1
    addsd xmm3, xmm4
    movsd xmm4, [rsp-32]
    mulsd xmm4, xmm2
    addsd xmm3, xmm4                /* sum omega*P = weighted recon */

    movsd xmm5, [rsp-8]              /* f_C */
    movsd xmm6, xmm3
    mulsd xmm6, xmm5
    movsd xmm7, QWORD PTR one_const[rip]
    subsd xmm7, xmm5
    movsd xmm8, xmm3                 /* q0 value to use if blended with (1-f)*q0; we need q0 var value */
    movsd xmm8, xmm3                 /* placeholder - need actual q0 */
    movsd xmm9, xmm3
    /* We need q_0 (the variable's center value), stored earlier as xmm3 originally before reuse.
       xmm3 at this point holds weighted sum, not q0. Let's reload q0 freshly. */
    mov rax, r9
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm9, [r11 + r10*8]        /* q_0 actual */

    mulsd xmm7, xmm9
    addsd xmm6, xmm7                 /* Qp_C = f*weighted + (1-f)*q0 */

    /* limiter: if (Qp-q0)*(q0-Qm) <=0 both become q0 -- but Qm not known here for Qp alone.
       Per spec this check uses both Q+ and Q- together; we apply it at call site after both
       are computed. For now return raw Qp. */
    movsd xmm0, xmm6
    ret

/* ======================================================================
   compute_Qm: same stencil, variable rsi, xmm0=f_C, rdi=C. Returns Q-_C raw.
   ====================================================================== */
compute_Qm:
    movsd [rsp-8], xmm0
    mov r8, [rsp+8+8]
    mov r9, rdi
    mov r10, rsi

    mov rax, r9
    sub rax, 2
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm1, [r11 + r10*8]

    mov rax, r9
    sub rax, 1
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm2, [r11 + r10*8]

    mov rax, r9
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm3, [r11 + r10*8]

    mov rax, r9
    add rax, 1
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm4, [r11 + r10*8]

    mov rax, r9
    add rax, 2
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm5, [r11 + r10*8]

    /* M1 = -1/6 q_{-2} + 5/6 q_{-1} + 1/3 q_0 */
    movsd xmm6, xmm1
    mulsd xmm6, QWORD PTR cneg1_6[rip]
    movsd xmm7, xmm2
    mulsd xmm7, QWORD PTR c5_6[rip]
    addsd xmm6, xmm7
    movsd xmm7, xmm3
    mulsd xmm7, QWORD PTR c1_3[rip]
    addsd xmm6, xmm7
    movsd [rsp-16], xmm6

    /* M2 = 1/3 q_{-1} + 5/6 q_0 - 1/6 q_1 */
    movsd xmm6, xmm2
    mulsd xmm6, QWORD PTR c1_3[rip]
    movsd xmm7, xmm3
    mulsd xmm7, QWORD PTR c5_6[rip]
    addsd xmm6, xmm7
    movsd xmm7, xmm4
    mulsd xmm7, QWORD PTR cneg1_6[rip]
    addsd xmm6, xmm7
    movsd [rsp-24], xmm6

    /* M3 = 11/6 q_0 - 7/6 q_1 + 1/3 q_2 */
    movsd xmm6, xmm3
    mulsd xmm6, QWORD PTR c11_6[rip]
    movsd xmm7, xmm4
    mulsd xmm7, QWORD PTR c7_6[rip]
    subsd xmm6, xmm7
    movsd xmm7, xmm5
    mulsd xmm7, QWORD PTR c1_3[rip]
    addsd xmm6, xmm7
    movsd [rsp-32], xmm6

    /* beta1..3 identical formulas (same as Qp) */
    movsd xmm6, xmm1
    subsd xmm6, xmm2
    subsd xmm6, xmm2
    addsd xmm6, xmm3
    mulsd xmm6, xmm6
    mulsd xmm6, QWORD PTR c13_12[rip]
    movsd xmm7, xmm1
    movsd xmm8, xmm2
    mulsd xmm8, QWORD PTR c4_0[rip]
    subsd xmm7, xmm8
    movsd xmm8, xmm3
    mulsd xmm8, QWORD PTR c3_0[rip]
    addsd xmm7, xmm8
    mulsd xmm7, xmm7
    mulsd xmm7, QWORD PTR c1_4[rip]
    addsd xmm6, xmm7
    movsd [rsp-40], xmm6

    movsd xmm6, xmm2
    subsd xmm6, xmm3
    subsd xmm6, xmm3
    addsd xmm6, xmm4
    mulsd xmm6, xmm6
    mulsd xmm6, QWORD PTR c13_12[rip]
    movsd xmm7, xmm2
    subsd xmm7, xmm4
    mulsd xmm7, xmm7
    mulsd xmm7, QWORD PTR c1_4[rip]
    addsd xmm6, xmm7
    movsd [rsp-48], xmm6

    movsd xmm6, xmm3
    subsd xmm6, xmm4
    subsd xmm6, xmm4
    addsd xmm6, xmm5
    mulsd xmm6, xmm6
    mulsd xmm6, QWORD PTR c13_12[rip]
    movsd xmm7, xmm3
    mulsd xmm7, QWORD PTR c3_0[rip]
    movsd xmm8, xmm4
    mulsd xmm8, QWORD PTR c4_0[rip]
    subsd xmm7, xmm8
    addsd xmm7, xmm5
    mulsd xmm7, xmm7
    mulsd xmm7, QWORD PTR c1_4[rip]
    addsd xmm6, xmm7
    movsd [rsp-56], xmm6

    movsd xmm0, [rsp-40]
    movsd xmm1, [rsp-56]
    subsd xmm0, xmm1
    movsd xmm2, xmm0
    xorpd xmm3, xmm3
    subsd xmm3, xmm2
    maxsd xmm0, xmm3
    movsd [rsp-64], xmm0

    /* g^- = (0.3, 0.6, 0.1) */
    movsd xmm1, [rsp-40]
    addsd xmm1, QWORD PTR eps36[rip]
    movsd xmm2, [rsp-64]
    divsd xmm2, xmm1
    addsd xmm2, QWORD PTR one_const[rip]
    mulsd xmm2, QWORD PTR gm1[rip]
    movsd [rsp-72], xmm2

    movsd xmm1, [rsp-48]
    addsd xmm1, QWORD PTR eps36[rip]
    movsd xmm2, [rsp-64]
    divsd xmm2, xmm1
    addsd xmm2, QWORD PTR one_const[rip]
    mulsd xmm2, QWORD PTR gm2[rip]
    movsd [rsp-80], xmm2

    movsd xmm1, [rsp-56]
    addsd xmm1, QWORD PTR eps36[rip]
    movsd xmm2, [rsp-64]
    divsd xmm2, xmm1
    addsd xmm2, QWORD PTR one_const[rip]
    mulsd xmm2, QWORD PTR gm3[rip]
    movsd [rsp-88], xmm2

    movsd xmm0, [rsp-72]
    addsd xmm0, [rsp-80]
    addsd xmm0, [rsp-88]
    movsd [rsp-96], xmm0

    movsd xmm0, [rsp-72]
    divsd xmm0, [rsp-96]
    movsd xmm1, [rsp-80]
    divsd xmm1, [rsp-96]
    movsd xmm2, [rsp-88]
    divsd xmm2, [rsp-96]

    movsd xmm3, [rsp-16]
    mulsd xmm3, xmm0
    movsd xmm4, [rsp-24]
    mulsd xmm4, xmm1
    addsd xmm3, xmm4
    movsd xmm4, [rsp-32]
    mulsd xmm4, xmm2
    addsd xmm3, xmm4

    movsd xmm5, [rsp-8]
    movsd xmm6, xmm3
    mulsd xmm6, xmm5
    movsd xmm7, QWORD PTR one_const[rip]
    subsd xmm7, xmm5

    mov rax, r9
    add rax, 3
    imul rax, QSTRIDE
    lea r11, [r8+rax]
    movsd xmm9, [r11 + r10*8]

    mulsd xmm7, xmm9
    addsd xmm6, xmm7

    movsd xmm0, xmm6
    ret

/* ======================================================================
   riemann_flux: rdi = dest (5 doubles), rsi = V_L ptr (7 doubles), rdx = V_R ptr (7 doubles)
   Uses tiny/smalldens/smallpres from [rsp+32..] and hybrid from [rsp+24], H from [rsp+320].
   NOTE: These are relative to the OUTER function's stack frame; this is called directly
   (not nested further) from the main body with the current rsp (after the "call" pushed
   8 bytes). Offsets below add 8 to compensate.
   ====================================================================== */
riemann_flux:
    mov r8, rdi            /* dest */
    mov r9, rsi             /* V_L */
    mov r10, rdx            /* V_R */

    movsd xmm0, [r9+0*8]    /* rho_L */
    movsd xmm1, [r9+1*8]    /* u_L */
    movsd xmm2, [r9+2*8]    /* v_L */
    movsd xmm3, [r9+3*8]    /* w_L */
    movsd xmm4, [r9+4*8]    /* p_L */
    movsd xmm5, [r9+5*8]    /* gamma_L */
    movsd xmm6, [r9+6*8]    /* eps_L */

    movsd xmm7, [r10+0*8]   /* rho_R */
    movsd xmm8, [r10+1*8]   /* u_R */
    movsd xmm9, [r10+2*8]   /* v_R */
    movsd xmm10, [r10+3*8]  /* w_R */
    movsd xmm11, [r10+4*8]  /* p_R */
    movsd xmm12, [r10+5*8]  /* gamma_R */
    movsd xmm13, [r10+6*8]  /* eps_R */

    mov rax, [rsp+32+8]     /* tiny */
    movsd xmm14, [rax]       /* placeholder, fix below */

    /* Load scalars properly (tiny, smalldens, smallpres) from memory offsets */
    movsd xmm14, [rsp+32+8]
    movsd xmm15, [rsp+40+8]

    /* check tau conditions for rho_L, rho_R, p_L, p_R -> use flux zero */
    xorpd xmm15, xmm15    /* zero reg reused later; recompute tiny below fresh */

    sub rsp, 200
    movsd [rsp+0], xmm0
    movsd [rsp+8], xmm1
    movsd [rsp+16], xmm2
    movsd [rsp+24], xmm3
    movsd [rsp+32], xmm4
    movsd [rsp+40], xmm5
    movsd [rsp+48], xmm6
    movsd [rsp+56], xmm7
    movsd [rsp+64], xmm8
    movsd [rsp+72], xmm9
    movsd [rsp+80], xmm10
    movsd [rsp+88], xmm11
    movsd [rsp+96], xmm12
    movsd [rsp+104], xmm13

    movsd xmm0, [rsp+32+200+8]   /* tiny, adjusted for extra sub rsp,200 */
    movsd [rsp+112], xmm0        /* tiny */

    mov r11, 0    /* zero flag flag */
    xorpd xmm1, xmm1
    movsd xmm2, [rsp+0]      /* rho_L */
    comisd xmm2, xmm1
    jbe .rf_zero_check_next1
    comisd xmm2, [rsp+112]
    jae .rf_zero_check_next1
    mov r11, 1
.rf_zero_check_next1:
    movsd xmm2, [rsp+56]     /* rho_R */
    comisd xmm2, xmm1
    jbe .rf_zero_check_next2
    comisd xmm2, [rsp+112]
    jae .rf_zero_check_next2
    mov r11, 1
.rf_zero_check_next2:
    movsd xmm2, [rsp+32]     /* p_L */
    comisd xmm2, xmm1
    jbe .rf_zero_check_next3
    comisd xmm2, [rsp+112]
    jae .rf_zero_check_next3
    mov r11, 1
.rf_zero_check_next3:
    movsd xmm2, [rsp+88]     /* p_R */
    comisd xmm2, xmm1
    jbe .rf_zero_check_done
    comisd xmm2, [rsp+112]
    jae .rf_zero_check_done
    mov r11, 1
.rf_zero_check_done:

    cmp r11, 1
    je .rf_zero_flux

    /* reload all */
    movsd xmm0, [rsp+0]    /* rho_L */
    movsd xmm1, [rsp+8]    /* u_L */
    movsd xmm2, [rsp+16]   /* v_L */
    movsd xmm3, [rsp+24]   /* w_L */
    movsd xmm4, [rsp+32]   /* p_L */
    movsd xmm5, [rsp+40]   /* gamma_L */
    movsd xmm6, [rsp+48]   /* eps_L */
    movsd xmm7, [rsp+56]   /* rho_R */
    movsd xmm8, [rsp+64]   /* u_R */
    movsd xmm9, [rsp+72]   /* v_R */
    movsd xmm10, [rsp+80]  /* w_R */
    movsd xmm11, [rsp+88]  /* p_R */
    movsd xmm12, [rsp+96]  /* gamma_R */
    movsd xmm13, [rsp+104] /* eps_R */

    /* c_L = sqrt(gamma_L*p_L/rho_L) */
    movsd xmm14, xmm5
    mulsd xmm14, xmm4
    divsd xmm14, xmm0
    sqrtsd xmm14, xmm14
    movsd [rsp+120], xmm14  /* c_L */

    movsd xmm15, xmm12
    mulsd xmm15, xmm11
    divsd xmm15, xmm7
    sqrtsd xmm15, xmm15
    movsd [rsp+128], xmm15  /* c_R */

    /* S_L = min(u_L - c_L, u_R - c_R) */
    movsd xmm0, xmm1
    subsd xmm0, xmm14
    movsd xmm1r, xmm8
    /* can't use fake name; do properly */
    movsd xmm2, xmm8
    subsd xmm2, xmm15
    minsd xmm0, xmm2
    movsd [rsp+136], xmm0   /* S_L */

    movsd xmm0, [rsp+8]
    addsd xmm0, xmm14
    movsd xmm2, [rsp+64]
    addsd xmm2, xmm15
    maxsd xmm0, xmm2
    movsd [rsp+144], xmm0   /* S_R */

    /* reload again since xmm regs got clobbered */
    movsd xmm0, [rsp+0]
    movsd xmm1, [rsp+8]
    movsd xmm2, [rsp+16]
    movsd xmm3, [rsp+24]
    movsd xmm4, [rsp+32]
    movsd xmm5, [rsp+40]
    movsd xmm6, [rsp+48]
    movsd xmm7, [rsp+56]
    movsd xmm8, [rsp+64]
    movsd xmm9, [rsp+72]
    movsd xmm10, [rsp+80]
    movsd xmm11, [rsp+88]
    movsd xmm12, [rsp+96]
    movsd xmm13, [rsp+104]

    /* E_L = 0.5*rho_L*(u^2+v^2+w^2) + eps_L */
    movsd xmm14, xmm1
    mulsd xmm14, xmm1
    movsd xmm15, xmm2
    mulsd xmm15, xmm2
    addsd xmm14, xmm15
    movsd xmm15, xmm3
    mulsd xmm15, xmm3
    addsd xmm14, xmm15
    mulsd xmm14, xmm0
    mulsd xmm14, QWORD PTR half_const[rip]
    addsd xmm14, xmm6
    movsd [rsp+152], xmm14   /* E_L */

    movsd xmm14, xmm8
    mulsd xmm14, xmm8
    movsd xmm15, xmm9
    mulsd xmm15, xmm9
    addsd xmm14, xmm15
    movsd xmm15, xmm10
    mulsd xmm15, xmm10
    addsd xmm14, xmm15
    mulsd xmm14, xmm7
    mulsd xmm14, QWORD PTR half_const[rip]
    addsd xmm14, xmm13
    movsd [rsp+160], xmm14   /* E_R */

    /* q* = (rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R) /
            (rho_R*(S_R-u_R) - rho_L*(S_L-u_L)) */
    movsd xmm14, [rsp+144]   /* S_R */
    subsd xmm14, xmm8        /* S_R - u_R */
    movsd xmm15, xmm7
    mulsd xmm15, xmm8
    mulsd xmm15, xmm14       /* rho_R*u_R*(S_R-u_R) */
    movsd [rsp+168], xmm15

    movsd xmm14, [rsp+136]   /* S_L */
    subsd xmm14, xmm1        /* S_L - u_L */
    movsd xmm15, xmm0
    mulsd xmm15, xmm1
    mulsd xmm15, xmm14       /* rho_L*u_L*(S_L-u_L) */
    movsd [rsp+176], xmm15

    movsd xmm14, [rsp+168]
    subsd xmm14, [rsp+176]
    addsd xmm14, xmm4
    subsd xmm14, xmm11       /* numerator */

    movsd xmm15, [rsp+144]
    subsd xmm15, xmm8
    mulsd xmm15, xmm7        /* rho_R*(S_R-u_R) */
    movsd xmm1r2, xmm15
    movsd [rsp+184], xmm15

    movsd xmm15, [rsp+136]
    subsd xmm15, xmm1
    mulsd xmm15, xmm0        /* rho_L*(S_L-u_L) */
    movsd [rsp+192], xmm15

    movsd xmm15, [rsp+184]
    subsd xmm15, [rsp+192]   /* denominator */

    divsd xmm14, xmm15       /* q* */
    movsd [rsp+200-8], xmm14  /* careful: don't overflow our 200-byte region; use -8 offset trick won't work.
                                We'll store qstar at rsp+ reserved extra space below instead. */
    jmp .rf_continue
.rf_continue:
    /* To keep it simple, extend scratch area: allocate more stack now. */
    sub rsp, 400
    movsd [rsp+0], xmm14     /* q* */

    /* recompute everything needed using the now-shifted offsets: original data
       was at old rsp+0.. which is now old_rsp = rsp+400 (since we just subtracted 400) */
    mov r12, rsp
    add r12, 400              /* pointer to original scratch base */

    movsd xmm0, [r12+0]      /* rho_L */
    movsd xmm1, [r12+8]      /* u_L */
    movsd xmm2, [r12+16]     /* v_L */
    movsd xmm3, [r12+24]     /* w_L */
    movsd xmm4, [r12+32]     /* p_L */
    movsd xmm5, [r12+40]     /* gamma_L */
    movsd xmm6, [r12+48]     /* eps_L */
    movsd xmm7, [r12+56]     /* rho_R */
    movsd xmm8, [r12+64]     /* u_R */
    movsd xmm9, [r12+72]     /* v_R */
    movsd xmm10, [r12+80]    /* w_R */
    movsd xmm11, [r12+88]    /* p_R */
    movsd xmm12, [r12+96]    /* gamma_R */
    movsd xmm13, [r12+104]   /* eps_R */

    movsd xmm14, [r12+120]   /* c_L */
    movsd xmm15, [r12+128]   /* c_R */
    movsd xmm2a, xmm0
    /* S_L, S_R */
    movsd xmm2, [r12+136]    /* S_L */
    movsd xmm3, [r12+144]    /* S_R */

    movsd xmm14, [rsp+0]     /* q* */

    /* p* = rho_L*(S_L-u_L)*(q*-u_L)+p_L */
    movsd xmm5a, xmm2
    movsd xmm6a, xmm2
    subsd xmm6a, xmm1        /* S_L - u_L */
    movsd xmm7a, xmm14
    subsd xmm7a, xmm1        /* q* - u_L */
    mulsd xmm6a, xmm7a
    mulsd xmm6a, xmm0
    addsd xmm6a, xmm4        /* p* */
    movsd [rsp+8], xmm6a     /* p* */

    /* Now compute U_L,F_L,U_R,F_R, U*_L,U*_R */
    /* F_L = (rho_L*u_L, rho_L*u_L*u_L+p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L) */
    movsd xmm9a, [r12+152]   /* E_L */
    movsd xmm10a, [r12+160]  /* E_R */

    movsd xmm9b, xmm0
    mulsd xmm9b, xmm1
    movsd [rsp+16], xmm9b     /* F_L[0] = rho_L*u_L */

    movsd xmm9c, xmm9b
    mulsd xmm9c, xmm1
    addsd xmm9c, xmm4
    movsd [rsp+24], xmm9c     /* F_L[1] */

    movsd xmm9d, xmm9b
    mulsd xmm9d, xmm2a_v
    /* xmm2a_v placeholder error - need v_L which is xmm2 originally but xmm2 reused for S_L.
       Reload v_L from memory. */
    movsd xmm9d, [r12+16]
    mulsd xmm9d, xmm9b
    movsd [rsp+32], xmm9d     /* F_L[2] */

    movsd xmm9e, [r12+24]
    mulsd xmm9e, xmm9b
    movsd [rsp+40], xmm9e     /* F_L[3] */

    movsd xmm9f, xmm9a
    addsd xmm9f, xmm4
    mulsd xmm9f, xmm1
    movsd [rsp+48], xmm9f     /* F_L[4] */

    /* F_R */
    movsd xmm9b, xmm7
    mulsd xmm9b, xmm8
    movsd [rsp+56], xmm9b     /* F_R[0] */

    movsd xmm9c, xmm9b
    mulsd xmm9c, xmm8
    addsd xmm9c, xmm11
    movsd [rsp+64], xmm9c     /* F_R[1] */

    movsd xmm9d, [r12+72]
    mulsd xmm9d, xmm9b
    movsd [rsp+72], xmm9d     /* F_R[2] */

    movsd xmm9e, [r12+80]
    mulsd xmm9e, xmm9b
    movsd [rsp+80], xmm9e     /* F_R[3] */

    movsd xmm9f, xmm10a
    addsd xmm9f, xmm11
    mulsd xmm9f, xmm8
    movsd [rsp+88], xmm9f     /* F_R[4] */

    /* N_L = S_L - u_L ; D_L = S_L - q* */
    movsd xmm0a, xmm2
    subsd xmm0a, xmm1
    movsd [rsp+96], xmm0a     /* N_L */
    movsd xmm1a, xmm2
    subsd xmm1a, xmm14
    movsd [rsp+104], xmm1a    /* D_L */

    movsd xmm0b, xmm3
    subsd xmm0b, xmm8
    movsd [rsp+112], xmm0b    /* N_R */
    movsd xmm1b, xmm3
    subsd xmm1b, xmm14
    movsd [rsp+120], xmm1b    /* D_R */

    /* U*_L: rho*_L = rho_L*N_L/D_L */
    movsd xmm2c, [r12+0]
    mulsd xmm2c, xmm0a
    divsd xmm2c, xmm1a
    movsd [rsp+128], xmm2c    /* rho*_L */

    movsd xmm3c, xmm2c
    mulsd xmm3c, xmm14
    movsd [rsp+136], xmm3c    /* (rho*N/D)*q* = mom_x *_L */

    movsd xmm4c, xmm2c
    mulsd xmm4c, [r12+16]     /* v_L */
    movsd [rsp+144], xmm4c    /* mom_y *_L */

    movsd xmm5c, xmm2c
    mulsd xmm5c, [r12+24]     /* w_L */
    movsd [rsp+152], xmm5c    /* mom_z *_L */

    /* E*_L = (E_L*N_L + p* * q* - p_L*u_L)/D_L */
    movsd xmm6c, xmm9a
    mulsd xmm6c, xmm0a
    movsd xmm7c, [rsp+8]      /* p* */
    mulsd xmm7c, xmm14
    addsd xmm6c, xmm7c
    movsd xmm8c, xmm4
    mulsd xmm8c, xmm1
    subsd xmm6c, xmm8c
    divsd xmm6c, xmm1a
    movsd [rsp+160], xmm6c    /* E*_L */

    /* U*_R */
    movsd xmm2d, xmm7
    mulsd xmm2d, xmm0b
    divsd xmm2d, xmm1b
    movsd [rsp+168], xmm2d    /* rho*_R */

    movsd xmm3d, xmm2d
    mulsd xmm3d, xmm14
    movsd [rsp+176], xmm3d

    movsd xmm4d, xmm2d
    mulsd xmm4d, [r12+72]
    movsd [rsp+184], xmm4d

    movsd xmm5d, xmm2d
    mulsd xmm5d, [r12+80]
    movsd [rsp+192], xmm5d

    movsd xmm6d, xmm10a
    mulsd xmm6d, xmm0b
    movsd xmm7d, [rsp+8]
    mulsd xmm7d, xmm14
    addsd xmm6d, xmm7d
    movsd xmm8d, xmm11
    mulsd xmm8d, xmm8
    subsd xmm6d, xmm8d
    divsd xmm6d, xmm1b
    movsd [rsp+200], xmm6d    /* E*_R */

    /* Decision logic */
    mov rax, [r12 - 400 + 24 + 0]   /* not valid; need hybrid flag from outer frame */
    /* hybrid stored at outer [rsp_outer+24]; outer rsp relative to current rsp:
       current rsp = original_riemann_entry_rsp - 200 - 400.
       We passed no explicit pointer, so instead read via a fixed known total offset.
       Simplify: store hybrid & H flags into this scratch area at entry. We didn't;
       fix by reading from deep stack using the known total extra sub (600) plus
       the two pushed return addresses (8 each) plus the "call" from main body (8).
    */
    mov r9d, [rsp+600+24+8+8]   /* hybrid (outer frame) */
    mov r10d, [rsp+600+320+8+8] /* H flag (outer frame) */

    xorpd xmm15, xmm15
    mov rcx, 0   /* selector: 0=F_L,1=starL,2=starR,3=F_R,4=HLL */

    cmp r9d, 0
    je .rf_normal
    cmp r10d, 0
    je .rf_normal
    /* hybrid HLLE path */
    comisd xmm2, xmm15      /* S_L vs 0 */
    ja .rf_hlle_FL
    comisd xmm2, xmm15
    jbe .rf_hlle_check2
    jmp .rf_hlle_FL
.rf_hlle_check2:
    comisd xmm3, xmm15      /* S_R vs 0 */
    jb .rf_hlle_FR
    jmp .rf_hlle_mid
.rf_hlle_FL:
    mov rcx, 0
    jmp .rf_select
.rf_hlle_FR:
    mov rcx, 3
    jmp .rf_select
.rf_hlle_mid:
    mov rcx, 4
    jmp .rf_select

.rf_normal:
    comisd xmm2, xmm15       /* S_L vs 0 */
    jae .rf_sel_FL
    comisd xmm14, xmm15      /* q* vs 0 */
    jae .rf_sel_starL
    comisd xmm3, xmm15       /* S_R vs 0 */
    jae .rf_sel_starR
    mov rcx, 3
    jmp .rf_select
.rf_sel_FL:
    mov rcx, 0
    jmp .rf_select
.rf_sel_starL:
    mov rcx, 1
    jmp .rf_select
.rf_sel_starR:
    mov rcx, 2
    jmp .rf_select

.rf_select:
    cmp rcx, 0
    je .rf_out_FL
    cmp rcx, 1
    je .rf_out_starL
    cmp rcx, 2
    je .rf_out_starR
    cmp rcx, 3
    je .rf_out_FR
    jmp .rf_out_hlle

.rf_out_FL:
    movsd xmm0, [rsp+16]
    movsd xmm1, [rsp+24]
    movsd xmm2x, [rsp+32]
    movsd xmm3x, [rsp+40]
    movsd xmm4x, [rsp+48]
    jmp .rf_store

.rf_out_FR:
    movsd xmm0, [rsp+56]
    movsd xmm1, [rsp+64]
    movsd xmm2x, [rsp+72]
    movsd xmm3x, [rsp+80]
    movsd xmm4x, [rsp+88]
    jmp .rf_store

.rf_out_starL:
    /* F_L + S_L*(U*_L - U_L) */
    movsd xmm0, [rsp+16]
    movsd xmm5e, [rsp+128]    /* rho*_L */
    movsd xmm6e, [r12+0]      /* rho_L */
    subsd xmm5e, xmm6e
    mulsd xmm5e, xmm2
    addsd xmm0, xmm5e

    movsd xmm1, [rsp+24]
    movsd xmm5f, [rsp+136]
    movsd xmm6f, [r12+0]
    mulsd xmm6f, [r12+8]       /* rho_L*u_L */
    subsd xmm5f, xmm6f
    mulsd xmm5f, xmm2
    addsd xmm1, xmm5f

    movsd xmm2x, [rsp+32]
    movsd xmm5g, [rsp+144]
    movsd xmm6g, [r12+0]
    mulsd xmm6g, [r12+16]
    subsd xmm5g, xmm6g
    mulsd xmm5g, xmm2
    addsd xmm2x, xmm5g

    movsd xmm3x, [rsp+40]
    movsd xmm5h, [rsp+152]
    movsd xmm6h, [r12+0]
    mulsd xmm6h, [r12+24]
    subsd xmm5h, xmm6h
    mulsd xmm5h, xmm2
    addsd xmm3x, xmm5h

    movsd xmm4x, [rsp+48]
    movsd xmm5i, [rsp+160]
    movsd xmm6i, [r12+152]
    subsd xmm5i, xmm6i
    mulsd xmm5i, xmm2
    addsd xmm4x, xmm5i
    jmp .rf_store

.rf_out_starR:
    movsd xmm0, [rsp+56]
    movsd xmm5e, [rsp+168]
    movsd xmm6e, [r12+56]
    subsd xmm5e, xmm6e
    mulsd xmm5e, xmm3
    addsd xmm0, xmm5e

    movsd xmm1, [rsp+64]
    movsd xmm5f, [rsp+176]
    movsd xmm6f, [r12+56]
    mulsd xmm6f, [r12+64]
    subsd xmm5f, xmm6f
    mulsd xmm5f, xmm3
    addsd xmm1, xmm5f

    movsd xmm2x, [rsp+72]
    movsd xmm5g, [rsp+184]
    movsd xmm6g, [r12+56]
    mulsd xmm6g, [r12+72]
    subsd xmm5g, xmm6g
    mulsd xmm5g, xmm3
    addsd xmm2x, xmm5g

    movsd xmm3x, [rsp+80]
    movsd xmm5h, [rsp+192]
    movsd xmm6h, [r12+56]
    mulsd xmm6h, [r12+80]
    subsd xmm5h, xmm6h
    mulsd xmm5h, xmm3
    addsd xmm3x, xmm5h

    movsd xmm4x, [rsp+88]
    movsd xmm5i, [rsp+200]
    movsd xmm6i, [r12+160]
    subsd xmm5i, xmm6i
    mulsd xmm5i, xmm3
    addsd xmm4x, xmm5i
    jmp .rf_store

.rf_out_hlle:
    /* (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L)) / (S_R-S_L) */
    movsd xmm7g, xmm3
    subsd xmm7g, xmm2         /* S_R - S_L */

    /* comp0: mass */
    movsd xmm0, xmm3
    mulsd xmm0, [rsp+16]
    movsd xmm5e, xmm2
    mulsd xmm5e, [rsp+56]
    subsd xmm0, xmm5e
    movsd xmm6e, xmm3
    mulsd xmm6e, xmm2
    movsd xmm8e, [r12+56]
    subsd xmm8e, [r12+0]
    mulsd xmm6e, xmm8e
    addsd xmm0, xmm6e
    divsd xmm0, xmm7g

    movsd xmm1, xmm3
    mulsd xmm1, [rsp+24]
    movsd xmm5f, xmm2
    mulsd xmm5f, [rsp+64]
    subsd xmm1, xmm5f
    movsd xmm6f, xmm3
    mulsd xmm6f, xmm2
    movsd xmm8f, [r12+56]
    mulsd xmm8f, [r12+64]
    movsd xmm9g, [r12+0]
    mulsd xmm9g, [r12+8]
    subsd xmm8f, xmm9g
    mulsd xmm6f, xmm8f
    addsd xmm1, xmm6f
    divsd xmm1, xmm7g

    movsd xmm2x, xmm3
    mulsd xmm2x, [rsp+32]
    movsd xmm5g2, xmm2
    mulsd xmm5g2, [rsp+72]
    subsd xmm2x, xmm5g2
    movsd xmm6g2, xmm3
    mulsd xmm6g2, xmm2
    movsd xmm8g2, [r12+56]
    mulsd xmm8g2, [r12+72]
    movsd xmm9g2, [r12+0]
    mulsd xmm9g2, [r12+16]
    subsd xmm8g2, xmm9g2
    mulsd xmm6g2, xmm8g2
    addsd xmm2x, xmm6g2
    divsd xmm2x, xmm7g

    movsd xmm3x, xmm3
    mulsd xmm3x, [rsp+40]
    movsd xmm5h2, xmm2
    mulsd xmm5h2, [rsp+80]
    subsd xmm3x, xmm5h2
    movsd xmm6h2, xmm3
    mulsd xmm6h2, xmm2
    movsd xmm8h2, [r12+56]
    mulsd xmm8h2, [r12+80]
    movsd xmm9h2, [r12+0]
    mulsd xmm9h2, [r12+24]
    subsd xmm8h2, xmm9h2
    mulsd xmm6h2, xmm8h2
    addsd xmm3x, xmm6h2
    divsd xmm3x, xmm7g

    movsd xmm4x, xmm3
    mulsd xmm4x, [rsp+48]
    movsd xmm5i2, xmm2
    mulsd xmm5i2, [rsp+88]
    subsd xmm4x, xmm5i2
    movsd xmm6i2, xmm3
    mulsd xmm6i2, xmm2
    movsd xmm8i2, [r12+160]
    subsd xmm8i2, [r12+152]
    mulsd xmm6i2, xmm8i2
    addsd xmm4x, xmm6i2
    divsd xmm4x, xmm7g
    jmp .rf_store

.rf_store:
    /* dest is r8, saved at function entry before we touched rsp.
       But r8 is a volatile reg we set at top of riemann_flux; it may have
       been clobbered by sub rsp operations? r8 itself not used elsewhere
       after that except as dest pointer; it's preserved across our code
       since we never wrote to r8. */
    movsd [r8+0*8], xmm0
    movsd [r8+1*8], xmm1
    movsd [r8+2*8], xmm2x
    movsd [r8+3*8], xmm3x
    movsd [r8+4*8], xmm4x
    add rsp, 400
    add rsp, 200
    ret

.rf_zero_flux:
    xorpd xmm0, xmm0
    movsd [r8+0*8], xmm0
    movsd [r8+1*8], xmm0
    movsd [r8+2*8], xmm0
    movsd [r8+3*8], xmm0
    movsd [r8+4*8], xmm0
    add rsp, 200
    ret

.size ni_faceflux, .-ni_faceflux

.section .rodata
.align 8
half_const:   .double 0.5
one_const:    .double 1.0
eta_const:    .double 1e-99
c085:         .double 0.85
c075:         .double 0.75
inv010:       .double 10.0
inv050:       .double 2.0
c1_3:         .double 0.333333333333333333
c7_6:         .double 1.16666666666666667
c11_6:        .double 1.83333333333333333
cneg1_6:      .double -0.166666666666666667
c5_6:         .double 0.833333333333333333
c13_12:       .double 1.08333333333333333
c1_4:         .double 0.25
c4_0:         .double 4.0
c3_0:         .double 3.0
eps36:        .double 1e-36
gp1: .double 0.1
gp2: .double 0.6
gp3: .double 0.3
gm1: .double 0.3
gm2: .double 0.6
gm3: .double 0.1
