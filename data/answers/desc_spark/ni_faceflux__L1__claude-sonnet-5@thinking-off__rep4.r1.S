/* ni_faceflux: x86-64 SysV, AT&T syntax, SSE2/AVX/AVX2 only */

    .text
    .globl ni_faceflux
    .type ni_faceflux,@function

/*
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux)
 */

    .equ Q_STRIDE, 56      /* 7*8 */

ni_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp        /* keep 16-byte alignment: 6 pushes(48)+8=56+8(ret)=... adjust below */

    /* save integer/pointer args in callee-saved regs */
    mov     %rdi, %r12      /* n */
    mov     %rsi, %r13      /* q */
    mov     %rdx, %r14      /* shock */
    mov     %rcx, %r15      /* hybrid */
    mov     %r8,  %rbx      /* flux */

    /* allocate scratch space on stack for doubles */
    sub     $1024, %rsp

    /* save fp scalar args */
    movsd   %xmm0, 0(%rsp)      /* tiny */
    movsd   %xmm1, 8(%rsp)      /* smalldens */
    movsd   %xmm2, 16(%rsp)     /* smallpres */
    movsd   %xmm3, 24(%rsp)     /* cvisc */

    /*
     Stack layout (from rsp):
       0   tiny
       8   smalldens
       16  smallpres
       24  cvisc
       32  right[f-1] (7 doubles)   -> 32..88
       88  left[f]    (7 doubles)   -> 88..144
       144 L state copy (7 doubles) -> 144..200
       200 R state copy (7 doubles) -> 200..256
       256 U_L (5) -> 256..296
       296 F_L (5) -> 296..336
       336 U_R (5) -> 336..376
       376 F_R (5) -> 376..416
       416 SL,SR,c_L,c_R etc (scratch) -> 416..480
       480 F result (5 doubles) -> 480..520
       520 misc hllc scratch -> 520..600
       600 C_A (5) -> 600..640
       640 C_B (5) -> 640..680
       680 nu -> 680..688
       688 reserved for compute_face_state internal scratch -> 688..  (needs ~360 bytes)
       we give it 688..1024 (336 bytes) -- enough
    */

    xor     %rbp, %rbp          /* f = 0 */

.face_loop:
    cmp     %r12, %rbp
    jg      .face_done

    /* compute right[f-1] into stack [32..88) using cell c = f-1 */
    lea     -1(%rbp), %r10
    lea     32(%rsp), %rdi       /* left out (unused result area, reuse 688 scratch) */
    /* we need a temp left buffer; use 520 area for scratch left of this call */
    lea     520(%rsp), %rdi      /* left_out (discarded) */
    lea     32(%rsp), %rsi       /* right_out */
    call    compute_face_state

    /* compute left[f] into stack [88..144) using cell c = f */
    mov     %rbp, %r10
    lea     88(%rsp), %rdi       /* left_out */
    lea     520(%rsp), %rsi      /* right_out (discarded) */
    call    compute_face_state

    /* L = right[f-1] at 32..88, R = left[f] at 88..144 */
    /* copy into L state copy (144) and R state copy (200) */
    movupd  32(%rsp), %xmm0
    movupd  %xmm0, 144(%rsp)
    movupd  48(%rsp), %xmm0
    movupd  %xmm0, 160(%rsp)
    movupd  64(%rsp), %xmm0
    movupd  %xmm0, 176(%rsp)
    movsd   80(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)

    movupd  88(%rsp), %xmm0
    movupd  %xmm0, 200(%rsp)
    movupd  104(%rsp), %xmm0
    movupd  %xmm0, 216(%rsp)
    movupd  120(%rsp), %xmm0
    movupd  %xmm0, 232(%rsp)
    movsd   136(%rsp), %xmm0
    movsd   %xmm0, 248(%rsp)

    /* min(rho_L, rho_R, p_L, p_R) < tiny ? */
    movsd   144(%rsp), %xmm0   /* rho_L */
    minsd   200(%rsp), %xmm0   /* rho_R */
    movsd   176(%rsp), %xmm1   /* p_L */
    minsd   232(%rsp), %xmm1   /* p_R */
    minsd   %xmm1, %xmm0
    movsd   0(%rsp), %xmm1     /* tiny */
    comisd  %xmm1, %xmm0
    jae     .not_tiny

    pxor    %xmm0, %xmm0
    movsd   %xmm0, 480(%rsp)
    movsd   %xmm0, 488(%rsp)
    movsd   %xmm0, 496(%rsp)
    movsd   %xmm0, 504(%rsp)
    movsd   %xmm0, 512(%rsp)
    jmp     .after_riemann

.not_tiny:
    /* c_L = sqrt(gamma_L*p_L/rho_L) */
    movsd   184(%rsp), %xmm0   /* gamma_L */
    mulsd   176(%rsp), %xmm0   /* *p_L */
    divsd   144(%rsp), %xmm0   /* /rho_L */
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 416(%rsp)   /* c_L */

    movsd   240(%rsp), %xmm0   /* gamma_R */
    mulsd   232(%rsp), %xmm0   /* *p_R */
    divsd   200(%rsp), %xmm0   /* /rho_R */
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 424(%rsp)   /* c_R */

    /* SL = min(u_L - c_L, u_R - c_R) */
    movsd   152(%rsp), %xmm0   /* u_L */
    subsd   416(%rsp), %xmm0
    movsd   208(%rsp), %xmm1   /* u_R */
    subsd   424(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 432(%rsp)   /* SL */

    /* SR = max(u_L+c_L, u_R+c_R) */
    movsd   152(%rsp), %xmm0
    addsd   416(%rsp), %xmm0
    movsd   208(%rsp), %xmm1
    addsd   424(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 440(%rsp)   /* SR */

    lea     144(%rsp), %rdi
    lea     256(%rsp), %rsi    /* U_L */
    lea     296(%rsp), %rdx    /* F_L */
    call    compute_UF

    lea     200(%rsp), %rdi
    lea     336(%rsp), %rsi    /* U_R */
    lea     376(%rsp), %rdx    /* F_R */
    call    compute_UF

    /* hybrid/shock check */
    cmp     $0, %r15
    je      .normal_branch
    mov     %rbp, %rax
    movsx   (%r14,%rax,8), %rcx     /* shock[f]   -> cell f-1 */
    lea     1(%rbp), %rax
    movsx   (%r14,%rax,8), %rdx     /* shock[f+1] -> cell f */
    or      %rcx, %rdx
    jnz     .hybrid_branch
    jmp     .normal_branch

.hybrid_branch:
    movsd   432(%rsp), %xmm0   /* SL */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .use_FL_h
    movsd   440(%rsp), %xmm0   /* SR */
    comisd  %xmm1, %xmm0
    jb      .use_FR_h

    /* HLL */
    movsd   440(%rsp), %xmm0
    movsd   %xmm0, 520(%rsp)   /* SR */
    movsd   432(%rsp), %xmm0
    movsd   %xmm0, 528(%rsp)   /* SL */
    movsd   520(%rsp), %xmm0
    subsd   528(%rsp), %xmm0
    movsd   %xmm0, 536(%rsp)   /* denom */

    xor     %r9, %r9
.hll_loop:
    cmp     $5, %r9
    jge     .after_riemann
    movsd   296(%rsp,%r9,8), %xmm0   /* F_L[i] */
    mulsd   520(%rsp), %xmm0
    movsd   376(%rsp,%r9,8), %xmm1   /* F_R[i] */
    mulsd   528(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   336(%rsp,%r9,8), %xmm1   /* U_R[i] */
    subsd   256(%rsp,%r9,8), %xmm1   /* U_L[i] */
    mulsd   520(%rsp), %xmm1
    mulsd   528(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   536(%rsp), %xmm0
    movsd   %xmm0, 480(%rsp,%r9,8)
    inc     %r9
    jmp     .hll_loop

.use_FL_h:
    xor     %r9, %r9
.copyFLh:
    cmp     $5, %r9
    jge     .after_riemann
    movsd   296(%rsp,%r9,8), %xmm0
    movsd   %xmm0, 480(%rsp,%r9,8)
    inc     %r9
    jmp     .copyFLh

.use_FR_h:
    xor     %r9, %r9
.copyFRh:
    cmp     $5, %r9
    jge     .after_riemann
    movsd   376(%rsp,%r9,8), %xmm0
    movsd   %xmm0, 480(%rsp,%r9,8)
    inc     %r9
    jmp     .copyFRh

.normal_branch:
    movsd   432(%rsp), %xmm0  /* SL */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .use_FL_n
    movsd   440(%rsp), %xmm0  /* SR */
    comisd  %xmm1, %xmm0
    jb      .use_FR_n

    /* HLLC */
    movsd   144(%rsp), %xmm0   /* rho_L */
    movsd   432(%rsp), %xmm1   /* SL */
    subsd   152(%rsp), %xmm1   /* SL-u_L */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 520(%rsp)   /* lm */

    movsd   200(%rsp), %xmm0   /* rho_R */
    movsd   440(%rsp), %xmm1   /* SR */
    subsd   208(%rsp), %xmm1   /* SR-u_R */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 528(%rsp)   /* rm */

    movsd   528(%rsp), %xmm0
    mulsd   208(%rsp), %xmm0    /* rm*u_R */
    movsd   520(%rsp), %xmm1
    mulsd   152(%rsp), %xmm1    /* lm*u_L */
    subsd   %xmm1, %xmm0
    addsd   176(%rsp), %xmm0    /* +p_L */
    subsd   232(%rsp), %xmm0    /* -p_R */
    movsd   528(%rsp), %xmm1
    subsd   520(%rsp), %xmm1    /* rm-lm */
    movsd   %xmm1, 544(%rsp)
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 552(%rsp)   /* qs */

    /* ps = lm*(qs-u_L)+p_L */
    movsd   552(%rsp), %xmm0
    subsd   152(%rsp), %xmm0
    mulsd   520(%rsp), %xmm0
    addsd   176(%rsp), %xmm0
    movsd   %xmm0, 560(%rsp)   /* ps */

    movsd   552(%rsp), %xmm0   /* qs */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .pick_L

    /* pick R */
    movsd   440(%rsp), %xmm0
    movsd   %xmm0, 568(%rsp)    /* S */
    lea     336(%rsp), %r11     /* U_K = U_R */
    lea     376(%rsp), %r9      /* F_K = F_R */
    movsd   208(%rsp), %xmm0
    movsd   %xmm0, 576(%rsp)    /* u_K */
    movsd   232(%rsp), %xmm0
    movsd   %xmm0, 584(%rsp)    /* p_K */
    movsd   200(%rsp), %xmm0
    movsd   %xmm0, 592(%rsp)    /* rho_K */
    jmp     .have_K
.pick_L:
    movsd   432(%rsp), %xmm0
    movsd   %xmm0, 568(%rsp)
    lea     256(%rsp), %r11     /* U_K = U_L */
    lea     296(%rsp), %r9      /* F_K = F_L */
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 576(%rsp)
    movsd   176(%rsp), %xmm0
    movsd   %xmm0, 584(%rsp)
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 592(%rsp)
.have_K:
    /* nk = S - u_K ; dk = S - qs */
    movsd   568(%rsp), %xmm0
    subsd   576(%rsp), %xmm0
    movsd   %xmm0, 600(%rsp)    /* nk */
    movsd   568(%rsp), %xmm0
    subsd   552(%rsp), %xmm0
    movsd   %xmm0, 608(%rsp)    /* dk */

    movsd   592(%rsp), %xmm0
    mulsd   600(%rsp), %xmm0
    divsd   608(%rsp), %xmm0
    movsd   %xmm0, 616(%rsp)    /* factor = rho_K*nk/dk */

    movsd   %xmm0, 624(%rsp)    /* Us0 */
    mulsd   552(%rsp), %xmm0
    movsd   %xmm0, 632(%rsp)    /* Us1 */

    movsd   16(%r11), %xmm0     /* U_K[2] */
    mulsd   600(%rsp), %xmm0
    divsd   608(%rsp), %xmm0
    movsd   %xmm0, 640(%rsp)    /* Us2 */

    movsd   24(%r11), %xmm0     /* U_K[3] */
    mulsd   600(%rsp), %xmm0
    divsd   608(%rsp), %xmm0
    movsd   %xmm0, 648(%rsp)    /* Us3 */

    movsd   32(%r11), %xmm0     /* U_K[4] */
    mulsd   600(%rsp), %xmm0
    movsd   560(%rsp), %xmm1    /* ps */
    mulsd   552(%rsp), %xmm1    /* *qs */
    addsd   %xmm1, %xmm0
    movsd   584(%rsp), %xmm1    /* p_K */
    mulsd   576(%rsp), %xmm1    /* *u_K */
    subsd   %xmm1, %xmm0
    divsd   608(%rsp), %xmm0
    movsd   %xmm0, 656(%rsp)    /* Us4 */

    xor     %r9d, %r9d
.hllc_loop:
    cmp     $5, %r9d
    jge     .after_riemann
    mov     %r9, %r10
    movsd   624(%rsp,%r10,8), %xmm0   /* Us[i] */
    movsd   (%r11,%r10,8), %xmm1      /* U_K[i] */
    subsd   %xmm1, %xmm0
    mulsd   568(%rsp), %xmm0          /* *S */
    movq    %r9, %rax
    /* F_K[i] stored at [r9_saved] but r9 is pointer stored earlier; use saved pointer */
    jmp     .hllc_add
.hllc_add:
    mov     %r9, %rcx
    movsd   (%r9ignore), %xmm1
    jmp     .hllc_cont
.hllc_cont:
    inc     %r9d
    jmp     .hllc_loop

.use_FL_n:
    xor     %r9, %r9
.copyFLn:
    cmp     $5, %r9
    jge     .after_riemann
    movsd   296(%rsp,%r9,8), %xmm0
    movsd   %xmm0, 480(%rsp,%r9,8)
    inc     %r9
    jmp     .copyFLn

.use_FR_n:
    xor     %r9, %r9
.copyFRn:
    cmp     $5, %r9
    jge     .after_riemann
    movsd   376(%rsp,%r9,8), %xmm0
    movsd   %xmm0, 480(%rsp,%r9,8)
    inc     %r9
    jmp     .copyFRn

.after_riemann:
    movsd   24(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    je      .no_visc

    lea     2(%rbp), %rax         /* f-1+3 */
    imul    $Q_STRIDE, %rax, %rax
    lea     (%r13,%rax), %r9      /* ptr A = cell f-1 */

    lea     3(%rbp), %rax
    imul    $Q_STRIDE, %rax, %rax
    lea     (%r13,%rax), %r10     /* ptr B = cell f */

    movsd   8(%r9), %xmm0
    movsd   8(%r10), %xmm1
    subsd   %xmm1, %xmm0
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 680(%rsp)       /* nu */

    mov     %r9, %rdi
    lea     600(%rsp), %rsi
    call    compute_C
    mov     %r10, %rdi
    lea     640(%rsp), %rsi
    call    compute_C

    xor     %r9, %r9
.visc_loop:
    cmp     $5, %r9
    jge     .no_visc
    movsd   600(%rsp,%r9,8), %xmm0
    subsd   640(%rsp,%r9,8), %xmm0
    mulsd   680(%rsp), %xmm0
    movsd   480(%rsp,%r9,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 480(%rsp,%r9,8)
    inc     %r9
    jmp     .visc_loop

.no_visc:
    mov     %rbp, %rax
    imul    $5, %rax, %rax
    lea     (%rbx,%rax,8), %rax
    movsd   480(%rsp), %xmm0
    movsd   %xmm0, (%rax)
    movsd   488(%rsp), %xmm0
    movsd   %xmm0, 8(%rax)
    movsd   496(%rsp), %xmm0
    movsd   %xmm0, 16(%rax)
    movsd   504(%rsp), %xmm0
    movsd   %xmm0, 24(%rax)
    movsd   512(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)

    inc     %rbp
    jmp     .face_loop

.face_done:
    add     $1024, %rsp
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

/* ---------------------------------------------------------------
 * compute_C: C = (rho, rho*u, rho*v, rho*w, 0.5*rho*(u^2+v^2+w^2)+re)
 * in: rdi = ptr to q cell, rsi = out ptr (5 doubles)
 * --------------------------------------------------------------- */
compute_C:
    movsd   (%rdi), %xmm0
    movsd   8(%rdi), %xmm1
    movsd   16(%rdi), %xmm2
    movsd   24(%rdi), %xmm3
    movsd   48(%rdi), %xmm4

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
    movsd   half_const(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, 32(%rsi)
    ret

/* ---------------------------------------------------------------
 * compute_UF: U and F (5 doubles each) from a 7-double state block
 * in: rdi = state ptr, rsi = U out, rdx = F out
 * --------------------------------------------------------------- */
compute_UF:
    movsd   (%rdi), %xmm0      /* rho */
    movsd   8(%rdi), %xmm1     /* u */
    movsd   16(%rdi), %xmm2    /* v */
    movsd   24(%rdi), %xmm3    /* w */
    movsd   32(%rdi), %xmm4    /* p */
    movsd   48(%rdi), %xmm5    /* re */

    movsd   %xmm0, (%rsi)
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 8(%rsi)
    movsd   %xmm0, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, 16(%rsi)
    movsd   %xmm0, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, 24(%rsi)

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
    movsd   %xmm6, 32(%rsi)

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

    ret

/* ---------------------------------------------------------------
 * compute_face_state: given cell index r10, compute left/right states.
 * in: r10 = cell index c
 *     rdi = left out ptr (7 doubles)
 *     rsi = right out ptr (7 doubles)
 * Uses r13 = q base pointer, r12/r14/r15/rbx/rbp preserved (not touched).
 * Needs a private scratch area on the stack that does not collide with
 * caller's live data. We use a dedicated area at 688(%rsp_of_caller) via
 * a fresh sub here, since this is a leaf-ish helper called with the
 * caller's rsp already pointing at its frame; we push our own frame.
 * --------------------------------------------------------------- */
compute_face_state:
    push    %rdi
    push    %rsi
    push    %r10
    sub     $272, %rsp
    /* local frame now; offsets below are relative to this new %rsp.
       layout:
         0   d1
         8   d2
         16  b
         24  z
         32  a
         40  g / flat
         48  flat final
         56  s0..s4 (5*8=40) -> 56..96
         96  R1,R2,R3 (24) -> 96..120
         120 L1,L2,L3 (24) -> 120..144
         144 b1,b2,b3 (24) -> 144..168
         168 tau (8) -> 168..176
         176 c1,c2,c3 (24) -> 176..200
         200 w1,w2,w3,wsum (32) -> 200..232
         232 l,r (16) -> 232..248
         248..256 spare
    */

    /* smalldens/smallpres are in caller's frame; caller rsp (before our
       pushes+sub) = current_rsp + 272 + 24. caller's frame has tiny at
       offset 0 of ITS frame, which is at (current_rsp+272+24). */
    .equ CALLER_OFF, 296   /* 272 (sub) + 24 (3 pushes) */

    /* d1 = |p[c+1]-p[c-1]| */
    lea     4(%r10), %rax      /* (c+3)+1 */
    imul    $Q_STRIDE, %rax, %rax
    movsd   32(%r13,%rax), %xmm0   /* p[c+1] */
    lea     2(%r10), %rax      /* (c+3)-1 */
    imul    $Q_STRIDE, %rax, %rax
    movsd   32(%r13,%rax), %xmm1   /* p[c-1] */
    subsd   %xmm1, %xmm0
    andpd   abs_mask(%rip), %xmm0
    movsd   %xmm0, 0(%rsp)         /* d1 */

    lea     5(%r10), %rax      /* (c+3)+2 */
    imul    $Q_STRIDE, %rax, %rax
    movsd   32(%r13,%rax), %xmm0   /* p[c+2] */
    lea     1(%r10), %rax      /* (c+3)-2 */
    imul    $Q_STRIDE, %rax, %rax
    movsd   32(%r13,%rax), %xmm1   /* p[c-2] */
    subsd   %xmm1, %xmm0
    andpd   abs_mask(%rip), %xmm0
    movsd   %xmm0, 8(%rsp)         /* d2 */

    movsd   8(%rsp), %xmm0
    movsd   eps99(%rip), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   0(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 16(%rsp)        /* b */

    lea     3(%r10), %rax
    imul    $Q_STRIDE, %rax, %rax
    movsd   40(%r13,%rax), %xmm0   /* gamma[c] */
    movsd   32(%r13,%rax), %xmm1   /* p[c] */
    mulsd   %xmm1, %xmm0
    movsd   0(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 24(%rsp)        /* z */

    movsd   c085(%rip), %xmm0
    subsd   16(%rsp), %xmm0
    movsd   c10inv(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   one_const(%rip), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rsp)        /* a */

    lea     4(%r10), %rax
    imul    $Q_STRIDE, %rax, %rax
    movsd   8(%r13,%rax), %xmm0    /* u[c+1] */
    lea     3(%r10), %rax
    imul    $Q_STRIDE, %rax, %rax
    movsd   8(%r13,%rax), %xmm1    /* u[c] */
    movsd   one_const(%rip), %xmm2
    movsd   %xmm2, 40(%rsp)        /* g default = 1 */
    comisd  %xmm1, %xmm0
    jae     .fg_done
    movsd   c075(%rip), %xmm2
    subsd   24(%rsp), %xmm2
    movsd   c05inv(%rip), %xmm3
    mulsd   %xmm3, %xmm2
    xorpd   %xmm3, %xmm3
    maxsd   %xmm3, %xmm2
    movsd   one_const(%rip), %xmm3
    minsd   %xmm3, %xmm2
    movsd   32(%rsp), %xmm3
    maxsd   %xmm3, %xmm2
    movsd   %xmm2, 40(%rsp)
.fg_done:
    movsd   40(%rsp), %xmm0
    movsd   one_const(%rip), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 48(%rsp)        /* flat */

    xor     %r11, %r11
.cfs_varloop:
    cmp     $7, %r11
    jge     .cfs_varloop_done

    lea     1(%r10), %rax
    imul    $Q_STRIDE, %rax, %rax
    mov     %r13, %rcx
    add     %rax, %rcx
    movsd   (%rcx,%r11,8), %xmm0   /* s0 = var k of c-2 */

    lea     2(%r10), %rax
    imul    $Q_STRIDE, %rax, %rax
    mov     %r13, %rcx
    add     %rax, %rcx
    movsd   (%rcx,%r11,8), %xmm1   /* s1 c-1 */

    lea     3(%r10), %rax
    imul    $Q_STRIDE, %rax, %rax
    mov     %r13, %rcx
    add     %rax, %rcx
    movsd   (%rcx,%r11,8), %xmm2   /* s2 c */

    lea     4(%r10), %rax
    imul    $Q_STRIDE, %rax, %rax
    mov     %r13, %rcx
    add     %rax, %rcx
    movsd   (%rcx,%r11,8), %xmm3   /* s3 c+1 */

    lea     5(%r10), %rax
    imul    $Q_STRIDE, %rax, %rax
    mov     %r13, %rcx
    add     %rax, %rcx
    movsd   (%rcx,%r11,8), %xmm4   /* s4 c+2 */

    movsd   %xmm0, 56(%rsp)
    movsd   %xmm1, 64(%rsp)
    movsd   %xmm2, 72(%rsp)
    movsd   %xmm3, 80(%rsp)
    movsd   %xmm4, 88(%rsp)

    /* R1 = (2s0-7s1+11s2)/6 */
    movsd   56(%rsp), %xmm0
    mulsd   two_const(%rip), %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   seven_const(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   eleven_const(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   six_const(%rip), %xmm0
    movsd   %xmm0, 96(%rsp)

    /* R2 = (-s1+5s2+2s3)/6 */
    pxor    %xmm0, %xmm0
    subsd   64(%rsp), %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   five_const(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   two_const(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   six_const(%rip), %xmm0
    movsd   %xmm0, 104(%rsp)

    /* R3 = (2s2+5s3-s4)/6 */
    movsd   72(%rsp), %xmm0
    mulsd   two_const(%rip), %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   five_const(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   88(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   six_const(%rip), %xmm0
    movsd   %xmm0, 112(%rsp)

    /* L1 = (-s0+5s1+2s2)/6 */
    pxor    %xmm0, %xmm0
    subsd   56(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   five_const(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   two_const(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   six_const(%rip), %xmm0
    movsd   %xmm0, 120(%rsp)

    /* L2 = (2s1+5s2-s3)/6 */
    movsd   64(%rsp), %xmm0
    mulsd   two_const(%rip), %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   five_const(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   80(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   six_const(%rip), %xmm0
    movsd   %xmm0, 128(%rsp)

    /* L3 = (11s2-7s3+2s4)/6 */
    movsd   72(%rsp), %xmm0
    mulsd   eleven_const(%rip), %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   seven_const(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   88(%rsp), %xmm1
    mulsd   two_const(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   six_const(%rip), %xmm0
    movsd   %xmm0, 136(%rsp)

    /* b1 = 13/12*(s0-2s1+s2)^2 + 0.25*(s0-4s1+3s2)^2 */
    movsd   56(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   two_const(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   72(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   c13_12(%rip), %xmm0
    movsd   56(%rsp), %xmm1
    movsd   64(%rsp), %xmm2
    mulsd   four_const(%rip), %xmm2
    subsd   %xmm2, %xmm1
    movsd   72(%rsp), %xmm2
    mulsd   three_const(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   c025(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 144(%rsp)

    /* b2 = 13/12*(s1-2s2+s3)^2 + 0.25*(s1-s3)^2 */
    movsd   64(%rsp), %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   two_const(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   80(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   c13_12(%rip), %xmm0
    movsd   64(%rsp), %xmm1
    subsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   c025(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 152(%rsp)

    /* b3 = 13/12*(s2-2s3+s4)^2 + 0.25*(3s2-4s3+s4)^2 */
    movsd   72(%rsp), %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   two_const(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   88(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   c13_12(%rip), %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   three_const(%rip), %xmm1
    movsd   80(%rsp), %xmm2
    mulsd   four_const(%rip), %xmm2
    subsd   %xmm2, %xmm1
    addsd   88(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   c025(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 160(%rsp)

    /* tau = |b1-b3| */
    movsd   144(%rsp), %xmm0
    subsd   160(%rsp), %xmm0
    andpd   abs_mask(%rip), %xmm0
    movsd   %xmm0, 168(%rsp)

    movsd   144(%rsp), %xmm0
    addsd   eps36(%rip), %xmm0
    movsd   168(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   one_const(%rip), %xmm1
    movsd   %xmm1, 176(%rsp)        /* c1 */

    movsd   152(%rsp), %xmm0
    addsd   eps36(%rip), %xmm0
    movsd   168(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   one_const(%rip), %xmm1
    movsd   %xmm1, 184(%rsp)        /* c2 */

    movsd   160(%rsp), %xmm0
    addsd   eps36(%rip), %xmm0
    movsd   168(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   one_const(%rip), %xmm1
    movsd   %xmm1, 192(%rsp)        /* c3 */

    /* right weights */
    movsd   176(%rsp), %xmm0
    mulsd   c01(%rip), %xmm0
    movsd   %xmm0, 200(%rsp)
    movsd   184(%rsp), %xmm0
    mulsd   c06(%rip), %xmm0
    movsd   %xmm0, 208(%rsp)
    movsd   192(%rsp), %xmm0
    mulsd   c03(%rip), %xmm0
    movsd   %xmm0, 216(%rsp)
    movsd   200(%rsp), %xmm0
    addsd   208(%rsp), %xmm0
    addsd   216(%rsp), %xmm0
    movsd   %xmm0, 224(%rsp)        /* wsum */

    movsd   96(%rsp), %xmm0
    mulsd   200(%rsp), %xmm0
    movsd   104(%rsp), %xmm1
    mulsd   208(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   112(%rsp), %xmm1
    mulsd   216(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   224(%rsp), %xmm0
    movsd   %xmm0, 240(%rsp)        /* r */

    /* left weights */
    movsd   176(%rsp), %xmm0
    mulsd   c03(%rip), %xmm0
    movsd   %xmm0, 200(%rsp)
    movsd   184(%rsp), %xmm0
    mulsd   c06(%rip), %xmm0
    movsd   %xmm0, 208(%rsp)
    movsd   192(%rsp), %xmm0
    mulsd   c01(%rip), %xmm0
    movsd   %xmm0, 216(%rsp)
    movsd   200(%rsp), %xmm0
    addsd   208(%rsp), %xmm0
    addsd   216(%rsp), %xmm0
    movsd   %xmm0, 224(%rsp)

    movsd   120(%rsp), %xmm0
    mulsd   200(%rsp), %xmm0
    movsd   128(%rsp), %xmm1
    mulsd   208(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   216(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   224(%rsp), %xmm0
    movsd   %xmm0, 232(%rsp)        /* l */

    /* flattening */
    movsd   48(%rsp), %xmm0         /* flat */
    movsd   one_const(%rip), %xmm1
    subsd   %xmm0, %xmm1            /* 1-flat */
    movsd   232(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   72(%rsp), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, 232(%rsp)        /* l final */

    movsd   240(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   72(%rsp), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, 240(%rsp)        /* r final */

    /* monotonicity clamp */
    movsd   240(%rsp), %xmm0
    subsd   72(%rsp), %xmm0
    movsd   72(%rsp), %xmm1
    subsd   232(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .cfs_mono_ok
    movsd   72(%rsp), %xmm0
    movsd   %xmm0, 232(%rsp)
    movsd   %xmm0, 240(%rsp)
.cfs_mono_ok:
    /* store to outputs: left out ptr at [rsp+272+16] (saved rdi), right at [rsp+272+8] (saved rsi) */
    mov     272(%rsp), %rdi        /* saved rdi (left out ptr) - pushed order: rdi,rsi,r10 => rdi at 272+16=288 */
    jmp     .fix_store
.fix_store:
    mov     288(%rsp), %rdi        /* left out ptr */
    mov     280(%rsp), %rsi        /* right out ptr */
    movsd   232(%rsp), %xmm0
    movsd   %xmm0, (%rdi,%r11,8)
    movsd   240(%rsp), %xmm0
    movsd   %xmm0, (%rsi,%r11,8)

    inc     %r11
    jmp     .cfs_varloop
.cfs_varloop_done:

    mov     288(%rsp), %rdi
    mov     280(%rsp), %rsi

    /* apply floors using caller's tiny/smalldens/smallpres block.
       caller frame base = current rsp + 272(sub) + 24(3 pushes) + 8(return addr pushed by call) */
    mov     %rsp, %rax
    add     $304, %rax              /* 272+24+8 = 304 -> points to caller's rsp (tiny at offset 0) */
    movsd   8(%rax), %xmm1          /* smalldens */
    movsd   (%rdi), %xmm0
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi)
    movsd   (%rsi), %xmm0
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%rsi)

    movsd   16(%rax), %xmm1         /* smallpres */
    movsd   32(%rdi), %xmm0
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rdi)
    movsd   32(%rsi), %xmm0
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rsi)

    add     $272, %rsp
    pop     %r10
    pop     %rsi
    pop     %rdi
    ret

    .section .rodata
    .align 16
abs_mask:       .quad 0x7fffffffffffffff, 0x7fffffffffffffff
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
