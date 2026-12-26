/* spark_riemann: HLLC Riemann solver with HLLE switch (x86-64 SysV, GNU as, AT&T)
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny, double *flux)
 *
 * Register use:
 *   rbx = face index f        r12 = n
 *   r13 = qm                  r14 = qp
 *   r15 = shock               rbp = flux
 *   r10 = hybrid              xmm15 = tiny (preserved)
 *   rax = &qp[7f] (left)      r11 = &qm[7(f+1)] (right)
 *   r8  = &flux[5f]
 * Scratch frame (rsp-relative byte offsets):
 *   UL 0, UR 40, FL 80, FR 120, U*L 160, U*R 200,
 *   cL 240, cR 248, SL 256, SR 264, EL 272, ER 280, q* 288, p* 296,
 *   NL 304, NR 312, DL 320, DR 328, OUT 336..375
 */

        .section .rodata
        .align  8
half:
        .double 0.5

        .text

/* zero flux if 0 < x < tau; jumps to zero_face */
.macro CHKTAU addr
        movsd   \addr, %xmm1
        xorpd   %xmm2, %xmm2
        comisd  %xmm2, %xmm1        /* x vs 0 */
        jbe     1f
        comisd  %xmm1, %xmm15       /* tau vs x */
        ja      zero_face
1:
.endm

/* c = sqrt(gamma*p/rho) stored at COFF(%rsp) */
.macro CSPEED P, COFF
        movsd   40(\P), %xmm0
        mulsd   32(\P), %xmm0
        divsd   0(\P), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, \COFF(%rsp)
.endm

/* E = 0.5*rho*|u|^2 + eps stored at EOFF(%rsp) */
.macro ENERGY P, EOFF
        movsd   8(\P), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(\P), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(\P), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   0(\P), %xmm0
        mulsd   half(%rip), %xmm0
        addsd   48(\P), %xmm0
        movsd   %xmm0, \EOFF(%rsp)
.endm

/* U_s at UOFF(%rsp) and F_s at FOFF(%rsp), 5 doubles each */
.macro BUILD_STATE P, UOFF, FOFF, EOFF
        movsd   0(\P), %xmm0
        mulsd   8(\P), %xmm0            /* t = rho*u */
        movsd   0(\P), %xmm1
        movsd   %xmm1, \UOFF(%rsp)     /* U0 = rho */
        movsd   %xmm0, \UOFF+8(%rsp)   /* U1 = rho*u */
        movsd   %xmm0, \FOFF(%rsp)     /* F0 = rho*u */
        movapd  %xmm0, %xmm2
        mulsd   8(\P), %xmm2
        addsd   32(\P), %xmm2          /* F1 = rho*u*u + p */
        movsd   %xmm2, \FOFF+8(%rsp)
        movsd   0(\P), %xmm2
        mulsd   16(\P), %xmm2          /* rho*v */
        movsd   %xmm2, \UOFF+16(%rsp)
        movapd  %xmm0, %xmm2
        mulsd   16(\P), %xmm2          /* rho*u*v */
        movsd   %xmm2, \FOFF+16(%rsp)
        movsd   0(\P), %xmm2
        mulsd   24(\P), %xmm2          /* rho*w */
        movsd   %xmm2, \UOFF+24(%rsp)
        movapd  %xmm0, %xmm2
        mulsd   24(\P), %xmm2          /* rho*u*w */
        movsd   %xmm2, \FOFF+24(%rsp)
        movsd   \EOFF(%rsp), %xmm2     /* E */
        movsd   %xmm2, \UOFF+32(%rsp)
        addsd   32(\P), %xmm2          /* E + p */
        mulsd   8(\P), %xmm2           /* (E + p)*u */
        movsd   %xmm2, \FOFF+32(%rsp)
.endm

/* U*_s components at OUTOFF(%rsp) */
.macro USTAR P, NOFF, DOFF, EOFF, OUTOFF
        movsd   0(\P), %xmm0
        mulsd   \NOFF(%rsp), %xmm0
        divsd   \DOFF(%rsp), %xmm0          /* rho*N/D */
        movsd   %xmm0, \OUTOFF(%rsp)
        movapd  %xmm0, %xmm1
        mulsd   288(%rsp), %xmm1            /* *q* */
        movsd   %xmm1, \OUTOFF+8(%rsp)
        movsd   0(\P), %xmm1
        mulsd   16(\P), %xmm1
        mulsd   \NOFF(%rsp), %xmm1
        divsd   \DOFF(%rsp), %xmm1          /* rho*v*N/D */
        movsd   %xmm1, \OUTOFF+16(%rsp)
        movsd   0(\P), %xmm1
        mulsd   24(\P), %xmm1
        mulsd   \NOFF(%rsp), %xmm1
        divsd   \DOFF(%rsp), %xmm1          /* rho*w*N/D */
        movsd   %xmm1, \OUTOFF+24(%rsp)
        movsd   \EOFF(%rsp), %xmm1
        mulsd   \NOFF(%rsp), %xmm1          /* E*N */
        movsd   296(%rsp), %xmm2
        mulsd   288(%rsp), %xmm2            /* p* q* */
        addsd   %xmm2, %xmm1
        movsd   32(\P), %xmm2
        mulsd   8(\P), %xmm2                /* p*u */
        subsd   %xmm2, %xmm1
        divsd   \DOFF(%rsp), %xmm1          /* / D */
        movsd   %xmm1, \OUTOFF+32(%rsp)
.endm

        .globl  spark_riemann
        .type   spark_riemann, @function
spark_riemann:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $520, %rsp

        mov     %rdi, %r12              /* n */
        mov     %rsi, %r13              /* qm */
        mov     %rdx, %r14              /* qp */
        mov     %rcx, %r15              /* shock */
        mov     %r9,  %rbp              /* flux */
        mov     %r8,  %r10              /* hybrid */
        movsd   %xmm0, %xmm15           /* tiny */
        xor     %ebx, %ebx              /* f = 0 */

face_loop:
        cmp     %r12, %rbx
        jg      done

        mov     %rbx, %rax
        imul    $56, %rax, %rax
        add     %r14, %rax              /* left state  = qp[7f] */

        lea     1(%rbx), %r11
        imul    $56, %r11, %r11
        add     %r13, %r11              /* right state = qm[7(f+1)] */

        mov     %rbx, %r8
        imul    $40, %r8, %r8
        add     %rbp, %r8               /* &flux[5f] */

        /* zero-flux check: rho and p of both sides */
        CHKTAU  0(%rax)
        CHKTAU  32(%rax)
        CHKTAU  0(%r11)
        CHKTAU  32(%r11)

        /* sound speeds */
        CSPEED  %rax, 240
        CSPEED  %r11, 248

        /* S_L = min(uL-cL, uR-cR), S_R = max(uL+cL, uR+cR) */
        movsd   8(%rax), %xmm0
        subsd   240(%rsp), %xmm0
        movsd   8(%r11), %xmm1
        subsd   248(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, 256(%rsp)        /* SL */

        movsd   8(%rax), %xmm0
        addsd   240(%rsp), %xmm0
        movsd   8(%r11), %xmm1
        addsd   248(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, 264(%rsp)        /* SR */

        /* total energies */
        ENERGY  %rax, 272
        ENERGY  %r11, 280

        /* conserved and physical fluxes of both states */
        BUILD_STATE %rax, 0, 80, 272
        BUILD_STATE %r11, 40, 120, 280

        /* q* numerator and denominator */
        movsd   264(%rsp), %xmm0
        subsd   8(%r11), %xmm0          /* NR = SR - uR */
        movsd   %xmm0, 312(%rsp)
        movsd   256(%rsp), %xmm1
        subsd   8(%rax), %xmm1          /* NL = SL - uL */
        movsd   %xmm1, 304(%rsp)

        movsd   120(%rsp), %xmm2        /* FR0 = rhoR*uR */
        mulsd   %xmm0, %xmm2
        movsd   80(%rsp), %xmm3         /* FL0 = rhoL*uL */
        mulsd   %xmm1, %xmm3
        subsd   %xmm3, %xmm2
        addsd   32(%rax), %xmm2         /* + pL */
        subsd   32(%r11), %xmm2         /* - pR */

        movsd   0(%r11), %xmm3
        mulsd   %xmm0, %xmm3            /* rhoR*NR */
        movsd   0(%rax), %xmm4
        mulsd   %xmm1, %xmm4            /* rhoL*NL */
        subsd   %xmm4, %xmm3            /* denominator */

        divsd   %xmm3, %xmm2            /* q* */
        movsd   %xmm2, 288(%rsp)

        /* D_L = SL - q*, D_R = SR - q* */
        movsd   256(%rsp), %xmm3
        subsd   %xmm2, %xmm3
        movsd   %xmm3, 320(%rsp)
        movsd   264(%rsp), %xmm4
        subsd   %xmm2, %xmm4
        movsd   %xmm4, 328(%rsp)

        /* p* = rhoL*NL*(q* - uL) + pL */
        movsd   0(%rax), %xmm5
        mulsd   304(%rsp), %xmm5
        movsd   288(%rsp), %xmm6
        subsd   8(%rax), %xmm6
        mulsd   %xmm6, %xmm5
        addsd   32(%rax), %xmm5
        movsd   %xmm5, 296(%rsp)

        /* U*_L and U*_R */
        USTAR   %rax, 304, 320, 272, 160
        USTAR   %r11, 312, 328, 280, 200

        /* select HLLE (hybrid and shock flag) or HLLC */
        mov     (%r15,%rbx,8), %rcx     /* shock[f]   (cell f-1) */
        mov     8(%r15,%rbx,8), %rdx    /* shock[f+1] (cell f)   */
        or      %rdx, %rcx
        test    %r10, %r10
        jz      hllc_sel
        test    %rcx, %rcx
        jnz     hlle_sel

hllc_sel:
        movsd   256(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm0            /* SL >= 0 -> F_L */
        jae     take_FL
        movsd   288(%rsp), %xmm0
        comisd  %xmm1, %xmm0            /* q* >= 0 -> F_L + SL(U*L-UL) */
        jae     hllc_left
        movsd   264(%rsp), %xmm0
        comisd  %xmm1, %xmm0            /* SR >= 0 -> F_R + SR(U*R-UR) */
        jae     hllc_right
        jmp     take_FR

hlle_sel:
        movsd   256(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm0            /* SL > 0 -> F_L */
        ja      take_FL
        movsd   264(%rsp), %xmm0
        comisd  %xmm0, %xmm1            /* 0 > SR -> F_R */
        ja      take_FR
        xor     %ecx, %ecx
hlle_loop:
        movsd   264(%rsp), %xmm0
        mulsd   80(%rsp,%rcx,8), %xmm0  /* SR*FL */
        movsd   256(%rsp), %xmm1
        mulsd   120(%rsp,%rcx,8), %xmm1 /* SL*FR */
        subsd   %xmm1, %xmm0
        movsd   40(%rsp,%rcx,8), %xmm2  /* UR */
        subsd   0(%rsp,%rcx,8), %xmm2   /* UR - UL */
        movsd   264(%rsp), %xmm3
        mulsd   256(%rsp), %xmm3        /* SR*SL */
        mulsd   %xmm3, %xmm2
        addsd   %xmm2, %xmm0
        movsd   264(%rsp), %xmm3
        subsd   256(%rsp), %xmm3        /* SR - SL */
        divsd   %xmm3, %xmm0
        movsd   %xmm0, 336(%rsp,%rcx,8)
        add     $1, %rcx
        cmp     $5, %rcx
        jb      hlle_loop
        jmp     store_out

take_FL:
        xor     %ecx, %ecx
tfl_loop:
        movsd   80(%rsp,%rcx,8), %xmm0
        movsd   %xmm0, 336(%rsp,%rcx,8)
        add     $1, %rcx
        cmp     $5, %rcx
        jb      tfl_loop
        jmp     store_out

take_FR:
        xor     %ecx, %ecx
tfr_loop:
        movsd   120(%rsp,%rcx,8), %xmm0
        movsd   %xmm0, 336(%rsp,%rcx,8)
        add     $1, %rcx
        cmp     $5, %rcx
        jb      tfr_loop
        jmp     store_out

hllc_left:
        xor     %ecx, %ecx
hl_loop:
        movsd   160(%rsp,%rcx,8), %xmm0 /* U*L */
        subsd   0(%rsp,%rcx,8), %xmm0   /* - UL */
        mulsd   256(%rsp), %xmm0        /* * SL */
        addsd   80(%rsp,%rcx,8), %xmm0  /* + FL */
        movsd   %xmm0, 336(%rsp,%rcx,8)
        add     $1, %rcx
        cmp     $5, %rcx
        jb      hl_loop
        jmp     store_out

hllc_right:
        xor     %ecx, %ecx
hr_loop:
        movsd   200(%rsp,%rcx,8), %xmm0 /* U*R */
        subsd   40(%rsp,%rcx,8), %xmm0  /* - UR */
        mulsd   264(%rsp), %xmm0        /* * SR */
        addsd   120(%rsp,%rcx,8), %xmm0 /* + FR */
        movsd   %xmm0, 336(%rsp,%rcx,8)
        add     $1, %rcx
        cmp     $5, %rcx
        jb      hr_loop
        jmp     store_out

store_out:
        xor     %ecx, %ecx
so_loop:
        movsd   336(%rsp,%rcx,8), %xmm0
        movsd   %xmm0, (%r8,%rcx,8)
        add     $1, %rcx
        cmp     $5, %rcx
        jb      so_loop

next_face:
        add     $1, %rbx
        jmp     face_loop

zero_face:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%r8)
        movsd   %xmm0, 8(%r8)
        movsd   %xmm0, 16(%r8)
        movsd   %xmm0, 24(%r8)
        movsd   %xmm0, 32(%r8)
        jmp     next_face

done:
        add     $520, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   spark_riemann, .-spark_riemann

        .section .note.GNU-stack,"",@progbits
