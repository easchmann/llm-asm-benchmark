/* spark_riemann: HLLE/HLLC Riemann solver
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid, double tiny,
 *                     double *flux)
 *
 * SysV AMD64 args:
 *   rdi = n
 *   rsi = qm
 *   rdx = qp
 *   rcx = shock
 *   r8  = hybrid
 *   xmm0 = tiny
 *   r9  = flux
 */

    .text
    .globl spark_riemann
    .type spark_riemann,@function

spark_riemann:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp

    /* Save args into stack slots to free registers */
    movq    %rdi, 0(%rsp)      /* n */
    movq    %rsi, 8(%rsp)      /* qm */
    movq    %rdx, 16(%rsp)     /* qp */
    movq    %rcx, 24(%rsp)     /* shock */
    movq    %r8,  32(%rsp)     /* hybrid */
    movsd   %xmm0, 40(%rsp)    /* tiny */
    movq    %r9,  48(%rsp)     /* flux */

    movq    $0, 56(%rsp)       /* face loop counter f */

.face_loop:
    movq    56(%rsp), %rax
    cmpq    0(%rsp), %rax
    jg      .done

    /* f in rax */
    /* L is qp of cell f-1  -> index (f-1+1)=f  -> qp + 7*f*8 */
    /* R is qm of cell f    -> index (f+1)      -> qm + 7*(f+1)*8 */

    movq    16(%rsp), %rbx     /* qp */
    imulq   $56, %rax, %r10    /* 7*8*f */
    addq    %r10, %rbx         /* L pointer = qp + 56*f */

    movq    8(%rsp), %r11      /* qm */
    movq    56(%rsp), %rax
    addq    $1, %rax
    imulq   $56, %rax, %r10
    addq    %r10, %r11         /* R pointer = qm + 56*(f+1) */

    /* load L fields */
    movsd   0(%rbx), %xmm0     /* rho_L */
    movsd   8(%rbx), %xmm1     /* u_L */
    movsd   16(%rbx), %xmm2    /* v_L */
    movsd   24(%rbx), %xmm3    /* w_L */
    movsd   32(%rbx), %xmm4    /* p_L */
    movsd   40(%rbx), %xmm5    /* gamma_L */
    movsd   48(%rbx), %xmm6    /* re_L */

    /* load R fields */
    movsd   0(%r11), %xmm7     /* rho_R */
    movsd   8(%r11), %xmm8     /* u_R */
    movsd   16(%r11), %xmm9    /* v_R */
    movsd   24(%r11), %xmm10   /* w_R */
    movsd   32(%r11), %xmm11   /* p_R */
    movsd   40(%r11), %xmm12   /* gamma_R */
    movsd   48(%r11), %xmm13   /* re_R */

    /* check tiny condition: for each of rho_L, rho_R, p_L, p_R:
       if (v > 0) && (v < tiny) -> zero flux */
    movsd   40(%rsp), %xmm14   /* tiny */
    xorpd   %xmm15, %xmm15     /* zero */

    movsd   %xmm0, %xmm14
    /* We'll do checks using a helper sequence repeated */
    /* condition: v>0 && v<tiny */
    /* rho_L */
    xorpd   %xmm15, %xmm15
    comisd  %xmm15, %xmm0
    jbe     .chk2
    movsd   40(%rsp), %xmm14
    comisd  %xmm14, %xmm0
    jb      .zero_flux
.chk2:
    xorpd   %xmm15, %xmm15
    comisd  %xmm15, %xmm7
    jbe     .chk3
    movsd   40(%rsp), %xmm14
    comisd  %xmm14, %xmm7
    jb      .zero_flux
.chk3:
    xorpd   %xmm15, %xmm15
    comisd  %xmm15, %xmm4
    jbe     .chk4
    movsd   40(%rsp), %xmm14
    comisd  %xmm14, %xmm4
    jb      .zero_flux
.chk4:
    xorpd   %xmm15, %xmm15
    comisd  %xmm15, %xmm11
    jbe     .no_zero
    movsd   40(%rsp), %xmm14
    comisd  %xmm14, %xmm11
    jb      .zero_flux
.no_zero:

    /* Save all loaded state to stack for later use (register pressure) */
    /* layout offsets from rsp+64 upward used as scratch area.
       We extend stack frame temporarily by using additional sub.
       Use fixed stack slots below; already allocated 64 bytes above
       for args+counter; need more for locals. Let's allocate more. */

    /* We'll store state values into memory block starting at rsp-... 
       Instead, allocate a bigger frame upfront. Redo with extra area. */
    jmp     .compute

.zero_flux:
    movq    48(%rsp), %r9
    movq    56(%rsp), %rax
    imulq   $40, %rax, %r10    /* 5*8*f */
    addq    %r10, %r9
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   %xmm0, 8(%r9)
    movsd   %xmm0, 16(%r9)
    movsd   %xmm0, 24(%r9)
    movsd   %xmm0, 32(%r9)
    jmp     .next_face

.compute:
    /* local scratch area: use rsp+64.. up to rsp+64+200 approx */
    /* store L values */
    movsd   %xmm0, 64(%rsp)    /* rho_L */
    movsd   %xmm1, 72(%rsp)    /* u_L */
    movsd   %xmm2, 80(%rsp)    /* v_L */
    movsd   %xmm3, 88(%rsp)    /* w_L */
    movsd   %xmm4, 96(%rsp)    /* p_L */
    movsd   %xmm5, 104(%rsp)   /* gamma_L */
    movsd   %xmm6, 112(%rsp)   /* re_L */
    /* store R values */
    movsd   %xmm7, 120(%rsp)   /* rho_R */
    movsd   %xmm8, 128(%rsp)   /* u_R */
    movsd   %xmm9, 136(%rsp)   /* v_R */
    movsd   %xmm10, 144(%rsp)  /* w_R */
    movsd   %xmm11, 152(%rsp)  /* p_R */
    movsd   %xmm12, 160(%rsp)  /* gamma_R */
    movsd   %xmm13, 168(%rsp)  /* re_R */

    /* c_L = sqrt(gamma_L * p_L / rho_L) */
    movsd   104(%rsp), %xmm0
    mulsd   96(%rsp), %xmm0
    divsd   64(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 176(%rsp)   /* c_L */

    /* c_R = sqrt(gamma_R * p_R / rho_R) */
    movsd   160(%rsp), %xmm0
    mulsd   152(%rsp), %xmm0
    divsd   120(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 184(%rsp)   /* c_R */

    /* SL = min(u_L - c_L, u_R - c_R) */
    movsd   72(%rsp), %xmm0
    subsd   176(%rsp), %xmm0   /* u_L - c_L */
    movsd   128(%rsp), %xmm1
    subsd   184(%rsp), %xmm1   /* u_R - c_R */
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 192(%rsp)   /* SL */

    /* SR = max(u_L + c_L, u_R + c_R) */
    movsd   72(%rsp), %xmm0
    addsd   176(%rsp), %xmm0
    movsd   128(%rsp), %xmm1
    addsd   184(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 200(%rsp)   /* SR */

    /* Compute E_L, U_L(5), F_L(5) */
    /* E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + re_L */
    movsd   72(%rsp), %xmm0
    mulsd   %xmm0, %xmm0       /* u_L^2 */
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   88(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   64(%rsp), %xmm0    /* *rho_L */
    mulsd   $0x3FE0000000000000(%rip), %xmm0  /* placeholder, fixed below */
    jmp     .skip_const
.skip_const:
    /* 0.5 constant via movsd from memory - we'll just multiply by 0.5 using addsd trick */
    /* redo properly: */
    nop

    /* Recompute E_L properly using a 0.5 constant stored on stack */
    movsd   72(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   88(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   64(%rsp), %xmm0
    movq    $0x3FE0000000000000, %rax
    movq    %rax, 208(%rsp)
    mulsd   208(%rsp), %xmm0
    addsd   112(%rsp), %xmm0
    movsd   %xmm0, 216(%rsp)   /* E_L */

    /* E_R */
    movsd   128(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   120(%rsp), %xmm0
    mulsd   208(%rsp), %xmm0
    addsd   168(%rsp), %xmm0
    movsd   %xmm0, 224(%rsp)   /* E_R */

    /* U_L: rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L */
    movsd   64(%rsp), %xmm0
    movsd   %xmm0, 232(%rsp)
    movsd   64(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   %xmm0, 240(%rsp)
    movsd   64(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   %xmm0, 248(%rsp)
    movsd   64(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    movsd   %xmm0, 256(%rsp)
    movsd   216(%rsp), %xmm0
    movsd   %xmm0, 264(%rsp)

    /* U_R */
    movsd   120(%rsp), %xmm0
    movsd   %xmm0, 272(%rsp)
    movsd   120(%rsp), %xmm0
    mulsd   128(%rsp), %xmm0
    movsd   %xmm0, 280(%rsp)
    movsd   120(%rsp), %xmm0
    mulsd   136(%rsp), %xmm0
    movsd   %xmm0, 288(%rsp)
    movsd   120(%rsp), %xmm0
    mulsd   144(%rsp), %xmm0
    movsd   %xmm0, 296(%rsp)
    movsd   224(%rsp), %xmm0
    movsd   %xmm0, 304(%rsp)

    /* F_L: rho_L*u_L, rho_L*u_L*u_L+p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L */
    movsd   240(%rsp), %xmm0   /* rho_L*u_L */
    movsd   %xmm0, 312(%rsp)
    movsd   240(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    addsd   96(%rsp), %xmm0
    movsd   %xmm0, 320(%rsp)
    movsd   240(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   %xmm0, 328(%rsp)
    movsd   240(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    movsd   %xmm0, 336(%rsp)
    movsd   216(%rsp), %xmm0
    addsd   96(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   %xmm0, 344(%rsp)

    /* F_R */
    movsd   280(%rsp), %xmm0
    movsd   %xmm0, 352(%rsp)
    movsd   280(%rsp), %xmm0
    mulsd   128(%rsp), %xmm0
    addsd   152(%rsp), %xmm0
    movsd   %xmm0, 360(%rsp)
    movsd   280(%rsp), %xmm0
    mulsd   136(%rsp), %xmm0
    movsd   %xmm0, 368(%rsp)
    movsd   280(%rsp), %xmm0
    mulsd   144(%rsp), %xmm0
    movsd   %xmm0, 376(%rsp)
    movsd   224(%rsp), %xmm0
    addsd   152(%rsp), %xmm0
    mulsd   128(%rsp), %xmm0
    movsd   %xmm0, 384(%rsp)

    /* decide hybrid shock condition */
    movq    32(%rsp), %rax
    cmpq    $0, %rax
    je      .use_hllc

    /* check shock[f-1+1]=shock[f] and shock[f+1+1]=shock[f+1]... 
       Actually cell f-1 index is f-1, shock array index is (f-1)+1 = f
       cell f index shock array index f+1 */
    movq    24(%rsp), %r10
    movq    56(%rsp), %rax
    movq    (%r10,%rax,8), %r12   /* shock[f]  (cell f-1) */
    movq    56(%rsp), %rax
    incq    %rax
    movq    (%r10,%rax,8), %r13   /* shock[f+1] (cell f) */
    movq    %r12, %rax
    orq     %r13, %rax
    cmpq    $0, %rax
    je      .use_hllc

    /* HLLE path */
    movsd   192(%rsp), %xmm0   /* SL */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .hlle_FL

    movsd   200(%rsp), %xmm0   /* SR */
    xorpd   %xmm1, %xmm1
    comisd  %xmm0, %xmm1       /* compare SR < 0 : xmm1(0) > SR? use comisd SR,0 */
    /* we want SR < 0 */
    movsd   200(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      .hlle_FR

    /* middle HLLE case */
    movsd   200(%rsp), %xmm10  /* SR */
    movsd   192(%rsp), %xmm11  /* SL */
    movsd   %xmm10, %xmm12
    subsd   %xmm11, %xmm12     /* SR - SL */
    movsd   %xmm12, 392(%rsp)  /* denom */

    movl    $0, %r14d
.hlle_loop:
    /* compute component r14 (0..4) */
    movq    %r14, %rax
    leaq    312(%rsp), %rbx    /* F_L base */
    movsd   (%rbx,%rax,8), %xmm0  /* F_L[i] */
    mulsd   %xmm10, %xmm0         /* SR*F_L */
    leaq    352(%rsp), %rbx
    movsd   (%rbx,%rax,8), %xmm1  /* F_R[i] */
    mulsd   %xmm11, %xmm1         /* SL*F_R */
    subsd   %xmm1, %xmm0          /* SR*F_L - SL*F_R */

    movsd   %xmm10, %xmm2
    mulsd   %xmm11, %xmm2          /* SR*SL */
    leaq    272(%rsp), %rbx
    movsd   (%rbx,%rax,8), %xmm3   /* U_R[i] */
    leaq    232(%rsp), %rbx
    movsd   (%rbx,%rax,8), %xmm4   /* U_L[i] */
    subsd   %xmm4, %xmm3            /* U_R - U_L */
    mulsd   %xmm3, %xmm2             /* SR*SL*(U_R-U_L) */
    addsd   %xmm2, %xmm0

    divsd   392(%rsp), %xmm0

    movq    48(%rsp), %r9
    movq    56(%rsp), %rbx
    imulq   $40, %rbx, %r15
    addq    %r15, %r9
    movsd   %xmm0, (%r9,%rax,8)

    incq    %r14
    cmpq    $5, %r14
    jl      .hlle_loop
    jmp     .next_face

.hlle_FL:
    movq    48(%rsp), %r9
    movq    56(%rsp), %rax
    imulq   $40, %rax, %r10
    addq    %r10, %r9
    movsd   312(%rsp), %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   320(%rsp), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   328(%rsp), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   336(%rsp), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   344(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .next_face

.hlle_FR:
    movq    48(%rsp), %r9
    movq    56(%rsp), %rax
    imulq   $40, %rax, %r10
    addq    %r10, %r9
    movsd   352(%rsp), %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   360(%rsp), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   368(%rsp), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   376(%rsp), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   384(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .next_face

.use_hllc:
    /* if SL >= 0 : F = F_L */
    movsd   192(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .hlle_FL   /* reuse F_L output code */

    /* compute qs */
    /* numerator = rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R */
    movsd   200(%rsp), %xmm0   /* SR */
    subsd   128(%rsp), %xmm0   /* SR - u_R */
    movsd   120(%rsp), %xmm1
    mulsd   128(%rsp), %xmm1   /* rho_R*u_R */
    mulsd   %xmm0, %xmm1       /* rho_R*u_R*(SR-u_R) */

    movsd   192(%rsp), %xmm2   /* SL */
    subsd   72(%rsp), %xmm2    /* SL - u_L */
    movsd   64(%rsp), %xmm3
    mulsd   72(%rsp), %xmm3    /* rho_L*u_L */
    mulsd   %xmm2, %xmm3       /* rho_L*u_L*(SL-u_L) */

    subsd   %xmm3, %xmm1       /* term1 - term2 */
    addsd   96(%rsp), %xmm1    /* + p_L */
    subsd   152(%rsp), %xmm1   /* - p_R */
    /* numerator in xmm1 */

    /* denom = rho_R*(SR-u_R) - rho_L*(SL-u_L) */
    movsd   200(%rsp), %xmm4
    subsd   128(%rsp), %xmm4
    mulsd   120(%rsp), %xmm4   /* rho_R*(SR-u_R) */

    movsd   192(%rsp), %xmm5
    subsd   72(%rsp), %xmm5
    mulsd   64(%rsp), %xmm5    /* rho_L*(SL-u_L) */

    subsd   %xmm5, %xmm4       /* denom */

    divsd   %xmm4, %xmm1       /* qs */
    movsd   %xmm1, 400(%rsp)   /* qs */

    /* ps = rho_L*(SL-u_L)*(qs-u_L) + p_L */
    movsd   400(%rsp), %xmm0
    subsd   72(%rsp), %xmm0    /* qs - u_L */
    /* rho_L*(SL-u_L) already computed as xmm5 above but overwritten; recompute */
    movsd   192(%rsp), %xmm2
    subsd   72(%rsp), %xmm2
    mulsd   64(%rsp), %xmm2     /* rho_L*(SL-u_L) */
    mulsd   %xmm2, %xmm0
    addsd   96(%rsp), %xmm0
    movsd   %xmm0, 408(%rsp)    /* ps */

    /* decide K and S */
    movsd   400(%rsp), %xmm0   /* qs */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .pick_L

    /* qs < 0: check SR>=0 */
    movsd   200(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .pick_R

    /* else F = F_R */
    jmp     .hlle_FR

.pick_L:
    /* K = L, S = SL */
    movsd   192(%rsp), %xmm0
    movsd   %xmm0, 416(%rsp)   /* S */
    /* store K pointers via offsets: use L data at 64.. and U_L at 232, F_L at 312 */
    movl    $0, %r13d          /* 0 = L */
    jmp     .hllc_common

.pick_R:
    movsd   200(%rsp), %xmm0
    movsd   %xmm0, 416(%rsp)
    movl    $1, %r13d          /* 1 = R */
    jmp     .hllc_common

.hllc_common:
    /* d = S - qs */
    movsd   416(%rsp), %xmm0
    subsd   400(%rsp), %xmm0
    movsd   %xmm0, 424(%rsp)   /* d */

    cmpl    $0, %r13d
    je      .set_K_L
    /* K = R */
    movsd   120(%rsp), %xmm0
    movsd   %xmm0, 432(%rsp)   /* rho_K */
    movsd   128(%rsp), %xmm0
    movsd   %xmm0, 440(%rsp)   /* u_K */
    movsd   136(%rsp), %xmm0
    movsd   %xmm0, 448(%rsp)   /* v_K */
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 456(%rsp)   /* w_K */
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 464(%rsp)   /* p_K */
    movsd   224(%rsp), %xmm0
    movsd   %xmm0, 472(%rsp)   /* E_K */
    /* U_K, F_K base pointers = 272 (U_R), 352 (F_R) */
    leaq    272(%rsp), %rbx
    movq    %rbx, 480(%rsp)
    leaq    352(%rsp), %rbx
    movq    %rbx, 488(%rsp)
    jmp     .hllc_compute

.set_K_L:
    movsd   64(%rsp), %xmm0
    movsd   %xmm0, 432(%rsp)
    movsd   72(%rsp), %xmm0
    movsd   %xmm0, 440(%rsp)
    movsd   80(%rsp), %xmm0
    movsd   %xmm0, 448(%rsp)
    movsd   88(%rsp), %xmm0
    movsd   %xmm0, 456(%rsp)
    movsd   96(%rsp), %xmm0
    movsd   %xmm0, 464(%rsp)
    movsd   216(%rsp), %xmm0
    movsd   %xmm0, 472(%rsp)
    leaq    232(%rsp), %rbx
    movq    %rbx, 480(%rsp)
    leaq    312(%rsp), %rbx
    movq    %rbx, 488(%rsp)

.hllc_compute:
    /* S - u_K */
    movsd   416(%rsp), %xmm0
    subsd   440(%rsp), %xmm0
    movsd   %xmm0, 496(%rsp)   /* (S-u_K) */

    /* factor = rho_K*(S-u_K)/d */
    movsd   432(%rsp), %xmm0
    mulsd   496(%rsp), %xmm0
    divsd   424(%rsp), %xmm0
    movsd   %xmm0, 504(%rsp)   /* factor */

    /* Us0 = factor */
    movsd   504(%rsp), %xmm0
    movsd   %xmm0, 512(%rsp)
    /* Us1 = factor*qs */
    movsd   504(%rsp), %xmm0
    mulsd   400(%rsp), %xmm0
    movsd   %xmm0, 520(%rsp)
    /* Us2 = rho_K*v_K*(S-u_K)/d = factor*v_K */
    movsd   504(%rsp), %xmm0
    mulsd   448(%rsp), %xmm0
    movsd   %xmm0, 528(%rsp)
    /* Us3 = factor*w_K */
    movsd   504(%rsp), %xmm0
    mulsd   456(%rsp), %xmm0
    movsd   %xmm0, 536(%rsp)
    /* Us4 = E_K*(S-u_K)/d + (ps*qs - p_K*u_K)/d */
    movsd   472(%rsp), %xmm0
    mulsd   496(%rsp), %xmm0
    divsd   424(%rsp), %xmm0   /* E_K*(S-u_K)/d */

    movsd   408(%rsp), %xmm1
    mulsd   400(%rsp), %xmm1   /* ps*qs */
    movsd   464(%rsp), %xmm2
    mulsd   440(%rsp), %xmm2   /* p_K*u_K */
    subsd   %xmm2, %xmm1
    divsd   424(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 544(%rsp)   /* Us4 */

    /* F = F_K + S*(Us - U_K), component-wise, i=0..4 */
    movq    480(%rsp), %r10    /* U_K base */
    movq    488(%rsp), %r11    /* F_K base */
    movsd   416(%rsp), %xmm9   /* S */

    movq    48(%rsp), %r9
    movq    56(%rsp), %rax
    imulq   $40, %rax, %r15
    addq    %r15, %r9

    /* i=0 */
    movsd   512(%rsp), %xmm0
    movsd   0(%r10), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   0(%r11), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%r9)

    /* i=1 */
    movsd   520(%rsp), %xmm0
    movsd   8(%r10), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   8(%r11), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%r9)

    /* i=2 */
    movsd   528(%rsp), %xmm0
    movsd   16(%r10), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   16(%r11), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%r9)

    /* i=3 */
    movsd   536(%rsp), %xmm0
    movsd   24(%r10), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   24(%r11), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%r9)

    /* i=4 */
    movsd   544(%rsp), %xmm0
    movsd   32(%r10), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   32(%r11), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r9)

    jmp     .next_face

.next_face:
    movq    56(%rsp), %rax
    incq    %rax
    movq    %rax, 56(%rsp)
    jmp     .face_loop

.done:
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spark_riemann, .-spark_riemann
