/* x86-64 AT&T syntax, SysV ABI, SSE2 only.
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid, double tiny,
 *                     double *flux)
 *
 * Arg mapping (SysV):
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
        .type spark_riemann, @function

/* stack frame local slot offsets (bytes), relative to rsp after sub */
.equ RHO_L,   0
.equ U_L,     8
.equ V_L,    16
.equ W_L,    24
.equ P_L,    32
.equ GAMMA_L,40
.equ EPS_L,  48
.equ RHO_R,  56
.equ U_R,    64
.equ V_R,    72
.equ W_R,    80
.equ P_R,    88
.equ GAMMA_R,96
.equ EPS_R, 104
.equ C_L,   112
.equ C_R,   120
.equ S_L,   128
.equ S_R,   136
.equ E_L,   144
.equ E_R,   152
.equ FL0,   160
.equ FL1,   168
.equ FL2,   176
.equ FL3,   184
.equ FL4,   192
.equ FR0,   200
.equ FR1,   208
.equ FR2,   216
.equ FR3,   224
.equ FR4,   232
.equ UL0,   240
.equ UL1,   248
.equ UL2,   256
.equ UL3,   264
.equ UL4,   272
.equ UR0,   280
.equ UR1,   288
.equ UR2,   296
.equ UR3,   304
.equ UR4,   312
.equ QSTAR, 320
.equ PSTAR, 328
.equ NL,    336
.equ NR,    344
.equ DL,    352
.equ DR,    360
.equ UST0,  368
.equ UST1,  376
.equ UST2,  384
.equ UST3,  392
.equ UST4,  400
.equ RES0,  408
.equ RES1,  416
.equ RES2,  424
.equ RES3,  432
.equ RES4,  440
.equ FRAME_SIZE, 448

spark_riemann:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $FRAME_SIZE, %rsp

        mov     %rdi, %r12          /* n */
        mov     %rsi, %r13          /* qm */
        mov     %rdx, %r14          /* qp */
        mov     %rcx, %r15          /* shock */
        mov     %r9,  %rbx          /* flux */
        /* r8 = hybrid, unchanged */
        movapd  %xmm0, %xmm15       /* tiny */

        mov     $0x3FE0000000000000, %rax
        movq    %rax, %xmm14        /* xmm14 = 0.5 */

        xor     %r10, %r10          /* f = 0 */

loop_start:
        cmp     %r12, %r10
        jg      loop_end

        /* addresses */
        imul    $56, %r10, %r11
        lea     (%r14,%r11), %rax      /* pL */
        lea     56(%r13,%r11), %rdx    /* pR */
        imul    $40, %r10, %r9
        add     %rbx, %r9               /* flux face addr */

        /* load L state */
        movsd   (%rax),  %xmm0
        movsd   %xmm0, RHO_L(%rsp)
        movsd   8(%rax), %xmm0
        movsd   %xmm0, U_L(%rsp)
        movsd   16(%rax), %xmm0
        movsd   %xmm0, V_L(%rsp)
        movsd   24(%rax), %xmm0
        movsd   %xmm0, W_L(%rsp)
        movsd   32(%rax), %xmm0
        movsd   %xmm0, P_L(%rsp)
        movsd   40(%rax), %xmm0
        movsd   %xmm0, GAMMA_L(%rsp)
        movsd   48(%rax), %xmm0
        movsd   %xmm0, EPS_L(%rsp)

        /* load R state */
        movsd   (%rdx),  %xmm0
        movsd   %xmm0, RHO_R(%rsp)
        movsd   8(%rdx), %xmm0
        movsd   %xmm0, U_R(%rsp)
        movsd   16(%rdx), %xmm0
        movsd   %xmm0, V_R(%rsp)
        movsd   24(%rdx), %xmm0
        movsd   %xmm0, W_R(%rsp)
        movsd   32(%rdx), %xmm0
        movsd   %xmm0, P_R(%rsp)
        movsd   40(%rdx), %xmm0
        movsd   %xmm0, GAMMA_R(%rsp)
        movsd   48(%rdx), %xmm0
        movsd   %xmm0, EPS_R(%rsp)

        /* validity checks: if rho or p < tiny on either side -> zero flux */
        comisd  RHO_L(%rsp), %xmm15
        ja      invalid_face
        comisd  P_L(%rsp), %xmm15
        ja      invalid_face
        comisd  RHO_R(%rsp), %xmm15
        ja      invalid_face
        comisd  P_R(%rsp), %xmm15
        ja      invalid_face

        /* sound speeds */
        movsd   GAMMA_L(%rsp), %xmm0
        mulsd   P_L(%rsp), %xmm0
        movsd   RHO_L(%rsp), %xmm1
        divsd   %xmm1, %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, C_L(%rsp)

        movsd   GAMMA_R(%rsp), %xmm0
        mulsd   P_R(%rsp), %xmm0
        movsd   RHO_R(%rsp), %xmm1
        divsd   %xmm1, %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, C_R(%rsp)

        /* S_L, S_R */
        movsd   U_L(%rsp), %xmm0
        subsd   C_L(%rsp), %xmm0
        movsd   U_R(%rsp), %xmm1
        subsd   C_R(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, S_L(%rsp)

        movsd   U_L(%rsp), %xmm0
        addsd   C_L(%rsp), %xmm0
        movsd   U_R(%rsp), %xmm1
        addsd   C_R(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, S_R(%rsp)

        /* E_L, E_R */
        movsd   U_L(%rsp), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   V_L(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   W_L(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   RHO_L(%rsp), %xmm0
        mulsd   %xmm14, %xmm0
        addsd   EPS_L(%rsp), %xmm0
        movsd   %xmm0, E_L(%rsp)

        movsd   U_R(%rsp), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   V_R(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   W_R(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   RHO_R(%rsp), %xmm0
        mulsd   %xmm14, %xmm0
        addsd   EPS_R(%rsp), %xmm0
        movsd   %xmm0, E_R(%rsp)

        /* F_L, U_L */
        movsd   RHO_L(%rsp), %xmm0
        mulsd   U_L(%rsp), %xmm0
        movsd   %xmm0, FL0(%rsp)
        movsd   %xmm0, UL1(%rsp)

        movsd   %xmm0, %xmm1
        mulsd   U_L(%rsp), %xmm1
        addsd   P_L(%rsp), %xmm1
        movsd   %xmm1, FL1(%rsp)

        movsd   %xmm0, %xmm1
        mulsd   V_L(%rsp), %xmm1
        movsd   %xmm1, FL2(%rsp)

        movsd   %xmm0, %xmm1
        mulsd   W_L(%rsp), %xmm1
        movsd   %xmm1, FL3(%rsp)

        movsd   E_L(%rsp), %xmm1
        addsd   P_L(%rsp), %xmm1
        mulsd   U_L(%rsp), %xmm1
        movsd   %xmm1, FL4(%rsp)

        movsd   RHO_L(%rsp), %xmm0
        movsd   %xmm0, UL0(%rsp)
        movsd   RHO_L(%rsp), %xmm0
        mulsd   V_L(%rsp), %xmm0
        movsd   %xmm0, UL2(%rsp)
        movsd   RHO_L(%rsp), %xmm0
        mulsd   W_L(%rsp), %xmm0
        movsd   %xmm0, UL3(%rsp)
        movsd   E_L(%rsp), %xmm0
        movsd   %xmm0, UL4(%rsp)

        /* F_R, U_R */
        movsd   RHO_R(%rsp), %xmm0
        mulsd   U_R(%rsp), %xmm0
        movsd   %xmm0, FR0(%rsp)
        movsd   %xmm0, UR1(%rsp)

        movsd   %xmm0, %xmm1
        mulsd   U_R(%rsp), %xmm1
        addsd   P_R(%rsp), %xmm1
        movsd   %xmm1, FR1(%rsp)

        movsd   %xmm0, %xmm1
        mulsd   V_R(%rsp), %xmm1
        movsd   %xmm1, FR2(%rsp)

        movsd   %xmm0, %xmm1
        mulsd   W_R(%rsp), %xmm1
        movsd   %xmm1, FR3(%rsp)

        movsd   E_R(%rsp), %xmm1
        addsd   P_R(%rsp), %xmm1
        mulsd   U_R(%rsp), %xmm1
        movsd   %xmm1, FR4(%rsp)

        movsd   RHO_R(%rsp), %xmm0
        movsd   %xmm0, UR0(%rsp)
        movsd   RHO_R(%rsp), %xmm0
        mulsd   V_R(%rsp), %xmm0
        movsd   %xmm0, UR2(%rsp)
        movsd   RHO_R(%rsp), %xmm0
        mulsd   W_R(%rsp), %xmm0
        movsd   %xmm0, UR3(%rsp)
        movsd   E_R(%rsp), %xmm0
        movsd   %xmm0, UR4(%rsp)

        /* shock flags */
        imul    $8, %r10, %r11
        mov     (%r15,%r11), %rax       /* shock[f]   */
        mov     8(%r15,%r11), %rdx      /* shock[f+1] */

        test    %r8, %r8
        jz      do_hllc
        or      %rdx, %rax
        jnz     do_hlle
        jmp     do_hllc

/* ---------------- HLLE ---------------- */
do_hlle:
        pxor    %xmm1, %xmm1
        comisd  S_L(%rsp), %xmm1
        jb      hlle_FL                 /* 0 < S_L -> S_L > 0 */
        comisd  S_R(%rsp), %xmm1
        ja      hlle_FR                 /* 0 > S_R -> S_R < 0 */

        movsd   S_R(%rsp), %xmm10
        movsd   S_L(%rsp), %xmm11
        movsd   %xmm10, %xmm12
        mulsd   %xmm11, %xmm12          /* S_R*S_L */
        movsd   %xmm10, %xmm13
        subsd   %xmm11, %xmm13          /* S_R-S_L */

        movsd   FL0(%rsp), %xmm0
        mulsd   %xmm10, %xmm0
        movsd   FR0(%rsp), %xmm1
        mulsd   %xmm11, %xmm1
        subsd   %xmm1, %xmm0
        movsd   UR0(%rsp), %xmm1
        subsd   UL0(%rsp), %xmm1
        mulsd   %xmm12, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm13, %xmm0
        movsd   %xmm0, RES0(%rsp)

        movsd   FL1(%rsp), %xmm0
        mulsd   %xmm10, %xmm0
        movsd   FR1(%rsp), %xmm1
        mulsd   %xmm11, %xmm1
        subsd   %xmm1, %xmm0
        movsd   UR1(%rsp), %xmm1
        subsd   UL1(%rsp), %xmm1
        mulsd   %xmm12, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm13, %xmm0
        movsd   %xmm0, RES1(%rsp)

        movsd   FL2(%rsp), %xmm0
        mulsd   %xmm10, %xmm0
        movsd   FR2(%rsp), %xmm1
        mulsd   %xmm11, %xmm1
        subsd   %xmm1, %xmm0
        movsd   UR2(%rsp), %xmm1
        subsd   UL2(%rsp), %xmm1
        mulsd   %xmm12, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm13, %xmm0
        movsd   %xmm0, RES2(%rsp)

        movsd   FL3(%rsp), %xmm0
        mulsd   %xmm10, %xmm0
        movsd   FR3(%rsp), %xmm1
        mulsd   %xmm11, %xmm1
        subsd   %xmm1, %xmm0
        movsd   UR3(%rsp), %xmm1
        subsd   UL3(%rsp), %xmm1
        mulsd   %xmm12, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm13, %xmm0
        movsd   %xmm0, RES3(%rsp)

        movsd   FL4(%rsp), %xmm0
        mulsd   %xmm10, %xmm0
        movsd   FR4(%rsp), %xmm1
        mulsd   %xmm11, %xmm1
        subsd   %xmm1, %xmm0
        movsd   UR4(%rsp), %xmm1
        subsd   UL4(%rsp), %xmm1
        mulsd   %xmm12, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm13, %xmm0
        movsd   %xmm0, RES4(%rsp)
        jmp     store_result

hlle_FL:
        movsd   FL0(%rsp), %xmm0
        movsd   %xmm0, RES0(%rsp)
        movsd   FL1(%rsp), %xmm0
        movsd   %xmm0, RES1(%rsp)
        movsd   FL2(%rsp), %xmm0
        movsd   %xmm0, RES2(%rsp)
        movsd   FL3(%rsp), %xmm0
        movsd   %xmm0, RES3(%rsp)
        movsd   FL4(%rsp), %xmm0
        movsd   %xmm0, RES4(%rsp)
        jmp     store_result

hlle_FR:
        movsd   FR0(%rsp), %xmm0
        movsd   %xmm0, RES0(%rsp)
        movsd   FR1(%rsp), %xmm0
        movsd   %xmm0, RES1(%rsp)
        movsd   FR2(%rsp), %xmm0
        movsd   %xmm0, RES2(%rsp)
        movsd   FR3(%rsp), %xmm0
        movsd   %xmm0, RES3(%rsp)
        movsd   FR4(%rsp), %xmm0
        movsd   %xmm0, RES4(%rsp)
        jmp     store_result

/* ---------------- HLLC ---------------- */
do_hllc:
        pxor    %xmm1, %xmm1
        comisd  S_L(%rsp), %xmm1
        jbe     hllc_FL                 /* 0 <= S_L -> S_L >= 0 */

        movsd   S_R(%rsp), %xmm0
        subsd   U_R(%rsp), %xmm0        /* N_R */
        movsd   %xmm0, NR(%rsp)
        movsd   S_L(%rsp), %xmm1
        subsd   U_L(%rsp), %xmm1        /* N_L */
        movsd   %xmm1, NL(%rsp)

        movsd   RHO_R(%rsp), %xmm2
        mulsd   U_R(%rsp), %xmm2
        mulsd   %xmm0, %xmm2             /* rho_R*u_R*N_R */
        movsd   RHO_L(%rsp), %xmm3
        mulsd   U_L(%rsp), %xmm3
        mulsd   %xmm1, %xmm3              /* rho_L*u_L*N_L */
        subsd   %xmm3, %xmm2
        movsd   P_L(%rsp), %xmm3
        addsd   %xmm3, %xmm2
        movsd   P_R(%rsp), %xmm3
        subsd   %xmm3, %xmm2              /* numerator */

        movsd   RHO_R(%rsp), %xmm3
        mulsd   %xmm0, %xmm3               /* rho_R*N_R */
        movsd   RHO_L(%rsp), %xmm4
        mulsd   %xmm1, %xmm4                /* rho_L*N_L */
        subsd   %xmm4, %xmm3                 /* denom */

        divsd   %xmm3, %xmm2                 /* qstar */
        movsd   %xmm2, QSTAR(%rsp)

        movsd   S_L(%rsp), %xmm0
        subsd   %xmm2, %xmm0
        movsd   %xmm0, DL(%rsp)
        movsd   S_R(%rsp), %xmm0
        subsd   %xmm2, %xmm0
        movsd   %xmm0, DR(%rsp)

        movsd   QSTAR(%rsp), %xmm0
        subsd   U_L(%rsp), %xmm0
        movsd   RHO_L(%rsp), %xmm1
        mulsd   NL(%rsp), %xmm1
        mulsd   %xmm1, %xmm0
        addsd   P_L(%rsp), %xmm0
        movsd   %xmm0, PSTAR(%rsp)

        pxor    %xmm1, %xmm1
        comisd  QSTAR(%rsp), %xmm1
        jbe     hllc_starL              /* 0 <= qstar */
        comisd  S_R(%rsp), %xmm1
        jbe     hllc_starR              /* 0 <= S_R   */
        jmp     hllc_FR

hllc_starL:
        movsd   RHO_L(%rsp), %xmm0
        mulsd   NL(%rsp), %xmm0
        divsd   DL(%rsp), %xmm0         /* coefL */
        movsd   %xmm0, UST0(%rsp)
        movsd   %xmm0, %xmm1
        mulsd   QSTAR(%rsp), %xmm1
        movsd   %xmm1, UST1(%rsp)
        movsd   %xmm0, %xmm1
        mulsd   V_L(%rsp), %xmm1
        movsd   %xmm1, UST2(%rsp)
        movsd   %xmm0, %xmm1
        mulsd   W_L(%rsp), %xmm1
        movsd   %xmm1, UST3(%rsp)

        movsd   E_L(%rsp), %xmm1
        mulsd   NL(%rsp), %xmm1
        movsd   PSTAR(%rsp), %xmm2
        mulsd   QSTAR(%rsp), %xmm2
        addsd   %xmm2, %xmm1
        movsd   P_L(%rsp), %xmm2
        mulsd   U_L(%rsp), %xmm2
        subsd   %xmm2, %xmm1
        divsd   DL(%rsp), %xmm1
        movsd   %xmm1, UST4(%rsp)

        movsd   S_L(%rsp), %xmm5
        movsd   UST0(%rsp), %xmm0
        subsd   UL0(%rsp), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   FL0(%rsp), %xmm0
        movsd   %xmm0, RES0(%rsp)

        movsd   UST1(%rsp), %xmm0
        subsd   UL1(%rsp), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   FL1(%rsp), %xmm0
        movsd   %xmm0, RES1(%rsp)

        movsd   UST2(%rsp), %xmm0
        subsd   UL2(%rsp), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   FL2(%rsp), %xmm0
        movsd   %xmm0, RES2(%rsp)

        movsd   UST3(%rsp), %xmm0
        subsd   UL3(%rsp), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   FL3(%rsp), %xmm0
        movsd   %xmm0, RES3(%rsp)

        movsd   UST4(%rsp), %xmm0
        subsd   UL4(%rsp), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   FL4(%rsp), %xmm0
        movsd   %xmm0, RES4(%rsp)
        jmp     store_result

hllc_starR:
        movsd   RHO_R(%rsp), %xmm0
        mulsd   NR(%rsp), %xmm0
        divsd   DR(%rsp), %xmm0         /* coefR */
        movsd   %xmm0, UST0(%rsp)
        movsd   %xmm0, %xmm1
        mulsd   QSTAR(%rsp), %xmm1
        movsd   %xmm1, UST1(%rsp)
        movsd   %xmm0, %xmm1
        mulsd   V_R(%rsp), %xmm1
        movsd   %xmm1, UST2(%rsp)
        movsd   %xmm0, %xmm1
        mulsd   W_R(%rsp), %xmm1
        movsd   %xmm1, UST3(%rsp)

        movsd   E_R(%rsp), %xmm1
        mulsd   NR(%rsp), %xmm1
        movsd   PSTAR(%rsp), %xmm2
        mulsd   QSTAR(%rsp), %xmm2
        addsd   %xmm2, %xmm1
        movsd   P_R(%rsp), %xmm2
        mulsd   U_R(%rsp), %xmm2
        subsd   %xmm2, %xmm1
        divsd   DR(%rsp), %xmm1
        movsd   %xmm1, UST4(%rsp)

        movsd   S_R(%rsp), %xmm5
        movsd   UST0(%rsp), %xmm0
        subsd   UR0(%rsp), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   FR0(%rsp), %xmm0
        movsd   %xmm0, RES0(%rsp)

        movsd   UST1(%rsp), %xmm0
        subsd   UR1(%rsp), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   FR1(%rsp), %xmm0
        movsd   %xmm0, RES1(%rsp)

        movsd   UST2(%rsp), %xmm0
        subsd   UR2(%rsp), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   FR2(%rsp), %xmm0
        movsd   %xmm0, RES2(%rsp)

        movsd   UST3(%rsp), %xmm0
        subsd   UR3(%rsp), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   FR3(%rsp), %xmm0
        movsd   %xmm0, RES3(%rsp)

        movsd   UST4(%rsp), %xmm0
        subsd   UR4(%rsp), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   FR4(%rsp), %xmm0
        movsd   %xmm0, RES4(%rsp)
        jmp     store_result

hllc_FL:
        movsd   FL0(%rsp), %xmm0
        movsd   %xmm0, RES0(%rsp)
        movsd   FL1(%rsp), %xmm0
        movsd   %xmm0, RES1(%rsp)
        movsd   FL2(%rsp), %xmm0
        movsd   %xmm0, RES2(%rsp)
        movsd   FL3(%rsp), %xmm0
        movsd   %xmm0, RES3(%rsp)
        movsd   FL4(%rsp), %xmm0
        movsd   %xmm0, RES4(%rsp)
        jmp     store_result

hllc_FR:
        movsd   FR0(%rsp), %xmm0
        movsd   %xmm0, RES0(%rsp)
        movsd   FR1(%rsp), %xmm0
        movsd   %xmm0, RES1(%rsp)
        movsd   FR2(%rsp), %xmm0
        movsd   %xmm0, RES2(%rsp)
        movsd   FR3(%rsp), %xmm0
        movsd   %xmm0, RES3(%rsp)
        movsd   FR4(%rsp), %xmm0
        movsd   %xmm0, RES4(%rsp)
        jmp     store_result

store_result:
        movsd   RES0(%rsp), %xmm0
        movsd   %xmm0, (%r9)
        movsd   RES1(%rsp), %xmm0
        movsd   %xmm0, 8(%r9)
        movsd   RES2(%rsp), %xmm0
        movsd   %xmm0, 16(%r9)
        movsd   RES3(%rsp), %xmm0
        movsd   %xmm0, 24(%r9)
        movsd   RES4(%rsp), %xmm0
        movsd   %xmm0, 32(%r9)
        jmp     next_face

invalid_face:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, (%r9)
        movsd   %xmm0, 8(%r9)
        movsd   %xmm0, 16(%r9)
        movsd   %xmm0, 24(%r9)
        movsd   %xmm0, 32(%r9)

next_face:
        inc     %r10
        jmp     loop_start

loop_end:
        add     $FRAME_SIZE, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size spark_riemann, . - spark_riemann
