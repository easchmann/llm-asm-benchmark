/* spark_riemann: HLLE/HLLC Riemann solver, x86-64 SysV, AT&T syntax */

        .section .rodata
        .align 8
.Lconst_half:
        .double 0.5

        .text
        .globl spark_riemann
        .type spark_riemann,@function

/*
 * Stack frame (relative to %rsp), size FRAME=320 bytes:
 *   0   SL
 *   8   SR
 *   16  E_L
 *   24  E_R
 *   32  U_L[0..4]   (40 bytes)
 *   72  U_R[0..4]   (40 bytes)
 *   112 F_L[0..4]   (40 bytes)
 *   152 F_R[0..4]   (40 bytes)
 *   192 qs
 *   200 ps
 *   208 S
 *   216 d
 *   224 Us[0..4]    (40 bytes)
 *   264 T0
 *   272 T1
 *   280 T2
 *   288 T3
 *   296 T4
 *
 * Registers (persistent across loop):
 *   %rdx  -> running qp pointer for left state (cell f-1), base offset 0
 *   %rsi  -> running qm pointer for right state (cell f), base offset 0
 *   %r13  -> running shock pointer: [%r13]=shock[f] (L), [%r13+8]=shock[f+1] (R)
 *   %r14  -> running flux output pointer (face f)
 *   %r15  -> remaining face count (n+1), decremented to 0
 *   %r8   -> hybrid flag
 *   %xmm15-> tiny
 */

spark_riemann:
        push    %r13
        push    %r14
        push    %r15
        sub     $320, %rsp

        movq    %rcx, %r13
        movq    %r9,  %r14
        leaq    1(%rdi), %r15
        addq    $56, %rsi
        movapd  %xmm0, %xmm15

.Lloop:
        /* ---- tiny checks: rho_L, rho_R, p_L, p_R ---- */
        movsd   (%rdx), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jbe     .Lchk2
        ucomisd %xmm15, %xmm0
        jae     .Lchk2
        jmp     .Lzero
.Lchk2:
        movsd   (%rsi), %xmm0
        ucomisd %xmm1, %xmm0
        jbe     .Lchk3
        ucomisd %xmm15, %xmm0
        jae     .Lchk3
        jmp     .Lzero
.Lchk3:
        movsd   32(%rdx), %xmm0
        ucomisd %xmm1, %xmm0
        jbe     .Lchk4
        ucomisd %xmm15, %xmm0
        jae     .Lchk4
        jmp     .Lzero
.Lchk4:
        movsd   32(%rsi), %xmm0
        ucomisd %xmm1, %xmm0
        jbe     .Lmain
        ucomisd %xmm15, %xmm0
        jae     .Lmain
        jmp     .Lzero

.Lmain:
        /* ---- c_L ---- */
        movsd   40(%rdx), %xmm0
        mulsd   32(%rdx), %xmm0
        divsd   (%rdx), %xmm0
        sqrtsd  %xmm0, %xmm0          /* xmm0 = c_L */
        movapd  %xmm0, %xmm2          /* xmm2 = c_L */

        /* ---- c_R ---- */
        movsd   40(%rsi), %xmm1
        mulsd   32(%rsi), %xmm1
        divsd   (%rsi), %xmm1
        sqrtsd  %xmm1, %xmm1          /* xmm1 = c_R */

        movsd   8(%rdx), %xmm3        /* u_L */
        movsd   8(%rsi), %xmm4        /* u_R */

        movapd  %xmm3, %xmm5
        subsd   %xmm2, %xmm5          /* u_L - c_L */
        movapd  %xmm4, %xmm6
        subsd   %xmm1, %xmm6          /* u_R - c_R */
        minsd   %xmm6, %xmm5          /* SL */

        movapd  %xmm3, %xmm7
        addsd   %xmm2, %xmm7          /* u_L + c_L */
        movapd  %xmm4, %xmm8
        addsd   %xmm1, %xmm8          /* u_R + c_R */
        maxsd   %xmm8, %xmm7          /* SR */

        movsd   %xmm5, 0(%rsp)        /* SL */
        movsd   %xmm7, 8(%rsp)        /* SR */

        /* ---- E_L ---- */
        movsd   8(%rdx), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%rdx), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%rdx), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   (%rdx), %xmm0
        mulsd   .Lconst_half(%rip), %xmm0
        addsd   48(%rdx), %xmm0
        movsd   %xmm0, 16(%rsp)       /* E_L */

        /* ---- E_R ---- */
        movsd   8(%rsi), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%rsi), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%rsi), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   (%rsi), %xmm0
        mulsd   .Lconst_half(%rip), %xmm0
        addsd   48(%rsi), %xmm0
        movsd   %xmm0, 24(%rsp)       /* E_R */

        /* ---- U_L, F_L ---- */
        movsd   (%rdx), %xmm0
        movsd   %xmm0, 32(%rsp)       /* U_L0 */
        movsd   8(%rdx), %xmm1
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, 40(%rsp)       /* U_L1 */
        movsd   %xmm0, 112(%rsp)      /* F_L0 */
        mulsd   %xmm1, %xmm0
        addsd   32(%rdx), %xmm0
        movsd   %xmm0, 120(%rsp)      /* F_L1 */

        movsd   (%rdx), %xmm0
        movsd   16(%rdx), %xmm2
        mulsd   %xmm2, %xmm0
        movsd   %xmm0, 48(%rsp)       /* U_L2 */
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, 128(%rsp)      /* F_L2 */

        movsd   (%rdx), %xmm0
        movsd   24(%rdx), %xmm3
        mulsd   %xmm3, %xmm0
        movsd   %xmm0, 56(%rsp)       /* U_L3 */
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, 136(%rsp)      /* F_L3 */

        movsd   16(%rsp), %xmm0
        movsd   %xmm0, 64(%rsp)       /* U_L4 */
        addsd   32(%rdx), %xmm0
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, 144(%rsp)      /* F_L4 */

        /* ---- U_R, F_R ---- */
        movsd   (%rsi), %xmm0
        movsd   %xmm0, 72(%rsp)
        movsd   8(%rsi), %xmm1
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, 80(%rsp)
        movsd   %xmm0, 152(%rsp)
        mulsd   %xmm1, %xmm0
        addsd   32(%rsi), %xmm0
        movsd   %xmm0, 160(%rsp)

        movsd   (%rsi), %xmm0
        movsd   16(%rsi), %xmm2
        mulsd   %xmm2, %xmm0
        movsd   %xmm0, 88(%rsp)
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, 168(%rsp)

        movsd   (%rsi), %xmm0
        movsd   24(%rsi), %xmm3
        mulsd   %xmm3, %xmm0
        movsd   %xmm0, 96(%rsp)
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, 176(%rsp)

        movsd   24(%rsp), %xmm0
        movsd   %xmm0, 104(%rsp)
        addsd   32(%rsi), %xmm0
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, 184(%rsp)

        /* ---- choose HLLE vs HLLC ---- */
        cmpq    $0, %r8
        je      .Lhllc
        movq    (%r13), %rax
        orq     8(%r13), %rax
        testq   %rax, %rax
        jz      .Lhllc
        jmp     .Lhlle

/* =============== HLLE =============== */
.Lhlle:
        movsd   0(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        ja      .Lcopy_FL
        movsd   8(%rsp), %xmm0
        ucomisd %xmm1, %xmm0
        jb      .Lcopy_FR

        movsd   0(%rsp), %xmm2        /* SL */
        movsd   8(%rsp), %xmm3        /* SR */
        movapd  %xmm3, %xmm4
        subsd   %xmm2, %xmm4          /* denom = SR - SL */
        movapd  %xmm3, %xmm5
        mulsd   %xmm2, %xmm5          /* SR*SL */

        xorq    %rcx, %rcx
.Lhlle_loop:
        movsd   112(%rsp,%rcx,8), %xmm0   /* F_L[i] */
        mulsd   %xmm3, %xmm0
        movsd   152(%rsp,%rcx,8), %xmm1   /* F_R[i] */
        mulsd   %xmm2, %xmm1
        subsd   %xmm1, %xmm0
        movsd   72(%rsp,%rcx,8), %xmm1    /* U_R[i] */
        subsd   32(%rsp,%rcx,8), %xmm1    /* - U_L[i] */
        mulsd   %xmm5, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm4, %xmm0
        movsd   %xmm0, (%r14,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jl      .Lhlle_loop
        jmp     .Lcontinue

/* =============== HLLC =============== */
.Lhllc:
        movsd   0(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jae     .Lcopy_FL

        /* T0 = SR - u_R */
        movsd   8(%rsp), %xmm0
        subsd   8(%rsi), %xmm0
        movsd   %xmm0, 264(%rsp)
        /* T1 = SL - u_L */
        movsd   0(%rsp), %xmm0
        subsd   8(%rdx), %xmm0
        movsd   %xmm0, 272(%rsp)
        /* T2 = rho_R*(SR-u_R) */
        movsd   (%rsi), %xmm0
        mulsd   264(%rsp), %xmm0
        movsd   %xmm0, 280(%rsp)
        /* T3 = rho_L*(SL-u_L) */
        movsd   (%rdx), %xmm0
        mulsd   272(%rsp), %xmm0
        movsd   %xmm0, 288(%rsp)
        /* T4 = T2 - T3 (denominator) */
        movsd   280(%rsp), %xmm0
        subsd   288(%rsp), %xmm0
        movsd   %xmm0, 296(%rsp)

        /* numerator = T2*u_R - T3*u_L + p_L - p_R */
        movsd   280(%rsp), %xmm0
        mulsd   8(%rsi), %xmm0
        movsd   288(%rsp), %xmm1
        mulsd   8(%rdx), %xmm1
        subsd   %xmm1, %xmm0
        addsd   32(%rdx), %xmm0
        subsd   32(%rsi), %xmm0
        divsd   296(%rsp), %xmm0
        movsd   %xmm0, 192(%rsp)       /* qs */

        /* ps = T3*(qs-u_L) + p_L */
        movsd   192(%rsp), %xmm1
        subsd   8(%rdx), %xmm1
        mulsd   288(%rsp), %xmm1
        addsd   32(%rdx), %xmm1
        movsd   %xmm1, 200(%rsp)       /* ps */

        movsd   192(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jae     .Lhllc_pickL
        movsd   8(%rsp), %xmm0
        ucomisd %xmm1, %xmm0
        jae     .Lhllc_pickR
        jmp     .Lcopy_FR

.Lhllc_pickL:
        movsd   0(%rsp), %xmm0         /* S = SL */
        movsd   %xmm0, 208(%rsp)
        subsd   192(%rsp), %xmm0       /* d = S - qs */
        movsd   %xmm0, 216(%rsp)

        movsd   208(%rsp), %xmm1
        subsd   8(%rdx), %xmm1         /* S - u_L */
        movsd   (%rdx), %xmm2
        mulsd   %xmm1, %xmm2
        divsd   216(%rsp), %xmm2       /* Us0 */
        movsd   %xmm2, 224(%rsp)

        movapd  %xmm2, %xmm3
        mulsd   192(%rsp), %xmm3
        movsd   %xmm3, 232(%rsp)       /* Us1 */

        movsd   16(%rdx), %xmm3
        mulsd   %xmm2, %xmm3
        movsd   %xmm3, 240(%rsp)       /* Us2 */

        movsd   24(%rdx), %xmm3
        mulsd   %xmm2, %xmm3
        movsd   %xmm3, 248(%rsp)       /* Us3 */

        movsd   16(%rsp), %xmm3        /* E_L */
        mulsd   %xmm1, %xmm3           /* E_L*(S-u_L) */
        movsd   200(%rsp), %xmm4       /* ps */
        mulsd   192(%rsp), %xmm4       /* ps*qs */
        addsd   %xmm4, %xmm3
        movsd   32(%rdx), %xmm4        /* p_L */
        mulsd   8(%rdx), %xmm4         /* p_L*u_L */
        subsd   %xmm4, %xmm3
        divsd   216(%rsp), %xmm3
        movsd   %xmm3, 256(%rsp)       /* Us4 */

        xorq    %rcx, %rcx
.Lhllc_finishL:
        movsd   224(%rsp,%rcx,8), %xmm0
        subsd   32(%rsp,%rcx,8), %xmm0
        mulsd   208(%rsp), %xmm0
        addsd   112(%rsp,%rcx,8), %xmm0
        movsd   %xmm0, (%r14,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jl      .Lhllc_finishL
        jmp     .Lcontinue

.Lhllc_pickR:
        movsd   8(%rsp), %xmm0         /* S = SR */
        movsd   %xmm0, 208(%rsp)
        subsd   192(%rsp), %xmm0
        movsd   %xmm0, 216(%rsp)

        movsd   208(%rsp), %xmm1
        subsd   8(%rsi), %xmm1
        movsd   (%rsi), %xmm2
        mulsd   %xmm1, %xmm2
        divsd   216(%rsp), %xmm2
        movsd   %xmm2, 224(%rsp)

        movapd  %xmm2, %xmm3
        mulsd   192(%rsp), %xmm3
        movsd   %xmm3, 232(%rsp)

        movsd   16(%rsi), %xmm3
        mulsd   %xmm2, %xmm3
        movsd   %xmm3, 240(%rsp)

        movsd   24(%rsi), %xmm3
        mulsd   %xmm2, %xmm3
        movsd   %xmm3, 248(%rsp)

        movsd   24(%rsp), %xmm3        /* E_R */
        mulsd   %xmm1, %xmm3
        movsd   200(%rsp), %xmm4
        mulsd   192(%rsp), %xmm4
        addsd   %xmm4, %xmm3
        movsd   32(%rsi), %xmm4
        mulsd   8(%rsi), %xmm4
        subsd   %xmm4, %xmm3
        divsd   216(%rsp), %xmm3
        movsd   %xmm3, 256(%rsp)

        xorq    %rcx, %rcx
.Lhllc_finishR:
        movsd   224(%rsp,%rcx,8), %xmm0
        subsd   72(%rsp,%rcx,8), %xmm0
        mulsd   208(%rsp), %xmm0
        addsd   152(%rsp,%rcx,8), %xmm0
        movsd   %xmm0, (%r14,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jl      .Lhllc_finishR
        jmp     .Lcontinue

/* ---- shared helpers: copy F_L / F_R to flux ---- */
.Lcopy_FL:
        xorq    %rcx, %rcx
.Lcopy_FL_loop:
        movsd   112(%rsp,%rcx,8), %xmm0
        movsd   %xmm0, (%r14,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jl      .Lcopy_FL_loop
        jmp     .Lcontinue

.Lcopy_FR:
        xorq    %rcx, %rcx
.Lcopy_FR_loop:
        movsd   152(%rsp,%rcx,8), %xmm0
        movsd   %xmm0, (%r14,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jl      .Lcopy_FR_loop
        jmp     .Lcontinue

/* ---- zero flux for degenerate states ---- */
.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, (%r14)
        movsd   %xmm0, 8(%r14)
        movsd   %xmm0, 16(%r14)
        movsd   %xmm0, 24(%r14)
        movsd   %xmm0, 32(%r14)

.Lcontinue:
        addq    $56, %rdx
        addq    $56, %rsi
        addq    $8,  %r13
        addq    $40, %r14
        decq    %r15
        jnz     .Lloop

        add     $320, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        ret

        .size spark_riemann, .-spark_riemann
