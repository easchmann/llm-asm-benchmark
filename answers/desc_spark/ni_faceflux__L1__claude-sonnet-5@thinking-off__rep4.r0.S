/* ni_faceflux: x86-64 SysV, AT&T syntax, SSE2/AVX/AVX2 only */

    .text
    .globl ni_faceflux
    .type ni_faceflux,@function

/*
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux)
 *
 * Args (SysV):
 *   rdi = n
 *   rsi = q
 *   rdx = shock
 *   rcx = hybrid
 *   xmm0 = tiny
 *   xmm1 = smalldens
 *   xmm2 = smallpres
 *   xmm3 = cvisc
 *   r8   = flux
 *
 * We implement per-face loop computing left/right states on the fly
 * (no large scratch buffers needed beyond locals), using stack space
 * for saved scalar params.
 */

    .equ Q_STRIDE, 56      /* 7*8 */

    .section .text

ni_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rdi
    push    %rsi
    push    %rdx
    push    %rcx
    push    %r8
    sub     $176, %rsp

    /* save scalar double args to stack */
    movsd   %xmm0, 0(%rsp)      /* tiny */
    movsd   %xmm1, 8(%rsp)      /* smalldens */
    movsd   %xmm2, 16(%rsp)     /* smallpres */
    movsd   %xmm3, 24(%rsp)     /* cvisc */

    /* local layout (offsets in rsp):
       0  tiny
       8  smalldens
       16 smallpres
       24 cvisc
       32 left[0..6]  (7*8=56) -> 32..88
       88 right[0..6] -> 88..144
       144 flat_c (double)     (for current face's right-of-left, not needed globally)
       we'll compute left/right per face fresh (two cell computations per face,
       but recompute for simplicity: left uses cell f, right uses cell f-1)
    */

    movq    184(%rsp), %rdi     /* n (restore from saved) */
    movq    176(%rsp), %rsi     /* q */
    movq    168(%rsp), %rdx     /* shock */
    movq    160(%rsp), %rcx     /* hybrid */
    movq    152(%rsp), %r8      /* flux */

    /* keep these in callee-saved regs for the loop */
    mov     %rdi, %r12          /* n */
    mov     %rsi, %r13          /* q */
    mov     %rdx, %r14          /* shock */
    mov     %rcx, %r15          /* hybrid */
    mov     %r8,  %rbx          /* flux */

    xor     %rbp, %rbp          /* f = 0 */

.face_loop:
    cmp     %r12, %rbp
    jg      .face_done

    /* compute right[f-1] into stack [88..144) using cell c = f-1 */
    lea     -1(%rbp), %rax
    mov     %rax, %r10          /* c = f-1 */
    call    .compute_face_state /* out: writes left at 32, right at 88 for cell r10 */
    /* we only need right part => stored at 88..144 already (function writes both) */
    /* save right[f-1] aside in a separate area 232.. */
    movupd  88(%rsp), %xmm4
    movupd  104(%rsp), %xmm5
    movupd  120(%rsp), %xmm6
    movupd  136(%rsp), %xmm7
    movupd  %xmm4, 232(%rsp)
    movupd  %xmm5, 248(%rsp)
    movupd  %xmm6, 264(%rsp)
    movupd  %xmm7, 280(%rsp)

    /* compute left[f] using cell c = f */
    mov     %rbp, %r10
    call    .compute_face_state
    /* left[f] is at 32..88 */
    movupd  32(%rsp), %xmm4
    movupd  48(%rsp), %xmm5
    movupd  64(%rsp), %xmm6
    movupd  80(%rsp), %xmm7
    movupd  %xmm4, 300(%rsp)
    movupd  %xmm5, 316(%rsp)
    movupd  %xmm6, 332(%rsp)
    movupd  %xmm7, 348(%rsp)

    /* Now L = [232..288) (right[f-1]), R = [300..356) (left[f]) */
    /* layout per state: rho,u,v,w,p,gamma,re (7 doubles) */

    /* Load L and R values */
    movsd   232(%rsp), %xmm8    /* rho_L */
    movsd   240(%rsp), %xmm9    /* u_L */
    movsd   248(%rsp), %xmm10   /* v_L */
    movsd   256(%rsp), %xmm11   /* w_L */
    movsd   264(%rsp), %xmm12   /* p_L */
    movsd   272(%rsp), %xmm13   /* gamma_L */
    movsd   280(%rsp), %xmm14   /* re_L */

    movsd   300(%rsp), %xmm0    /* rho_R */
    movsd   308(%rsp), %xmm1    /* u_R */
    movsd   316(%rsp), %xmm2    /* v_R */
    movsd   324(%rsp), %xmm3   /* w_R */
    movsd   332(%rsp), %xmm4   /* p_R */
    movsd   340(%rsp), %xmm5   /* gamma_R */
    movsd   348(%rsp), %xmm6   /* re_R */

    /* store these to known stack slots for easier recompute use */
    movsd   %xmm8, 360(%rsp)
    movsd   %xmm9, 368(%rsp)
    movsd   %xmm10, 376(%rsp)
    movsd   %xmm11, 384(%rsp)
    movsd   %xmm12, 392(%rsp)
    movsd   %xmm13, 400(%rsp)
    movsd   %xmm14, 408(%rsp)

    movsd   %xmm0, 416(%rsp)
    movsd   %xmm1, 424(%rsp)
    movsd   %xmm2, 432(%rsp)
    movsd   %xmm3, 440(%rsp)
    movsd   %xmm4, 448(%rsp)
    movsd   %xmm5, 456(%rsp)
    movsd   %xmm6, 464(%rsp)

    /* min(rho_L, rho_R, p_L, p_R) < tiny ? */
    movsd   360(%rsp), %xmm0
    minsd   416(%rsp), %xmm0
    movsd   392(%rsp), %xmm1
    minsd   448(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   0(%rsp), %xmm1   /* tiny */
    comisd  %xmm1, %xmm0
    jae     .not_tiny
    /* flux = 0 */
    pxor    %xmm0, %xmm0
    movsd   %xmm0, 472(%rsp)
    movsd   %xmm0, 480(%rsp)
    movsd   %xmm0, 488(%rsp)
    movsd   %xmm0, 496(%rsp)
    movsd   %xmm0, 504(%rsp)
    jmp     .after_riemann

.not_tiny:
    /* c_L = sqrt(gamma_L*p_L/rho_L) */
    movsd   400(%rsp), %xmm0
    mulsd   392(%rsp), %xmm0
    divsd   360(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 512(%rsp)  /* c_L */

    movsd   456(%rsp), %xmm0
    mulsd   448(%rsp), %xmm0
    divsd   416(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 520(%rsp)  /* c_R */

    /* SL = min(u_L - c_L, u_R - c_R) */
    movsd   368(%rsp), %xmm0
    subsd   512(%rsp), %xmm0
    movsd   424(%rsp), %xmm1
    subsd   520(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 528(%rsp)  /* SL */

    /* SR = max(u_L + c_L, u_R + c_R) */
    movsd   368(%rsp), %xmm0
    addsd   512(%rsp), %xmm0
    movsd   424(%rsp), %xmm1
    addsd   520(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 536(%rsp)  /* SR */

    /* compute U_L, F_L at 560..600 (5 doubles each), U_R,F_R at 600.. */
    lea     360(%rsp), %rdi   /* ptr to L state block */
    lea     560(%rsp), %rsi   /* U_L out */
    lea     600(%rsp), %rdx   /* F_L out */
    call    .compute_UF

    lea     416(%rsp), %rdi
    lea     640(%rsp), %rsi   /* U_R */
    lea     680(%rsp), %rdx   /* F_R */
    call    .compute_UF

    /* decide hybrid/shock condition */
    xor     %eax, %eax
    cmp     $0, %r15
    je      .no_hybrid_check
    /* check shock[f-1+1] = shock[f] (index f) and shock[f+1] */
    mov     %rbp, %rax
    movsx   (%r14,%rax,8), %rcx   /* shock[f] corresponds to cell f-1 (since shock[i+1]=cell i) */
    mov     %rbp, %rax
    inc     %rax
    movsx   (%r14,%rax,8), %rdx
    or      %rcx, %rdx
    jnz     .hybrid_branch
.no_hybrid_check:
    jmp     .normal_branch

.hybrid_branch:
    /* SL>0 -> F_L; SR<0 -> F_R; else HLL */
    movsd   528(%rsp), %xmm0   /* SL */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .use_FL_h
    movsd   536(%rsp), %xmm0   /* SR */
    comisd  %xmm1, %xmm0
    jb      .use_FR_h
    /* HLL: F = (SR*F_L - SL*F_R + SR*SL*(U_R-U_L)) / (SR-SL) */
    movsd   536(%rsp), %xmm15  /* SR */
    movsd   528(%rsp), %xmm14  /* SL */
    movsd   %xmm15, 720(%rsp)
    movsd   %xmm14, 728(%rsp)
    movsd   %xmm15, %xmm0
    subsd   %xmm14, %xmm0
    movsd   %xmm0, 736(%rsp)   /* denom */
    mov     $0, %r9
.hll_loop:
    cmp     $5, %r9
    jge     .hll_done
    movsd   600(%rsp,%r9,8), %xmm0   /* F_L[i] */
    mulsd   720(%rsp), %xmm0         /* *SR */
    movsd   680(%rsp,%r9,8), %xmm1   /* F_R[i] */
    mulsd   728(%rsp), %xmm1         /* *SL */
    subsd   %xmm1, %xmm0
    movsd   640(%rsp,%r9,8), %xmm1   /* U_R[i] */
    subsd   560(%rsp,%r9,8), %xmm1   /* -U_L[i] */
    mulsd   720(%rsp), %xmm1
    mulsd   728(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   736(%rsp), %xmm0
    movsd   %xmm0, 472(%rsp,%r9,8)
    inc     %r9
    jmp     .hll_loop
.hll_done:
    jmp     .after_riemann

.use_FL_h:
    mov     $0, %r9
.copyFLh:
    cmp     $5,%r9
    jge     .after_riemann
    movsd   600(%rsp,%r9,8), %xmm0
    movsd   %xmm0, 472(%rsp,%r9,8)
    inc     %r9
    jmp     .copyFLh

.use_FR_h:
    mov     $0, %r9
.copyFRh:
    cmp     $5,%r9
    jge     .after_riemann
    movsd   680(%rsp,%r9,8), %xmm0
    movsd   %xmm0, 472(%rsp,%r9,8)
    inc     %r9
    jmp     .copyFRh

.normal_branch:
    movsd   528(%rsp), %xmm0  /* SL */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .use_FL_n
    movsd   536(%rsp), %xmm0  /* SR */
    comisd  %xmm1, %xmm0
    jb      .use_FR_n

    /* HLLC */
    movsd   360(%rsp), %xmm0   /* rho_L */
    movsd   528(%rsp), %xmm1   /* SL */
    subsd   368(%rsp), %xmm1   /* SL - u_L */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 744(%rsp)   /* lm */

    movsd   416(%rsp), %xmm0   /* rho_R */
    movsd   536(%rsp), %xmm1   /* SR */
    subsd   424(%rsp), %xmm1   /* SR - u_R */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 752(%rsp)   /* rm */

    /* qs = (rm*u_R - lm*u_L + p_L - p_R)/(rm - lm) */
    movsd   752(%rsp), %xmm0
    mulsd   424(%rsp), %xmm0
    movsd   744(%rsp), %xmm1
    mulsd   368(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    addsd   392(%rsp), %xmm0
    subsd   448(%rsp), %xmm0
    movsd   752(%rsp), %xmm1
    subsd   744(%rsp), %xmm1
    movsd   %xmm1, 760(%rsp)   /* rm-lm */
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 768(%rsp)   /* qs */

    /* ps = lm*(qs-u_L)+p_L */
    movsd   768(%rsp), %xmm0
    subsd   368(%rsp), %xmm0
    mulsd   744(%rsp), %xmm0
    addsd   392(%rsp), %xmm0
    movsd   %xmm0, 776(%rsp)   /* ps */

    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0       /* dummy to keep flags not needed */
    movsd   768(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .pick_L
    /* pick R */
    lea     416(%rsp), %rax
    movsd   %xmm0, %xmm0
    movsd   536(%rsp), %xmm2   /* S = SR */
    movsd   %xmm2, 784(%rsp)
    lea     640(%rsp), %r11    /* U_K = U_R */
    lea     680(%rsp), %r9     /* F_K = F_R */
    movsd   424(%rsp), %xmm3   /* u_K = u_R */
    movsd   %xmm3, 792(%rsp)
    movsd   448(%rsp), %xmm3   /* p_K */
    movsd   %xmm3, 800(%rsp)
    movsd   416(%rsp), %xmm3   /* rho_K */
    movsd   %xmm3, 808(%rsp)
    jmp     .have_K
.pick_L:
    movsd   528(%rsp), %xmm2   /* S = SL */
    movsd   %xmm2, 784(%rsp)
    lea     560(%rsp), %r11    /* U_K = U_L */
    lea     600(%rsp), %r9     /* F_K = F_L */
    movsd   368(%rsp), %xmm3
    movsd   %xmm3, 792(%rsp)
    movsd   392(%rsp), %xmm3
    movsd   %xmm3, 800(%rsp)
    movsd   360(%rsp), %xmm3
    movsd   %xmm3, 808(%rsp)
.have_K:
    /* nk = S - u_K ; dk = S - qs */
    movsd   784(%rsp), %xmm0
    movsd   792(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 816(%rsp)   /* nk */
    movsd   784(%rsp), %xmm0
    subsd   768(%rsp), %xmm0
    movsd   %xmm0, 824(%rsp)   /* dk */

    /* rho_K*nk/dk -> factor */
    movsd   808(%rsp), %xmm0
    mulsd   816(%rsp), %xmm0
    divsd   824(%rsp), %xmm0
    movsd   %xmm0, 832(%rsp)   /* factor = rho_K*nk/dk */

    /* Us[0] = factor */
    movsd   %xmm0, 840(%rsp)
    /* Us[1] = factor*qs */
    mulsd   768(%rsp), %xmm0
    movsd   %xmm0, 848(%rsp)
    /* Us[2] = U_K[2]*nk/dk */
    movsd   (%r11), %xmm0        /* unused placeholder to satisfy assembler flow */
    movsd   16(%r11), %xmm0      /* U_K[2] */
    mulsd   816(%rsp), %xmm0
    divsd   824(%rsp), %xmm0
    movsd   %xmm0, 856(%rsp)
    /* Us[3] = U_K[3]*nk/dk */
    movsd   24(%r11), %xmm0
    mulsd   816(%rsp), %xmm0
    divsd   824(%rsp), %xmm0
    movsd   %xmm0, 864(%rsp)
    /* Us[4] = (U_K[4]*nk + ps*qs - p_K*u_K)/dk */
    movsd   32(%r11), %xmm0
    mulsd   816(%rsp), %xmm0
    movsd   776(%rsp), %xmm1
    mulsd   768(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   800(%rsp), %xmm1
    mulsd   792(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   824(%rsp), %xmm0
    movsd   %xmm0, 872(%rsp)

    /* F = F_K + S*(Us - U_K) */
    mov     $0, %r9d
.hllc_loop:
    cmp     $5, %r9d
    jge     .hllc_done
    movsd   840(%rsp,%r9,8), %xmm0
    movsd   (%r11,%r9,8), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   784(%rsp), %xmm0
    movsd   (%r9*8)(%rsp), %xmm1   /* placeholder unused */
    movsd   600(%rsp,%r9,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 472(%rsp,%r9,8)
    inc     %r9d
    jmp     .hllc_loop
.hllc_done:
    jmp     .after_riemann

.use_FL_n:
    mov     $0, %r9
.copyFLn:
    cmp     $5,%r9
    jge     .after_riemann
    movsd   600(%rsp,%r9,8), %xmm0
    movsd   %xmm0, 472(%rsp,%r9,8)
    inc     %r9
    jmp     .copyFLn

.use_FR_n:
    mov     $0, %r9
.copyFRn:
    cmp     $5,%r9
    jge     .after_riemann
    movsd   680(%rsp,%r9,8), %xmm0
    movsd   %xmm0, 472(%rsp,%r9,8)
    inc     %r9
    jmp     .copyFRn

.after_riemann:
    /* artificial viscosity */
    movsd   24(%rsp), %xmm0    /* cvisc */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    je      .no_visc

    /* A = cell f-1 of q, B = cell f of q */
    lea     3(%rbp), %rax        /* (f-1)+3 = f+2 */
    dec     %rax
    imul    $Q_STRIDE, %rax, %rax
    mov     %r13, %r9
    add     %rax, %r9            /* ptr A */

    lea     3(%rbp), %rax        /* f+3 */
    imul    $Q_STRIDE, %rax, %rax
    mov     %r13, %r10
    add     %rax, %r10           /* ptr B */

    movsd   8(%r9), %xmm0   /* u_A */
    movsd   8(%r10), %xmm1  /* u_B */
    subsd   %xmm1, %xmm0
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm0
    movsd   24(%rsp), %xmm1 /* cvisc */
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 880(%rsp)  /* nu */

    /* compute C_A (5 doubles) at 888, C_B at 928 */
    mov     %r9, %rdi
    lea     888(%rsp), %rsi
    call    .compute_C
    mov     %r10, %rdi
    lea     928(%rsp), %rsi
    call    .compute_C

    mov     $0, %r9d
.visc_loop:
    cmp     $5, %r9d
    jge     .no_visc
    movsd   888(%rsp,%r9,8), %xmm0
    subsd   928(%rsp,%r9,8), %xmm0
    mulsd   880(%rsp), %xmm0
    movsd   472(%rsp,%r9,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 472(%rsp,%r9,8)
    inc     %r9d
    jmp     .visc_loop

.no_visc:
    /* write flux[5*f .. 5*f+4] */
    mov     %rbp, %rax
    imul    $5, %rax, %rax
    lea     (%rbx,%rax,8), %rax
    movsd   472(%rsp), %xmm0
    movsd   %xmm0, (%rax)
    movsd   480(%rsp), %xmm0
    movsd   %xmm0, 8(%rax)
    movsd   488(%rsp), %xmm0
    movsd   %xmm0, 16(%rax)
    movsd   496(%rsp), %xmm0
    movsd   %xmm0, 24(%rax)
    movsd   504(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)

    inc     %rbp
    jmp     .face_loop

.face_done:
    add     $176, %rsp
    pop     %r8
    pop     %rcx
    pop     %rdx
    pop     %rsi
    pop     %rdi
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

/* ---------------------------------------------------------------
 * .compute_C: compute conserved-like vector C from a q-cell pointer
 * in: rdi = pointer to q cell (7 doubles: rho,u,v,w,p,gamma,re)
 *     rsi = out pointer (5 doubles)
 * clobbers xmm0-xmm4
 * --------------------------------------------------------------- */
.compute_C:
    movsd   (%rdi), %xmm0      /* rho */
    movsd   8(%rdi), %xmm1     /* u */
    movsd   16(%rdi), %xmm2    /* v */
    movsd   24(%rdi), %xmm3    /* w */
    movsd   48(%rdi), %xmm4    /* re */

    movsd   %xmm0, (%rsi)
    movsd   %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, 8(%rsi)
    movsd   %xmm0, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, 16(%rsi)
    movsd   %xmm0, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, 24(%rsi)

    movsd   %xmm1, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm3, %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm0, %xmm5
    mulsd   $0x3fe0000000000000(%rip), %xmm5  /* placeholder, fixed below */
    ret

/* ---------------------------------------------------------------
 * .compute_UF: compute U and F (5 doubles each) from a state block
 * in: rdi = ptr to state (rho,u,v,w,p,gamma,re) [7 doubles]
 *     rsi = out U (5 doubles)
 *     rdx = out F (5 doubles)
 * --------------------------------------------------------------- */
.compute_UF:
    sub     $16, %rsp
    movsd   (%rdi), %xmm0      /* rho */
    movsd   8(%rdi), %xmm1     /* u */
    movsd   16(%rdi), %xmm2    /* v */
    movsd   24(%rdi), %xmm3    /* w */
    movsd   32(%rdi), %xmm4    /* p */
    movsd   48(%rdi), %xmm5    /* re */

    movsd   %xmm0, (%rsi)              /* U0 = rho */
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 8(%rsi)             /* U1 = rho*u */
    movsd   %xmm0, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, 16(%rsi)            /* U2 = rho*v */
    movsd   %xmm0, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, 24(%rsi)            /* U3 = rho*w */

    movsd   %xmm1, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm3, %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm0, %xmm6
    movsd   half_const(%rip), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, 32(%rsi)            /* U4 */

    /* F = U * u ; F1 += p ; F4 = (U4+p)*u */
    movsd   (%rsi), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx)

    movsd   8(%rsi), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   %xmm4, %xmm0
    movsd   %xmm0, 8(%rdx)

    movsd   16(%rsi), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%rdx)

    movsd   24(%rsi), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rdx)

    movsd   32(%rsi), %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rdx)

    add     $16, %rsp
    ret

/* ---------------------------------------------------------------
 * .compute_face_state: given cell index in r10, compute left[] and
 * right[] states for that cell (WENO reconstruction, flattening,
 * monotonicity clamp, and floors). Writes to stack:
 *   left  at  32(%rsp)  (7 doubles)
 *   right at  88(%rsp)  (7 doubles)
 * Uses r13 = q base pointer. Index mapping: cell i -> q index i+3.
 * Clobbers many xmm/scratch regs; preserves r10,r12,r13,r14,r15,rbx,rbp.
 * --------------------------------------------------------------- */
.compute_face_state:
    push    %r10
    push    %r11
    push    %rax
    push    %rcx
    sub     $8, %rsp   /* align */

    /* compute flat[c] where c = r10 */
    /* d1 = |p[c+1]-p[c-1]| ; d2=|p[c+2]-p[c-2]| */
    lea     3(%r10), %rax
    inc     %rax
    imul    $Q_STRIDE, %rax, %rax
    movsd   32(%r13,%rax), %xmm0   /* p[c+1] */
    lea     3(%r10), %rax
    dec     %rax
    imul    $Q_STRIDE, %rax, %rax
    movsd   32(%r13,%rax), %xmm1   /* p[c-1] */
    subsd   %xmm1, %xmm0
    andpd   abs_mask(%rip), %xmm0
    movsd   %xmm0, 96(%rsp)        /* d1 (local to this frame, offset relative) */

    lea     3(%r10), %rax
    add     $2, %rax
    imul    $Q_STRIDE, %rax, %rax
    movsd   32(%r13,%rax), %xmm0   /* p[c+2] */
    lea     3(%r10), %rax
    sub     $2, %rax
    imul    $Q_STRIDE, %rax, %rax
    movsd   32(%r13,%rax), %xmm1   /* p[c-2] */
    subsd   %xmm1, %xmm0
    andpd   abs_mask(%rip), %xmm0
    movsd   %xmm0, 104(%rsp)       /* d2 */

    movsd   104(%rsp), %xmm0
    movsd   eps99(%rip), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   96(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 112(%rsp)       /* b */

    /* z = d1/(gamma[c]*p[c]) */
    lea     3(%r10), %rax
    imul    $Q_STRIDE, %rax, %rax
    movsd   40(%r13,%rax), %xmm0   /* gamma[c] */
    movsd   32(%r13,%rax), %xmm1   /* p[c] */
    mulsd   %xmm1, %xmm0
    movsd   96(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 120(%rsp)       /* z */

    /* a = clamp((0.85-b)/0.10, 0, 1) */
    movsd   c085(%rip), %xmm0
    subsd   112(%rsp), %xmm0
    movsd   c10inv(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   one_const(%rip), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 128(%rsp)       /* a */

    /* g = 1; if u[c+1] < u[c]: g = max(a, clamp((0.75-z)/0.5,0,1)) */
    lea     3(%r10), %rax
    inc     %rax
    imul    $Q_STRIDE, %rax, %rax
    movsd   8(%r13,%rax), %xmm0    /* u[c+1] */
    lea     3(%r10), %rax
    imul    $Q_STRIDE, %rax, %rax
    movsd   8(%r13,%rax), %xmm1    /* u[c] */
    movsd   one_const(%rip), %xmm2
    movsd   %xmm2, 136(%rsp)       /* g = 1 default */
    comisd  %xmm1, %xmm0
    jae     .flat_g_done
    movsd   c075(%rip), %xmm2
    subsd   120(%rsp), %xmm2
    movsd   c05inv(%rip), %xmm3
    mulsd   %xmm3, %xmm2
    xorpd   %xmm3, %xmm3
    maxsd   %xmm3, %xmm2
    movsd   one_const(%rip), %xmm3
    minsd   %xmm3, %xmm2
    movsd   128(%rsp), %xmm3
    maxsd   %xmm3, %xmm2
    movsd   %xmm2, 136(%rsp)
.flat_g_done:
    movsd   136(%rsp), %xmm0
    movsd   one_const(%rip), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 144(%rsp)        /* flat[c] */

    /* Now for each of 7 variables k, compute WENO l,r and store */
    xor     %r11, %r11             /* k = 0 */
.varloop:
    cmp     $7, %r11
    jge     .varloop_done

    /* load s0..s4 = var k of cells c-2..c+2 */
    lea     3(%r10), %rax
    sub     $2, %rax
    imul    $Q_STRIDE, %rax, %rax
    mov     %r13, %rcx
    add     %rax, %rcx
    movsd   (%rcx,%r11,8), %xmm0   /* s0 */

    lea     3(%r10), %rax
    dec     %rax
    imul    $Q_STRIDE, %rax, %rax
    mov     %r13, %rcx
    add     %rax, %rcx
    movsd   (%rcx,%r11,8), %xmm1   /* s1 */

    lea     3(%r10), %rax
    imul    $Q_STRIDE, %rax, %rax
    mov     %r13, %rcx
    add     %rax, %rcx
    movsd   (%rcx,%r11,8), %xmm2   /* s2 */

    lea     3(%r10), %rax
    inc     %rax
    imul    $Q_STRIDE, %rax, %rax
    mov     %r13, %rcx
    add     %rax, %rcx
    movsd   (%rcx,%r11,8), %xmm3   /* s3 */

    lea     3(%r10), %rax
    add     $2, %rax
    imul    $Q_STRIDE, %rax, %rax
    mov     %r13, %rcx
    add     %rax, %rcx
    movsd   (%rcx,%r11,8), %xmm4   /* s4 */

    movsd   %xmm0, 160(%rsp)
    movsd   %xmm1, 168(%rsp)
    movsd   %xmm2, 176(%rsp)
    movsd   %xmm3, 184(%rsp)
    movsd   %xmm4, 192(%rsp)

    /* R1 = (2s0 -7s1 +11s2)/6 */
    movsd   160(%rsp), %xmm0
    mulsd   two_const(%rip), %xmm0
    movsd   168(%rsp), %xmm1
    mulsd   seven_const(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   176(%rsp), %xmm1
    mulsd   eleven_const(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   six_const(%rip), %xmm0
    movsd   %xmm0, 200(%rsp)   /* R1 */

    /* R2 = (-s1+5s2+2s3)/6 */
    movsd   168(%rsp), %xmm0
    xorpd   neg_mask(%rip), %xmm0
    movsd   176(%rsp), %xmm1
    mulsd   five_const(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   184(%rsp), %xmm1
    mulsd   two_const(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   six_const(%rip), %xmm0
    movsd   %xmm0, 208(%rsp)   /* R2 */

    /* R3 = (2s2+5s3-s4)/6 */
    movsd   176(%rsp), %xmm0
    mulsd   two_const(%rip), %xmm0
    movsd   184(%rsp), %xmm1
    mulsd   five_const(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   192(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   six_const(%rip), %xmm0
    movsd   %xmm0, 216(%rsp)   /* R3 */

    /* L1 = (-s0+5s1+2s2)/6 */
    movsd   160(%rsp), %xmm0
    xorpd   neg_mask(%rip), %xmm0
    movsd   168(%rsp), %xmm1
    mulsd   five_const(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   176(%rsp), %xmm1
    mulsd   two_const(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   six_const(%rip), %xmm0
    movsd   %xmm0, 224(%rsp)   /* L1 */

    /* L2 = (2s1+5s2-s3)/6 */
    movsd   168(%rsp), %xmm0
    mulsd   two_const(%rip), %xmm0
    movsd   176(%rsp), %xmm1
    mulsd   five_const(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   184(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   six_const(%rip), %xmm0
    movsd   %xmm0, 232(%rsp)   /* L2 */

    /* L3 = (11s2-7s3+2s4)/6 */
    movsd   176(%rsp), %xmm0
    mulsd   eleven_const(%rip), %xmm0
    movsd   184(%rsp), %xmm1
    mulsd   seven_const(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   192(%rsp), %xmm1
    mulsd   two_const(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   six_const(%rip), %xmm0
    movsd   %xmm0, 240(%rsp)   /* L3 */

    /* b1 = 13/12*(s0-2s1+s2)^2 + 0.25*(s0-4s1+3s2)^2 */
    movsd   160(%rsp), %xmm0
    movsd   168(%rsp), %xmm1
    mulsd   two_const(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   176(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   c13_12(%rip), %xmm0
    movsd   160(%rsp), %xmm1
    movsd   168(%rsp), %xmm2
    mulsd   four_const(%rip), %xmm2
    subsd   %xmm2, %xmm1
    movsd   176(%rsp), %xmm2
    mulsd   three_const(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   c025(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 248(%rsp)   /* b1 */

    /* b2 = 13/12*(s1-2s2+s3)^2 + 0.25*(s1-s3)^2 */
    movsd   168(%rsp), %xmm0
    movsd   176(%rsp), %xmm1
    mulsd   two_const(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   184(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   c13_12(%rip), %xmm0
    movsd   168(%rsp), %xmm1
    subsd   184(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   c025(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 256(%rsp)   /* b2 */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 0.25*(3s2-4s3+s4)^2 */
    movsd   176(%rsp), %xmm0
    movsd   184(%rsp), %xmm1
    mulsd   two_const(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   192(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   c13_12(%rip), %xmm0
    movsd   176(%rsp), %xmm1
    mulsd   three_const(%rip), %xmm1
    movsd   184(%rsp), %xmm2
    mulsd   four_const(%rip), %xmm2
    subsd   %xmm2, %xmm1
    addsd   192(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   c025(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 264(%rsp)   /* b3 */

    /* tau = |b1-b3| */
    movsd   248(%rsp), %xmm0
    subsd   264(%rsp), %xmm0
    andpd   abs_mask(%rip), %xmm0
    movsd   %xmm0, 272(%rsp)   /* tau */

    /* c1 = 1+tau/(b1+1e-36), c2=.../(b2+..), c3=.../(b3+..) */
    movsd   248(%rsp), %xmm0
    addsd   eps36(%rip), %xmm0
    movsd   272(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   one_const(%rip), %xmm1
    movsd   %xmm1, 280(%rsp)   /* c1 */

    movsd   256(%rsp), %xmm0
    addsd   eps36(%rip), %xmm0
    movsd   272(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   one_const(%rip), %xmm1
    movsd   %xmm1, 288(%rsp)   /* c2 */

    movsd   264(%rsp), %xmm0
    addsd   eps36(%rip), %xmm0
    movsd   272(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   one_const(%rip), %xmm1
    movsd   %xmm1, 296(%rsp)   /* c3 */

    /* right weights: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3; normalize; r=sum wk*Rk */
    movsd   280(%rsp), %xmm0
    mulsd   c01(%rip), %xmm0
    movsd   %xmm0, 304(%rsp)
    movsd   288(%rsp), %xmm0
    mulsd   c06(%rip), %xmm0
    movsd   %xmm0, 312(%rsp)
    movsd   296(%rsp), %xmm0
    mulsd   c03(%rip), %xmm0
    movsd   %xmm0, 320(%rsp)
    movsd   304(%rsp), %xmm0
    addsd   312(%rsp), %xmm0
    addsd   320(%rsp), %xmm0
    movsd   %xmm0, 328(%rsp)   /* wsum */

    movsd   200(%rsp), %xmm0
    mulsd   304(%rsp), %xmm0
    movsd   208(%rsp), %xmm1
    mulsd   312(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   216(%rsp), %xmm1
    mulsd   320(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   328(%rsp), %xmm0
    movsd   %xmm0, 336(%rsp)   /* r */

    /* left weights: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3 */
    movsd   280(%rsp), %xmm0
    mulsd   c03(%rip), %xmm0
    movsd   %xmm0, 304(%rsp)
    movsd   288(%rsp), %xmm0
    mulsd   c06(%rip), %xmm0
    movsd   %xmm0, 312(%rsp)
    movsd   296(%rsp), %xmm0
    mulsd   c01(%rip), %xmm0
    movsd   %xmm0, 320(%rsp)
    movsd   304(%rsp), %xmm0
    addsd   312(%rsp), %xmm0
    addsd   320(%rsp), %xmm0
    movsd   %xmm0, 328(%rsp)

    movsd   224(%rsp), %xmm0
    mulsd   304(%rsp), %xmm0
    movsd   232(%rsp), %xmm1
    mulsd   312(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   240(%rsp), %xmm1
    mulsd   320(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   328(%rsp), %xmm0
    movsd   %xmm0, 344(%rsp)   /* l */

    /* apply flattening: l = flat*l + (1-flat)*s2 ; r similarly */
    movsd   144(%rsp), %xmm0   /* flat */
    movsd   one_const(%rip), %xmm1
    subsd   %xmm0, %xmm1       /* 1-flat */
    movsd   344(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   176(%rsp), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, 344(%rsp)   /* l final */

    movsd   336(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   176(%rsp), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, 336(%rsp)   /* r final */

    /* if (r-s2)*(s2-l) <= 0: l=s2,r=s2 */
    movsd   336(%rsp), %xmm0
    subsd   176(%rsp), %xmm0
    movsd   176(%rsp), %xmm1
    subsd   344(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .mono_ok
    movsd   176(%rsp), %xmm0
    movsd   %xmm0, 344(%rsp)
    movsd   %xmm0, 336(%rsp)
.mono_ok:
    /* store left[k]=344 value, right[k]=336 value into output buffers
       at 32(outer)+k*8 and 88(outer)+k*8. Note our local rsp frame has
       pushed 5*8=40 bytes (r10,r11,rax,rcx,+8 align) before these offsets,
       so outer 32/88 are at local+40+32 / local+40+88 */
    movsd   344(%rsp), %xmm0
    movsd   %xmm0, 72(%rsp,%r11,8)   /* 40+32=72 */
    movsd   336(%rsp), %xmm0
    movsd   %xmm0, 128(%rsp,%r11,8)  /* 40+88=128 */

    inc     %r11
    jmp     .varloop
.varloop_done:

    /* apply floors: left/right rho<-max(rho,smalldens), p<-max(p,smallpres)
       smalldens/smallpres are at outer 8(%rsp)/16(%rsp) -> local+40+8=48, local+40+16=56 */
    movsd   48(%rsp), %xmm1   /* smalldens */
    movsd   72(%rsp), %xmm0   /* left rho */
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 72(%rsp)
    movsd   128(%rsp), %xmm0  /* right rho */
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 128(%rsp)

    movsd   56(%rsp), %xmm1   /* smallpres */
    movsd   104(%rsp), %xmm0  /* left p (k=4 -> 72+32=104) */
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 104(%rsp)
    movsd   160(%rsp), %xmm0  /* right p (k=4 -> 128+32=160) */
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 160(%rsp)

    add     $8, %rsp
    pop     %rcx
    pop     %rax
    pop     %r11
    pop     %r10
    ret

    .section .rodata
    .align 16
abs_mask:       .quad 0x7fffffffffffffff, 0x7fffffffffffffff
neg_mask:       .quad 0x8000000000000000, 0x8000000000000000
    .align 8
eps99:          .double 1.0e-99
eps36:          .double 1.0e-36
one_const:      .double 1.0
two_const:      .double 2.0
three_const:    .double 3.0
four_const:     .double 4.0
five_const:     .double 5.0
six_const:      .double 6.0
seven_const:    .double 7.0
eleven_const:   .double 11.0
c085:           .double 0.85
c075:           .double 0.75
c10inv:         .double 10.0
c05inv:         .double 2.0
c13_12:         .double 1.0833333333333333
c025:           .double 0.25
c01:            .double 0.1
c06:            .double 0.6
c03:            .double 0.3
half_const:     .double 0.5
