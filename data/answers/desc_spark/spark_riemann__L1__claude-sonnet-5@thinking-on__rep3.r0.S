/* spark_riemann: HLLE/HLLC Riemann solver, x86-64 SysV, AT&T syntax */

        .equ L_RHO,     -8
        .equ L_U,       -16
        .equ L_V,       -24
        .equ L_W,       -32
        .equ L_P,       -40
        .equ L_GAM,     -48
        .equ L_RE,      -56
        .equ R_RHO,     -64
        .equ R_U,       -72
        .equ R_V,       -80
        .equ R_W,       -88
        .equ R_P,       -96
        .equ R_GAM,     -104
        .equ R_RE,      -112
        .equ C_L,       -120
        .equ C_R,       -128
        .equ E_L,       -136
        .equ E_R,       -144
        .equ SL_,       -152
        .equ SR_,       -160
        .equ QS_,       -168
        .equ PS_,       -176
        .equ S_,        -184
        .equ D_,        -192
        .equ SRSL_,     -200
        .equ T1_,       -208
        .equ T2_,       -216
        .equ UL_BASE,   -256
        .equ UR_BASE,   -296
        .equ FL_BASE,   -336
        .equ FR_BASE,   -376
        .equ US_BASE,   -416
        .equ FRES_BASE, -456
        .equ FRAMESZ,   480

        .section .rodata
        .align 8
.Lhalf:
        .double 0.5

        .section .text
        .globl spark_riemann
        .type spark_riemann, @function
spark_riemann:
        push    %rbp
        mov     %rsp, %rbp
        sub     $FRAMESZ, %rsp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        movsd   %xmm0, %xmm15          /* xmm15 = tiny */
        movsd   .Lhalf(%rip), %xmm12   /* xmm12 = 0.5 */

        mov     %rdx, %r11             /* r11 = Lbase (qp), f=0 */
        lea     56(%rsi), %r12         /* r12 = Rbase (qm), f=0 */
        mov     %rcx, %r13             /* r13 = shockL ptr */
        lea     8(%rcx), %r14          /* r14 = shockR ptr */
        mov     %r9, %r15              /* r15 = fluxbase */
        xor     %r10, %r10             /* f = 0 */

.Lloop:
        cmp     %rdi, %r10
        jg      .Lend

        /* ---- load L (qp of cell f-1) and R (qm of cell f) ---- */
        movsd   (%r11), %xmm1
        movsd   %xmm1, L_RHO(%rbp)
        movsd   8(%r11), %xmm1
        movsd   %xmm1, L_U(%rbp)
        movsd   16(%r11), %xmm1
        movsd   %xmm1, L_V(%rbp)
        movsd   24(%r11), %xmm1
        movsd   %xmm1, L_W(%rbp)
        movsd   32(%r11), %xmm1
        movsd   %xmm1, L_P(%rbp)
        movsd   40(%r11), %xmm1
        movsd   %xmm1, L_GAM(%rbp)
        movsd   48(%r11), %xmm1
        movsd   %xmm1, L_RE(%rbp)

        movsd   (%r12), %xmm1
        movsd   %xmm1, R_RHO(%rbp)
        movsd   8(%r12), %xmm1
        movsd   %xmm1, R_U(%rbp)
        movsd   16(%r12), %xmm1
        movsd   %xmm1, R_V(%rbp)
        movsd   24(%r12), %xmm1
        movsd   %xmm1, R_W(%rbp)
        movsd   32(%r12), %xmm1
        movsd   %xmm1, R_P(%rbp)
        movsd   40(%r12), %xmm1
        movsd   %xmm1, R_GAM(%rbp)
        movsd   48(%r12), %xmm1
        movsd   %xmm1, R_RE(%rbp)

        /* ---- tiny check: any of rho_L,rho_R,p_L,p_R in (0,tiny) ---- */
        pxor    %xmm13, %xmm13

        movsd   L_RHO(%rbp), %xmm1
        movsd   %xmm1, %xmm2
        pxor    %xmm3, %xmm3
        cmpsd   $1, %xmm1, %xmm3
        cmpsd   $1, %xmm15, %xmm2
        andpd   %xmm2, %xmm3
        orpd    %xmm3, %xmm13

        movsd   R_RHO(%rbp), %xmm1
        movsd   %xmm1, %xmm2
        pxor    %xmm3, %xmm3
        cmpsd   $1, %xmm1, %xmm3
        cmpsd   $1, %xmm15, %xmm2
        andpd   %xmm2, %xmm3
        orpd    %xmm3, %xmm13

        movsd   L_P(%rbp), %xmm1
        movsd   %xmm1, %xmm2
        pxor    %xmm3, %xmm3
        cmpsd   $1, %xmm1, %xmm3
        cmpsd   $1, %xmm15, %xmm2
        andpd   %xmm2, %xmm3
        orpd    %xmm3, %xmm13

        movsd   R_P(%rbp), %xmm1
        movsd   %xmm1, %xmm2
        pxor    %xmm3, %xmm3
        cmpsd   $1, %xmm1, %xmm3
        cmpsd   $1, %xmm15, %xmm2
        andpd   %xmm2, %xmm3
        orpd    %xmm3, %xmm13

        movq    %xmm13, %rax
        test    %rax, %rax
        jnz     .Lzeroflux

        /* ---- sound speeds ---- */
        movsd   L_GAM(%rbp), %xmm1
        mulsd   L_P(%rbp), %xmm1
        divsd   L_RHO(%rbp), %xmm1
        sqrtsd  %xmm1, %xmm1
        movsd   %xmm1, C_L(%rbp)

        movsd   R_GAM(%rbp), %xmm1
        mulsd   R_P(%rbp), %xmm1
        divsd   R_RHO(%rbp), %xmm1
        sqrtsd  %xmm1, %xmm1
        movsd   %xmm1, C_R(%rbp)

        /* ---- E_L, E_R ---- */
        movsd   L_U(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   L_V(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   L_W(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   L_RHO(%rbp), %xmm1
        mulsd   %xmm12, %xmm1
        addsd   L_RE(%rbp), %xmm1
        movsd   %xmm1, E_L(%rbp)

        movsd   R_U(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   R_V(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   R_W(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   R_RHO(%rbp), %xmm1
        mulsd   %xmm12, %xmm1
        addsd   R_RE(%rbp), %xmm1
        movsd   %xmm1, E_R(%rbp)

        /* ---- U_L, F_L ---- */
        movsd   L_RHO(%rbp), %xmm1
        movsd   %xmm1, UL_BASE(%rbp)
        movsd   %xmm1, %xmm2
        mulsd   L_U(%rbp), %xmm2
        movsd   %xmm2, UL_BASE+8(%rbp)
        movsd   %xmm2, FL_BASE(%rbp)
        movsd   %xmm1, %xmm3
        mulsd   L_V(%rbp), %xmm3
        movsd   %xmm3, UL_BASE+16(%rbp)
        movsd   %xmm1, %xmm4
        mulsd   L_W(%rbp), %xmm4
        movsd   %xmm4, UL_BASE+24(%rbp)
        movsd   E_L(%rbp), %xmm5
        movsd   %xmm5, UL_BASE+32(%rbp)

        movsd   UL_BASE+8(%rbp), %xmm1
        mulsd   L_U(%rbp), %xmm1
        addsd   L_P(%rbp), %xmm1
        movsd   %xmm1, FL_BASE+8(%rbp)

        movsd   UL_BASE+8(%rbp), %xmm1
        mulsd   L_V(%rbp), %xmm1
        movsd   %xmm1, FL_BASE+16(%rbp)

        movsd   UL_BASE+8(%rbp), %xmm1
        mulsd   L_W(%rbp), %xmm1
        movsd   %xmm1, FL_BASE+24(%rbp)

        movsd   E_L(%rbp), %xmm1
        addsd   L_P(%rbp), %xmm1
        mulsd   L_U(%rbp), %xmm1
        movsd   %xmm1, FL_BASE+32(%rbp)

        /* ---- U_R, F_R ---- */
        movsd   R_RHO(%rbp), %xmm1
        movsd   %xmm1, UR_BASE(%rbp)
        movsd   %xmm1, %xmm2
        mulsd   R_U(%rbp), %xmm2
        movsd   %xmm2, UR_BASE+8(%rbp)
        movsd   %xmm2, FR_BASE(%rbp)
        movsd   %xmm1, %xmm3
        mulsd   R_V(%rbp), %xmm3
        movsd   %xmm3, UR_BASE+16(%rbp)
        movsd   %xmm1, %xmm4
        mulsd   R_W(%rbp), %xmm4
        movsd   %xmm4, UR_BASE+24(%rbp)
        movsd   E_R(%rbp), %xmm5
        movsd   %xmm5, UR_BASE+32(%rbp)

        movsd   UR_BASE+8(%rbp), %xmm1
        mulsd   R_U(%rbp), %xmm1
        addsd   R_P(%rbp), %xmm1
        movsd   %xmm1, FR_BASE+8(%rbp)

        movsd   UR_BASE+8(%rbp), %xmm1
        mulsd   R_V(%rbp), %xmm1
        movsd   %xmm1, FR_BASE+16(%rbp)

        movsd   UR_BASE+8(%rbp), %xmm1
        mulsd   R_W(%rbp), %xmm1
        movsd   %xmm1, FR_BASE+24(%rbp)

        movsd   E_R(%rbp), %xmm1
        addsd   R_P(%rbp), %xmm1
        mulsd   R_U(%rbp), %xmm1
        movsd   %xmm1, FR_BASE+32(%rbp)

        /* ---- SL, SR ---- */
        movsd   L_U(%rbp), %xmm1
        subsd   C_L(%rbp), %xmm1
        movsd   R_U(%rbp), %xmm2
        subsd   C_R(%rbp), %xmm2
        minsd   %xmm2, %xmm1
        movsd   %xmm1, SL_(%rbp)

        movsd   L_U(%rbp), %xmm1
        addsd   C_L(%rbp), %xmm1
        movsd   R_U(%rbp), %xmm2
        addsd   C_R(%rbp), %xmm2
        maxsd   %xmm2, %xmm1
        movsd   %xmm1, SR_(%rbp)

        /* ---- choose HLLE vs HLLC ---- */
        test    %r8, %r8
        jz      .Lhllc
        mov     (%r13), %rax
        test    %rax, %rax
        jnz     .Lhlle
        mov     (%r14), %rax
        test    %rax, %rax
        jnz     .Lhlle
        jmp     .Lhllc

.Lhlle:
        movsd   SL_(%rbp), %xmm1
        pxor    %xmm2, %xmm2
        comisd  %xmm2, %xmm1
        ja      .LcopyFL_hlle
        movsd   SR_(%rbp), %xmm1
        comisd  %xmm2, %xmm1
        jb      .LcopyFR_hlle

        movsd   SR_(%rbp), %xmm1
        subsd   SL_(%rbp), %xmm1
        movsd   %xmm1, D_(%rbp)

        movsd   SR_(%rbp), %xmm1
        mulsd   SL_(%rbp), %xmm1
        movsd   %xmm1, SRSL_(%rbp)

        xor     %rcx, %rcx
.LhlleLoop:
        movsd   FL_BASE(%rbp,%rcx,8), %xmm1
        mulsd   SR_(%rbp), %xmm1
        movsd   FR_BASE(%rbp,%rcx,8), %xmm2
        mulsd   SL_(%rbp), %xmm2
        subsd   %xmm2, %xmm1
        movsd   UR_BASE(%rbp,%rcx,8), %xmm3
        subsd   UL_BASE(%rbp,%rcx,8), %xmm3
        mulsd   SRSL_(%rbp), %xmm3
        addsd   %xmm3, %xmm1
        divsd   D_(%rbp), %xmm1
        movsd   %xmm1, FRES_BASE(%rbp,%rcx,8)
        inc     %rcx
        cmp     $5, %rcx
        jl      .LhlleLoop
        jmp     .Lstore

.LcopyFL_hlle:
        lea     FL_BASE(%rbp), %rax
        jmp     .Lcopy5
.LcopyFR_hlle:
        lea     FR_BASE(%rbp), %rax
        jmp     .Lcopy5

.Lhllc:
        movsd   SL_(%rbp), %xmm1
        pxor    %xmm2, %xmm2
        comisd  %xmm2, %xmm1
        jae     .LcopyFL_hllc

        movsd   SR_(%rbp), %xmm1
        subsd   R_U(%rbp), %xmm1
        movsd   %xmm1, T1_(%rbp)

        movsd   SL_(%rbp), %xmm1
        subsd   L_U(%rbp), %xmm1
        movsd   %xmm1, T2_(%rbp)

        movsd   R_RHO(%rbp), %xmm1
        mulsd   R_U(%rbp), %xmm1
        mulsd   T1_(%rbp), %xmm1

        movsd   L_RHO(%rbp), %xmm2
        mulsd   L_U(%rbp), %xmm2
        mulsd   T2_(%rbp), %xmm2

        subsd   %xmm2, %xmm1
        addsd   L_P(%rbp), %xmm1
        subsd   R_P(%rbp), %xmm1

        movsd   R_RHO(%rbp), %xmm2
        mulsd   T1_(%rbp), %xmm2
        movsd   L_RHO(%rbp), %xmm3
        mulsd   T2_(%rbp), %xmm3
        subsd   %xmm3, %xmm2

        divsd   %xmm2, %xmm1
        movsd   %xmm1, QS_(%rbp)

        movsd   %xmm1, %xmm2
        subsd   L_U(%rbp), %xmm2
        movsd   L_RHO(%rbp), %xmm3
        mulsd   T2_(%rbp), %xmm3
        mulsd   %xmm3, %xmm2
        addsd   L_P(%rbp), %xmm2
        movsd   %xmm2, PS_(%rbp)

        movsd   QS_(%rbp), %xmm1
        pxor    %xmm2, %xmm2
        comisd  %xmm2, %xmm1
        jae     .LhllcKL

        movsd   SR_(%rbp), %xmm1
        comisd  %xmm2, %xmm1
        jae     .LhllcKR

        jmp     .LcopyFR_hllc

.LhllcKL:
        movsd   SL_(%rbp), %xmm1
        movsd   %xmm1, S_(%rbp)
        jmp     .LhllcComputeL

.LhllcKR:
        movsd   SR_(%rbp), %xmm1
        movsd   %xmm1, S_(%rbp)
        jmp     .LhllcComputeR

.LhllcComputeL:
        movsd   S_(%rbp), %xmm1
        subsd   L_U(%rbp), %xmm1
        movsd   %xmm1, T1_(%rbp)

        movsd   S_(%rbp), %xmm1
        subsd   QS_(%rbp), %xmm1
        movsd   %xmm1, D_(%rbp)

        movsd   L_RHO(%rbp), %xmm1
        mulsd   T1_(%rbp), %xmm1
        divsd   D_(%rbp), %xmm1
        movsd   %xmm1, T2_(%rbp)

        movsd   T2_(%rbp), %xmm1
        movsd   %xmm1, US_BASE(%rbp)

        movsd   T2_(%rbp), %xmm1
        mulsd   QS_(%rbp), %xmm1
        movsd   %xmm1, US_BASE+8(%rbp)

        movsd   T2_(%rbp), %xmm1
        mulsd   L_V(%rbp), %xmm1
        movsd   %xmm1, US_BASE+16(%rbp)

        movsd   T2_(%rbp), %xmm1
        mulsd   L_W(%rbp), %xmm1
        movsd   %xmm1, US_BASE+24(%rbp)

        movsd   E_L(%rbp), %xmm1
        mulsd   T1_(%rbp), %xmm1
        movsd   PS_(%rbp), %xmm2
        mulsd   QS_(%rbp), %xmm2
        addsd   %xmm2, %xmm1
        movsd   L_P(%rbp), %xmm2
        mulsd   L_U(%rbp), %xmm2
        subsd   %xmm2, %xmm1
        divsd   D_(%rbp), %xmm1
        movsd   %xmm1, US_BASE+32(%rbp)

        xor     %rcx, %rcx
.LhllcFloopL:
        movsd   US_BASE(%rbp,%rcx,8), %xmm1
        subsd   UL_BASE(%rbp,%rcx,8), %xmm1
        mulsd   S_(%rbp), %xmm1
        addsd   FL_BASE(%rbp,%rcx,8), %xmm1
        movsd   %xmm1, FRES_BASE(%rbp,%rcx,8)
        inc     %rcx
        cmp     $5, %rcx
        jl      .LhllcFloopL
        jmp     .Lstore

.LhllcComputeR:
        movsd   S_(%rbp), %xmm1
        subsd   R_U(%rbp), %xmm1
        movsd   %xmm1, T1_(%rbp)

        movsd   S_(%rbp), %xmm1
        subsd   QS_(%rbp), %xmm1
        movsd   %xmm1, D_(%rbp)

        movsd   R_RHO(%rbp), %xmm1
        mulsd   T1_(%rbp), %xmm1
        divsd   D_(%rbp), %xmm1
        movsd   %xmm1, T2_(%rbp)

        movsd   T2_(%rbp), %xmm1
        movsd   %xmm1, US_BASE(%rbp)

        movsd   T2_(%rbp), %xmm1
        mulsd   QS_(%rbp), %xmm1
        movsd   %xmm1, US_BASE+8(%rbp)

        movsd   T2_(%rbp), %xmm1
        mulsd   R_V(%rbp), %xmm1
        movsd   %xmm1, US_BASE+16(%rbp)

        movsd   T2_(%rbp), %xmm1
        mulsd   R_W(%rbp), %xmm1
        movsd   %xmm1, US_BASE+24(%rbp)

        movsd   E_R(%rbp), %xmm1
        mulsd   T1_(%rbp), %xmm1
        movsd   PS_(%rbp), %xmm2
        mulsd   QS_(%rbp), %xmm2
        addsd   %xmm2, %xmm1
        movsd   R_P(%rbp), %xmm2
        mulsd   R_U(%rbp), %xmm2
        subsd   %xmm2, %xmm1
        divsd   D_(%rbp), %xmm1
        movsd   %xmm1, US_BASE+32(%rbp)

        xor     %rcx, %rcx
.LhllcFloopR:
        movsd   US_BASE(%rbp,%rcx,8), %xmm1
        subsd   UR_BASE(%rbp,%rcx,8), %xmm1
        mulsd   S_(%rbp), %xmm1
        addsd   FR_BASE(%rbp,%rcx,8), %xmm1
        movsd   %xmm1, FRES_BASE(%rbp,%rcx,8)
        inc     %rcx
        cmp     $5, %rcx
        jl      .LhllcFloopR
        jmp     .Lstore

.LcopyFL_hllc:
        lea     FL_BASE(%rbp), %rax
        jmp     .Lcopy5
.LcopyFR_hllc:
        lea     FR_BASE(%rbp), %rax
        jmp     .Lcopy5

.Lcopy5:
        xor     %rcx, %rcx
.Lcopy5Loop:
        movsd   (%rax,%rcx,8), %xmm1
        movsd   %xmm1, FRES_BASE(%rbp,%rcx,8)
        inc     %rcx
        cmp     $5, %rcx
        jl      .Lcopy5Loop
        jmp     .Lstore

.Lstore:
        movsd   FRES_BASE(%rbp), %xmm1
        movsd   %xmm1, (%r15)
        movsd   FRES_BASE+8(%rbp), %xmm1
        movsd   %xmm1, 8(%r15)
        movsd   FRES_BASE+16(%rbp), %xmm1
        movsd   %xmm1, 16(%r15)
        movsd   FRES_BASE+24(%rbp), %xmm1
        movsd   %xmm1, 24(%r15)
        movsd   FRES_BASE+32(%rbp), %xmm1
        movsd   %xmm1, 32(%r15)
        jmp     .Lcontinue

.Lzeroflux:
        pxor    %xmm1, %xmm1
        movsd   %xmm1, (%r15)
        movsd   %xmm1, 8(%r15)
        movsd   %xmm1, 16(%r15)
        movsd   %xmm1, 24(%r15)
        movsd   %xmm1, 32(%r15)

.Lcontinue:
        add     $56, %r11
        add     $56, %r12
        add     $8, %r13
        add     $8, %r14
        add     $40, %r15
        inc     %r10
        jmp     .Lloop

.Lend:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        mov     %rbp, %rsp
        pop     %rbp
        ret

        .size spark_riemann, .-spark_riemann
