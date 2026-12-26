    .text
    .globl spark_riemann
    .type spark_riemann, @function

    .equ TINY,   -8
    .equ HYBRID, -16
    .equ SL,     -24
    .equ SR,     -32
    .equ QS,     -40
    .equ PS,     -48
    .equ SSTAR,  -56
    .equ DSTAR,  -64
    .equ AFAC,   -72

    /* Five-double U, F, and Us vectors. */
    .equ UL,     -128
    .equ UR,     -184
    .equ FL,     -240
    .equ FR,     -296
    .equ US,     -352

spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $512, %rsp

    movsd   %xmm0, TINY(%rbp)
    movq    %r8, HYBRID(%rbp)

    /* r10 = L state, initially qp of cell -1. */
    /* r11 = R state, initially qm of cell 0.  */
    movq    %rdx, %r10
    leaq    56(%rsi), %r11

    /* rcx = current shock entry, r9 = current output face. */
    leaq    1(%rdi), %rdx             /* number of faces: n + 1 */

.Lface:
    /* Zero flux if a positive density or pressure is below tiny. */
    xorpd   %xmm2, %xmm2

    movsd   0(%r10), %xmm1
    comisd  %xmm2, %xmm1
    jbe     1f
    comisd  TINY(%rbp), %xmm1
    jb      .Lzero_flux
1:
    movsd   0(%r11), %xmm1
    comisd  %xmm2, %xmm1
    jbe     2f
    comisd  TINY(%rbp), %xmm1
    jb      .Lzero_flux
2:
    movsd   32(%r10), %xmm1
    comisd  %xmm2, %xmm1
    jbe     3f
    comisd  TINY(%rbp), %xmm1
    jb      .Lzero_flux
3:
    movsd   32(%r11), %xmm1
    comisd  %xmm2, %xmm1
    jbe     4f
    comisd  TINY(%rbp), %xmm1
    jb      .Lzero_flux
4:

    /* Sound speeds: c = sqrt(gamma * p / rho). */
    movsd   40(%r10), %xmm1
    mulsd   32(%r10), %xmm1
    divsd   0(%r10), %xmm1
    sqrtsd  %xmm1, %xmm1              /* c_L */

    movsd   40(%r11), %xmm2
    mulsd   32(%r11), %xmm2
    divsd   0(%r11), %xmm2
    sqrtsd  %xmm2, %xmm2              /* c_R */

    /* SL = min(u_L-c_L, u_R-c_R). */
    movsd   8(%r10), %xmm3
    subsd   %xmm1, %xmm3
    movsd   8(%r11), %xmm4
    subsd   %xmm2, %xmm4
    minsd   %xmm4, %xmm3
    movsd   %xmm3, SL(%rbp)

    /* SR = max(u_L+c_L, u_R+c_R). */
    movsd   8(%r10), %xmm3
    addsd   %xmm1, %xmm3
    movsd   8(%r11), %xmm4
    addsd   %xmm2, %xmm4
    maxsd   %xmm4, %xmm3
    movsd   %xmm3, SR(%rbp)

    /* Construct U_L and F_L. */
    movsd   0(%r10), %xmm0            /* rho */
    movsd   8(%r10), %xmm1            /* u */
    movsd   16(%r10), %xmm2           /* v */
    movsd   24(%r10), %xmm3           /* w */

    movapd  %xmm1, %xmm4
    mulsd   %xmm1, %xmm4              /* u^2 */
    movapd  %xmm2, %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    movapd  %xmm3, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4              /* u^2+v^2+w^2 */

    movapd  %xmm0, %xmm6
    mulsd   .LC_half(%rip), %xmm6
    mulsd   %xmm6, %xmm4
    addsd   48(%r10), %xmm4           /* E_L */

    movsd   %xmm0, UL(%rbp)
    movsd   %xmm4, UL+32(%rbp)

    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5              /* rho*u */
    movsd   %xmm5, UL+8(%rbp)
    movsd   %xmm5, FL(%rbp)

    movapd  %xmm5, %xmm6
    mulsd   %xmm1, %xmm6
    addsd   32(%r10), %xmm6
    movsd   %xmm6, FL+8(%rbp)         /* rho*u*u+p */

    movapd  %xmm5, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, FL+16(%rbp)

    movapd  %xmm5, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, FL+24(%rbp)

    movapd  %xmm0, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, UL+16(%rbp)        /* rho*v */

    movapd  %xmm0, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, UL+24(%rbp)        /* rho*w */

    addsd   32(%r10), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm4, FL+32(%rbp)        /* (E+p)*u */

    /* Construct U_R and F_R. */
    movsd   0(%r11), %xmm0
    movsd   8(%r11), %xmm1
    movsd   16(%r11), %xmm2
    movsd   24(%r11), %xmm3

    movapd  %xmm1, %xmm4
    mulsd   %xmm1, %xmm4
    movapd  %xmm2, %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    movapd  %xmm3, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4

    movapd  %xmm0, %xmm6
    mulsd   .LC_half(%rip), %xmm6
    mulsd   %xmm6, %xmm4
    addsd   48(%r11), %xmm4           /* E_R */

    movsd   %xmm0, UR(%rbp)
    movsd   %xmm4, UR+32(%rbp)

    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, UR+8(%rbp)
    movsd   %xmm5, FR(%rbp)

    movapd  %xmm5, %xmm6
    mulsd   %xmm1, %xmm6
    addsd   32(%r11), %xmm6
    movsd   %xmm6, FR+8(%rbp)

    movapd  %xmm5, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, FR+16(%rbp)

    movapd  %xmm5, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, FR+24(%rbp)

    movapd  %xmm0, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, UR+16(%rbp)

    movapd  %xmm0, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, UR+24(%rbp)

    addsd   32(%r11), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm4, FR+32(%rbp)

    /* Select HLLE only in hybrid mode next to a marked shock. */
    cmpq    $0, HYBRID(%rbp)
    je      .Lhllc
    cmpq    $0, 0(%rcx)
    jne     .Lhlle
    cmpq    $0, 8(%rcx)
    jne     .Lhlle
    jmp     .Lhllc

.Lhlle:
    movsd   SL(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lcopy_fl                 /* SL > 0 */

    movsd   SR(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .Lcopy_fr                 /* SR < 0 */

    xorl    %eax, %eax
.Lhlle_loop:
    movsd   SR(%rbp), %xmm0
    mulsd   FL(%rbp,%rax,1), %xmm0

    movsd   SL(%rbp), %xmm1
    mulsd   FR(%rbp,%rax,1), %xmm1
    subsd   %xmm1, %xmm0

    movsd   SR(%rbp), %xmm1
    mulsd   SL(%rbp), %xmm1
    movsd   UR(%rbp,%rax,1), %xmm2
    subsd   UL(%rbp,%rax,1), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    movsd   SR(%rbp), %xmm1
    subsd   SL(%rbp), %xmm1
    divsd   %xmm1, %xmm0

    movsd   %xmm0, (%r9,%rax,1)
    addq    $8, %rax
    cmpq    $40, %rax
    jb      .Lhlle_loop
    jmp     .Lnext_face

.Lhllc:
    movsd   SL(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lcopy_fl                 /* SL >= 0 */

    /* qs numerator and denominator. */
    movsd   SR(%rbp), %xmm0
    subsd   8(%r11), %xmm0            /* SR-u_R */
    movsd   SL(%rbp), %xmm1
    subsd   8(%r10), %xmm1            /* SL-u_L */

    movsd   0(%r11), %xmm2
    mulsd   %xmm0, %xmm2              /* rho_R*(SR-u_R) */
    movsd   0(%r10), %xmm3
    mulsd   %xmm1, %xmm3              /* rho_L*(SL-u_L) */

    movsd   UR+8(%rbp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   UL+8(%rbp), %xmm5
    mulsd   %xmm1, %xmm5
    subsd   %xmm5, %xmm4
    addsd   32(%r10), %xmm4
    subsd   32(%r11), %xmm4

    movapd  %xmm2, %xmm6
    subsd   %xmm3, %xmm6
    divsd   %xmm6, %xmm4
    movsd   %xmm4, QS(%rbp)

    /* ps = rho_L*(SL-u_L)*(qs-u_L)+p_L. */
    subsd   8(%r10), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   32(%r10), %xmm4
    movsd   %xmm4, PS(%rbp)

    movsd   QS(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lhllc_left               /* qs >= 0 */

    movsd   SR(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    jae     .Lhllc_right              /* SR >= 0 */
    jmp     .Lcopy_fr

.Lhllc_left:
    movq    %r10, %rdi                /* selected state K */
    leaq    UL(%rbp), %rsi            /* U_K */
    leaq    FL(%rbp), %r8             /* F_K */
    movsd   SL(%rbp), %xmm0
    movsd   %xmm0, SSTAR(%rbp)
    jmp     .Lhllc_star

.Lhllc_right:
    movq    %r11, %rdi
    leaq    UR(%rbp), %rsi
    leaq    FR(%rbp), %r8
    movsd   SR(%rbp), %xmm0
    movsd   %xmm0, SSTAR(%rbp)

.Lhllc_star:
    movsd   SSTAR(%rbp), %xmm0
    subsd   QS(%rbp), %xmm0
    movsd   %xmm0, DSTAR(%rbp)        /* d = S-qs */

    movsd   SSTAR(%rbp), %xmm1
    subsd   8(%rdi), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, AFAC(%rbp)         /* (S-u_K)/d */

    movsd   0(%rdi), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, US(%rbp)           /* starred density */

    mulsd   QS(%rbp), %xmm2
    movsd   %xmm2, US+8(%rbp)         /* starred x-momentum */

    movsd   16(%rsi), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, US+16(%rbp)

    movsd   24(%rsi), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, US+24(%rbp)

    /* Starred energy. */
    movsd   32(%rsi), %xmm2
    mulsd   %xmm1, %xmm2

    movsd   PS(%rbp), %xmm3
    mulsd   QS(%rbp), %xmm3
    movsd   32(%rdi), %xmm4
    mulsd   8(%rdi), %xmm4
    subsd   %xmm4, %xmm3
    divsd   DSTAR(%rbp), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, US+32(%rbp)

    /* F = F_K + S*(Us-U_K). */
    xorl    %eax, %eax
.Lhllc_output:
    movsd   US(%rbp,%rax,1), %xmm0
    subsd   (%rsi,%rax,1), %xmm0
    mulsd   SSTAR(%rbp), %xmm0
    addsd   (%r8,%rax,1), %xmm0
    movsd   %xmm0, (%r9,%rax,1)
    addq    $8, %rax
    cmpq    $40, %rax
    jb      .Lhllc_output
    jmp     .Lnext_face

.Lcopy_fl:
    leaq    FL(%rbp), %rsi
    jmp     .Lcopy_flux
.Lcopy_fr:
    leaq    FR(%rbp), %rsi
.Lcopy_flux:
    xorl    %eax, %eax
.Lcopy_loop:
    movsd   (%rsi,%rax,1), %xmm0
    movsd   %xmm0, (%r9,%rax,1)
    addq    $8, %rax
    cmpq    $40, %rax
    jb      .Lcopy_loop
    jmp     .Lnext_face

.Lzero_flux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   %xmm0, 8(%r9)
    movsd   %xmm0, 16(%r9)
    movsd   %xmm0, 24(%r9)
    movsd   %xmm0, 32(%r9)

.Lnext_face:
    addq    $56, %r10
    addq    $56, %r11
    addq    $8, %rcx
    addq    $40, %r9
    subq    $1, %rdx
    jne     .Lface

    leave
    ret
    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.LC_half:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
