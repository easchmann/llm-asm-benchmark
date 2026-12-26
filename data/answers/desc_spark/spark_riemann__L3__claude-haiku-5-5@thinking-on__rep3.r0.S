/* HLLC / HLLE Riemann solver for spark_riemann
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny, double *flux)
 * SysV AMD64 ABI, GNU as, AT&T syntax. Scalar SSE2 only, no calls.
 */

        .section .rodata
        .align 8
.Lhalf:
        .double 0.5

        .text

/* ---- scratch frame offsets (bytes from %rsp) ---- */
        .equ FLA,   0      /* physical flux left,   5 doubles */
        .equ FRA,   40     /* physical flux right,  5 doubles */
        .equ ULA,   80     /* conserved left,       5 doubles */
        .equ URA,   120    /* conserved right,      5 doubles */
        .equ CSL,   160    /* sound speed left  */
        .equ CSR,   168    /* sound speed right */
        .equ ENL,   176    /* total energy left  */
        .equ ENR,   184    /* total energy right */
        .equ SLW,   192    /* wave speed SL */
        .equ SRW,   200    /* wave speed SR */
        .equ TINYS, 208    /* tiny */
        .equ SHFL,  216    /* shock[f]   (cell f-1) */
        .equ SHFR,  224    /* shock[f+1] (cell f)   */
        .equ QS,    232    /* contact speed */
        .equ PS,    240    /* contact pressure */

/* Compute physical flux, conserved vector, sound speed and energy for one side.
 * BASE : register holding pointer to the 7-double state
 * FO   : frame offset of physical flux (5 doubles)
 * CO   : frame offset of conserved vector (5 doubles)
 * CS   : frame offset of sound speed
 * ES   : frame offset of total energy
 */
        .macro SIDE BASE, FO, CO, CS, ES
        movsd   8(\BASE), %xmm1          /* u */
        movsd   16(\BASE), %xmm2         /* v */
        movsd   24(\BASE), %xmm3         /* w */
        movapd  %xmm1, %xmm4
        mulsd   %xmm4, %xmm4             /* u^2 */
        movapd  %xmm2, %xmm5
        mulsd   %xmm5, %xmm5             /* v^2 */
        addsd   %xmm5, %xmm4
        movapd  %xmm3, %xmm5
        mulsd   %xmm5, %xmm5             /* w^2 */
        addsd   %xmm5, %xmm4
        movsd   0(\BASE), %xmm0          /* rho */
        mulsd   %xmm0, %xmm4             /* rho*|u|^2 */
        mulsd   .Lhalf(%rip), %xmm4      /* kinetic energy */
        addsd   48(\BASE), %xmm4         /* + internal energy -> E */
        movsd   %xmm4, \ES(%rsp)
        movsd   40(\BASE), %xmm5         /* gamma */
        mulsd   32(\BASE), %xmm5         /* gamma*p */
        divsd   %xmm0, %xmm5             /* gamma*p/rho */
        sqrtsd  %xmm5, %xmm5
        movsd   %xmm5, \CS(%rsp)
        /* conserved vector */
        movsd   %xmm0, \CO(%rsp)
        movapd  %xmm0, %xmm5
        mulsd   %xmm1, %xmm5             /* rho*u */
        movsd   %xmm5, \CO+8(%rsp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm2, %xmm6             /* rho*v */
        movsd   %xmm6, \CO+16(%rsp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm3, %xmm6             /* rho*w */
        movsd   %xmm6, \CO+24(%rsp)
        movsd   %xmm4, \CO+32(%rsp)      /* E */
        /* physical flux */
        movsd   %xmm5, \FO(%rsp)         /* rho*u */
        movapd  %xmm5, %xmm6
        mulsd   %xmm1, %xmm6             /* rho*u*u */
        addsd   32(\BASE), %xmm6         /* + p */
        movsd   %xmm6, \FO+8(%rsp)
        movapd  %xmm5, %xmm6
        mulsd   %xmm2, %xmm6             /* rho*u*v */
        movsd   %xmm6, \FO+16(%rsp)
        movapd  %xmm5, %xmm6
        mulsd   %xmm3, %xmm6             /* rho*u*w */
        movsd   %xmm6, \FO+24(%rsp)
        movapd  %xmm4, %xmm6
        addsd   32(\BASE), %xmm6         /* E + p */
        mulsd   %xmm1, %xmm6             /* (E+p)*u */
        movsd   %xmm6, \FO+32(%rsp)
        .endm

/* Star state flux on the chosen side.
 * BASE : state pointer of chosen side
 * SLOT : frame offset of S (SL or SR)
 * FA   : physical flux array of chosen side
 * UA   : conserved array of chosen side
 * ES   : energy slot of chosen side
 * Writes 5 values to (%r9).
 */
        .macro STAR BASE, SLOT, FA, UA, ES
        movsd   \SLOT(%rsp), %xmm11      /* S */
        movsd   8(\BASE), %xmm1          /* u */
        movapd  %xmm11, %xmm2
        subsd   %xmm1, %xmm2             /* S-u */
        movapd  %xmm11, %xmm3
        subsd   QS(%rsp), %xmm3          /* S-qs */
        movapd  %xmm2, %xmm4
        divsd   %xmm3, %xmm4             /* r = (S-u)/(S-qs) */
        movsd   0(\BASE), %xmm5
        mulsd   %xmm4, %xmm5             /* s0 = rho*r */
        movapd  %xmm5, %xmm6
        mulsd   QS(%rsp), %xmm6          /* s1 = rho*r*qs */
        movapd  %xmm5, %xmm7
        mulsd   16(\BASE), %xmm7         /* s2 = rho*r*v */
        movapd  %xmm5, %xmm12
        mulsd   24(\BASE), %xmm12        /* s3 = rho*r*w */
        movsd   \ES(%rsp), %xmm8
        mulsd   %xmm4, %xmm8             /* E*r */
        movsd   PS(%rsp), %xmm9
        mulsd   QS(%rsp), %xmm9          /* ps*qs */
        movsd   32(\BASE), %xmm10
        mulsd   %xmm1, %xmm10            /* p*u */
        subsd   %xmm10, %xmm9
        divsd   %xmm3, %xmm9             /* (ps*qs - p*u)/(S-qs) */
        addsd   %xmm9, %xmm8             /* s4 */
        /* flux = F + S*(star - U) */
        movapd  %xmm5, %xmm10
        subsd   \UA(%rsp), %xmm10
        mulsd   %xmm11, %xmm10
        addsd   \FA(%rsp), %xmm10
        movsd   %xmm10, 0(%r9)
        movapd  %xmm6, %xmm10
        subsd   \UA+8(%rsp), %xmm10
        mulsd   %xmm11, %xmm10
        addsd   \FA+8(%rsp), %xmm10
        movsd   %xmm10, 8(%r9)
        movapd  %xmm7, %xmm10
        subsd   \UA+16(%rsp), %xmm10
        mulsd   %xmm11, %xmm10
        addsd   \FA+16(%rsp), %xmm10
        movsd   %xmm10, 16(%r9)
        movapd  %xmm12, %xmm10
        subsd   \UA+24(%rsp), %xmm10
        mulsd   %xmm11, %xmm10
        addsd   \FA+24(%rsp), %xmm10
        movsd   %xmm10, 24(%r9)
        movapd  %xmm8, %xmm10
        subsd   \UA+32(%rsp), %xmm10
        mulsd   %xmm11, %xmm10
        addsd   \FA+32(%rsp), %xmm10
        movsd   %xmm10, 32(%r9)
        .endm

/* Zero check: if 0 < x < tiny (xmm7 = tiny) jump to .Lzero */
        .macro CHKTINY MEM
        movsd   \MEM, %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0             /* x > 0 ? */
        jbe     1f
        ucomisd %xmm0, %xmm7             /* tiny > x ? */
        ja      .Lzero
1:
        .endm

        .globl  spark_riemann
        .type   spark_riemann, @function
spark_riemann:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $256, %rsp

        mov     %rdi, %r12               /* n */
        mov     %rsi, %r13               /* qm */
        mov     %rdx, %r14               /* qp */
        mov     %rcx, %r15               /* shock */
        mov     %r8,  %rbp               /* hybrid */
        mov     %r9,  %rbx               /* flux */
        movsd   %xmm0, TINYS(%rsp)       /* tiny */

        xor     %edi, %edi               /* f = 0 */

.Lloop:
        cmp     %r12, %rdi
        jg      .Ldone

        mov     %rdi, %rax
        shl     $3, %rax
        sub     %rdi, %rax               /* rax = 7f */
        lea     (%r14, %rax, 8), %r10    /* left state  = qp + 56f  (cell f-1 right face) */
        lea     56(%r13, %rax, 8), %r11  /* right state = qm + 56(f+1) (cell f left face) */

        mov     %rdi, %r9
        shl     $2, %r9
        add     %rdi, %r9                /* 5f */
        lea     (%rbx, %r9, 8), %r9      /* dst = flux + 5f doubles */

        mov     (%r15, %rdi, 8), %rax
        mov     %rax, SHFL(%rsp)         /* shock[f]   */
        mov     8(%r15, %rdi, 8), %rax
        mov     %rax, SHFR(%rsp)         /* shock[f+1] */

        movsd   TINYS(%rsp), %xmm7

        /* zero-flux check on densities and pressures */
        CHKTINY 0(%r10)
        CHKTINY 0(%r11)
        CHKTINY 32(%r10)
        CHKTINY 32(%r11)

        /* per-side quantities */
        SIDE    %r10, FLA, ULA, CSL, ENL
        SIDE    %r11, FRA, URA, CSR, ENR

        /* wave speeds */
        movsd   8(%r10), %xmm0
        subsd   CSL(%rsp), %xmm0
        movsd   8(%r11), %xmm1
        subsd   CSR(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, SLW(%rsp)         /* SL */

        movsd   8(%r10), %xmm0
        addsd   CSL(%rsp), %xmm0
        movsd   8(%r11), %xmm1
        addsd   CSR(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, SRW(%rsp)         /* SR */

        /* HLLE for shocked faces when hybrid != 0 */
        test    %rbp, %rbp
        jz      .Lhllc
        mov     SHFL(%rsp), %rax
        or      SHFR(%rsp), %rax
        jz      .Lhllc

        xorpd   %xmm8, %xmm8
        movsd   SLW(%rsp), %xmm0
        ucomisd %xmm8, %xmm0             /* SL > 0 ? */
        ja      .Lcopy_FL
        movsd   SRW(%rsp), %xmm1
        ucomisd %xmm8, %xmm1             /* SR < 0 ? */
        jb      .Lcopy_FR

        xor     %ecx, %ecx
.Lhlle_loop:
        movsd   SRW(%rsp), %xmm0
        mulsd   FLA(%rsp, %rcx, 8), %xmm0    /* SR*FL */
        movsd   SLW(%rsp), %xmm1
        mulsd   FRA(%rsp, %rcx, 8), %xmm1    /* SL*FR */
        subsd   %xmm1, %xmm0
        movsd   URA(%rsp, %rcx, 8), %xmm2
        subsd   ULA(%rsp, %rcx, 8), %xmm2    /* UR-UL */
        movsd   SRW(%rsp), %xmm3
        mulsd   SLW(%rsp), %xmm3             /* SR*SL */
        mulsd   %xmm3, %xmm2
        addsd   %xmm2, %xmm0
        movsd   SRW(%rsp), %xmm4
        subsd   SLW(%rsp), %xmm4             /* SR-SL */
        divsd   %xmm4, %xmm0
        movsd   %xmm0, (%r9, %rcx, 8)
        inc     %rcx
        cmp     $5, %rcx
        jb      .Lhlle_loop
        jmp     .Lnext

        /* HLLC */
.Lhllc:
        xorpd   %xmm8, %xmm8
        movsd   SLW(%rsp), %xmm0
        ucomisd %xmm8, %xmm0             /* SL >= 0 ? */
        jae     .Lcopy_FL

        /* qs = (rhoR uR (SR-uR) - rhoL uL (SL-uL) + pL - pR) / (rhoR (SR-uR) - rhoL (SL-uL)) */
        movsd   SRW(%rsp), %xmm0
        subsd   8(%r11), %xmm0           /* A = SR-uR */
        movsd   0(%r11), %xmm1
        mulsd   %xmm0, %xmm1             /* rhoR*A */
        movapd  %xmm1, %xmm2
        mulsd   8(%r11), %xmm2           /* rhoR*uR*A */
        movsd   SLW(%rsp), %xmm3
        subsd   8(%r10), %xmm3           /* B = SL-uL */
        movsd   0(%r10), %xmm4
        mulsd   %xmm3, %xmm4             /* rhoL*B */
        movapd  %xmm4, %xmm5
        mulsd   8(%r10), %xmm5           /* rhoL*uL*B */
        subsd   %xmm5, %xmm2
        addsd   32(%r10), %xmm2
        subsd   32(%r11), %xmm2          /* numerator */
        subsd   %xmm4, %xmm1             /* denominator */
        divsd   %xmm1, %xmm2             /* qs */
        movsd   %xmm2, QS(%rsp)

        /* ps = rhoL*B*(qs-uL) + pL */
        movsd   %xmm2, %xmm6
        subsd   8(%r10), %xmm6
        mulsd   %xmm4, %xmm6
        addsd   32(%r10), %xmm6
        movsd   %xmm6, PS(%rsp)

        ucomisd %xmm8, %xmm2             /* qs >= 0 ? */
        jae     .Lstar_L
        movsd   SRW(%rsp), %xmm0
        ucomisd %xmm8, %xmm0             /* SR >= 0 ? */
        jae     .Lstar_R
        jmp     .Lcopy_FR

.Lstar_L:
        STAR    %r10, SLW, FLA, ULA, ENL
        jmp     .Lnext

.Lstar_R:
        STAR    %r11, SRW, FRA, URA, ENR
        jmp     .Lnext

.Lcopy_FL:
        xor     %ecx, %ecx
.Lcpl:
        movsd   FLA(%rsp, %rcx, 8), %xmm0
        movsd   %xmm0, (%r9, %rcx, 8)
        inc     %rcx
        cmp     $5, %rcx
        jb      .Lcpl
        jmp     .Lnext

.Lcopy_FR:
        xor     %ecx, %ecx
.Lcpr:
        movsd   FRA(%rsp, %rcx, 8), %xmm0
        movsd   %xmm0, (%r9, %rcx, 8)
        inc     %rcx
        cmp     $5, %rcx
        jb      .Lcpr
        jmp     .Lnext

.Lzero:
        xorpd   %xmm0, %xmm0
        xor     %ecx, %ecx
.Lzl:
        movsd   %xmm0, (%r9, %rcx, 8)
        inc     %rcx
        cmp     $5, %rcx
        jb      .Lzl
        /* fall through */

.Lnext:
        inc     %rdi
        jmp     .Lloop

.Ldone:
        add     $256, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   spark_riemann, .-spark_riemann

        .section .note.GNU-stack, "", @progbits
