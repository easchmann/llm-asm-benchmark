    .equ TINY,  0
    .equ SL,    8
    .equ SR,   16
    .equ QSTAR, 24
    .equ PSTAR, 32
    .equ NL,   40
    .equ NR,   48
    .equ UL,   56
    .equ UR,   96
    .equ FL,  136
    .equ FR,  176
    .equ USL, 216
    .equ USR, 256

    .text
    .globl spark_riemann
    .type spark_riemann, @function
    .p2align 4
spark_riemann:
    /* rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid,
       xmm0=tiny, r9=flux. */
    movq %rdi, %r10
    incq %r10                       /* n+1 faces */
    movq %rdx, %r11                 /* L = qp, cell -1 */
    leaq 56(%rsi), %rsi             /* R = qm, cell 0 */

    subq $320, %rsp
    movsd %xmm0, TINY(%rsp)

.Lface_loop:
    /* A positive density or pressure below tiny gives zero flux. */
    movsd 0(%r11), %xmm0
    comisd TINY(%rsp), %xmm0
    jb .Lzero_flux
    movsd 32(%r11), %xmm0
    comisd TINY(%rsp), %xmm0
    jb .Lzero_flux
    movsd 0(%rsi), %xmm0
    comisd TINY(%rsp), %xmm0
    jb .Lzero_flux
    movsd 32(%rsi), %xmm0
    comisd TINY(%rsp), %xmm0
    jb .Lzero_flux

    /* Sound speeds and the two outer wave speeds. */
    movsd 40(%r11), %xmm0
    mulsd 32(%r11), %xmm0
    divsd 0(%r11), %xmm0
    sqrtsd %xmm0, %xmm0             /* c_L */

    movsd 8(%r11), %xmm1
    movsd %xmm1, %xmm2
    subsd %xmm0, %xmm1              /* u_L-c_L */
    addsd %xmm0, %xmm2              /* u_L+c_L */

    movsd 40(%rsi), %xmm3
    mulsd 32(%rsi), %xmm3
    divsd 0(%rsi), %xmm3
    sqrtsd %xmm3, %xmm3             /* c_R */

    movsd 8(%rsi), %xmm4
    movsd %xmm4, %xmm5
    subsd %xmm3, %xmm4              /* u_R-c_R */
    addsd %xmm3, %xmm5              /* u_R+c_R */

    minsd %xmm4, %xmm1
    maxsd %xmm5, %xmm2
    movsd %xmm1, SL(%rsp)
    movsd %xmm2, SR(%rsp)

    /* U_L and F_L. */
    movsd 0(%r11), %xmm0            /* rho_L */
    movsd %xmm0, UL+0(%rsp)
    movsd 8(%r11), %xmm1            /* u_L */

    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2              /* rho_L*u_L */
    movsd %xmm2, UL+8(%rsp)
    movsd %xmm2, FL+0(%rsp)

    movsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    addsd 32(%r11), %xmm3
    movsd %xmm3, FL+8(%rsp)

    movsd %xmm0, %xmm3
    mulsd 16(%r11), %xmm3
    movsd %xmm3, UL+16(%rsp)

    movsd %xmm2, %xmm4
    mulsd 16(%r11), %xmm4
    movsd %xmm4, FL+16(%rsp)

    movsd %xmm0, %xmm3
    mulsd 24(%r11), %xmm3
    movsd %xmm3, UL+24(%rsp)

    movsd %xmm2, %xmm4
    mulsd 24(%r11), %xmm4
    movsd %xmm4, FL+24(%rsp)

    movsd %xmm1, %xmm3
    mulsd %xmm1, %xmm3
    movsd 16(%r11), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd 24(%r11), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3
    mulsd .LC_half(%rip), %xmm3
    addsd 48(%r11), %xmm3           /* E_L */
    movsd %xmm3, UL+32(%rsp)

    addsd 32(%r11), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, FL+32(%rsp)

    /* U_R and F_R. */
    movsd 0(%rsi), %xmm0            /* rho_R */
    movsd %xmm0, UR+0(%rsp)
    movsd 8(%rsi), %xmm1            /* u_R */

    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2              /* rho_R*u_R */
    movsd %xmm2, UR+8(%rsp)
    movsd %xmm2, FR+0(%rsp)

    movsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    addsd 32(%rsi), %xmm3
    movsd %xmm3, FR+8(%rsp)

    movsd %xmm0, %xmm3
    mulsd 16(%rsi), %xmm3
    movsd %xmm3, UR+16(%rsp)

    movsd %xmm2, %xmm4
    mulsd 16(%rsi), %xmm4
    movsd %xmm4, FR+16(%rsp)

    movsd %xmm0, %xmm3
    mulsd 24(%rsi), %xmm3
    movsd %xmm3, UR+24(%rsp)

    movsd %xmm2, %xmm4
    mulsd 24(%rsi), %xmm4
    movsd %xmm4, FR+24(%rsp)

    movsd %xmm1, %xmm3
    mulsd %xmm1, %xmm3
    movsd 16(%rsi), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd 24(%rsi), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3
    mulsd .LC_half(%rip), %xmm3
    addsd 48(%rsi), %xmm3           /* E_R */
    movsd %xmm3, UR+32(%rsp)

    addsd 32(%rsi), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, FR+32(%rsp)

    /* Select HLLE only when hybrid is set and either adjacent cell
       has a nonzero shock flag. */
    testq %r8, %r8
    je .Lhllc
    movq 0(%rcx), %rax
    orq 8(%rcx), %rax
    je .Lhllc
    jmp .Lhlle

.Lhllc:
    movsd SL(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lcopy_FL                   /* S_L >= 0 */

    /* N_R = S_R-u_R and N_L = S_L-u_L. */
    movsd SR(%rsp), %xmm0
    subsd 8(%rsi), %xmm0
    movsd %xmm0, NR(%rsp)

    movsd SL(%rsp), %xmm1
    subsd 8(%r11), %xmm1
    movsd %xmm1, NL(%rsp)

    /* q* numerator. */
    movsd 0(%rsi), %xmm2
    mulsd 8(%rsi), %xmm2
    mulsd %xmm0, %xmm2

    movsd 0(%r11), %xmm3
    mulsd 8(%r11), %xmm3
    mulsd %xmm1, %xmm3

    subsd %xmm3, %xmm2
    addsd 32(%r11), %xmm2
    subsd 32(%rsi), %xmm2

    /* q* denominator and division. */
    movsd 0(%rsi), %xmm3
    mulsd %xmm0, %xmm3
    movsd 0(%r11), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    divsd %xmm3, %xmm2
    movsd %xmm2, QSTAR(%rsp)

    /* p* = rho_L*N_L*(q*-u_L)+p_L. */
    movsd NL(%rsp), %xmm0
    mulsd 0(%r11), %xmm0
    movsd QSTAR(%rsp), %xmm1
    subsd 8(%r11), %xmm1
    mulsd %xmm1, %xmm0
    addsd 32(%r11), %xmm0
    movsd %xmm0, PSTAR(%rsp)

    movsd QSTAR(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lhllc_left                 /* q* >= 0 */

    movsd SR(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jae .Lhllc_right                /* q* < 0 and S_R >= 0 */
    jmp .Lcopy_FR

.Lhllc_left:
    /* D_L = S_L-q*, kept in xmm1. */
    movsd SL(%rsp), %xmm1
    subsd QSTAR(%rsp), %xmm1

    /* A_L = rho_L*N_L/D_L. */
    movsd 0(%r11), %xmm0
    mulsd NL(%rsp), %xmm0
    divsd %xmm1, %xmm0

    movsd %xmm0, USL+0(%rsp)

    movsd %xmm0, %xmm2
    mulsd QSTAR(%rsp), %xmm2
    movsd %xmm2, USL+8(%rsp)

    movsd %xmm0, %xmm2
    mulsd 16(%r11), %xmm2
    movsd %xmm2, USL+16(%rsp)

    movsd %xmm0, %xmm2
    mulsd 24(%r11), %xmm2
    movsd %xmm2, USL+24(%rsp)

    movsd UL+32(%rsp), %xmm2
    mulsd NL(%rsp), %xmm2
    movsd PSTAR(%rsp), %xmm3
    mulsd QSTAR(%rsp), %xmm3
    addsd %xmm3, %xmm2
    movsd 32(%r11), %xmm3
    mulsd 8(%r11), %xmm3
    subsd %xmm3, %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, USL+32(%rsp)

    /* F_L + S_L*(U*_L-U_L), component by component. */
    xorl %eax, %eax
.Lhllc_left_loop:
    movsd FL(%rsp,%rax,1), %xmm0
    movsd USL(%rsp,%rax,1), %xmm1
    subsd UL(%rsp,%rax,1), %xmm1
    mulsd SL(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r9,%rax,1)
    addq $8, %rax
    cmpq $40, %rax
    jne .Lhllc_left_loop
    jmp .Ladvance

.Lhllc_right:
    /* D_R = S_R-q*, kept in xmm1. */
    movsd SR(%rsp), %xmm1
    subsd QSTAR(%rsp), %xmm1

    /* A_R = rho_R*N_R/D_R. */
    movsd 0(%rsi), %xmm0
    mulsd NR(%rsp), %xmm0
    divsd %xmm1, %xmm0

    movsd %xmm0, USR+0(%rsp)

    movsd %xmm0, %xmm2
    mulsd QSTAR(%rsp), %xmm2
    movsd %xmm2, USR+8(%rsp)

    movsd %xmm0, %xmm2
    mulsd 16(%rsi), %xmm2
    movsd %xmm2, USR+16(%rsp)

    movsd %xmm0, %xmm2
    mulsd 24(%rsi), %xmm2
    movsd %xmm2, USR+24(%rsp)

    movsd UR+32(%rsp), %xmm2
    mulsd NR(%rsp), %xmm2
    movsd PSTAR(%rsp), %xmm3
    mulsd QSTAR(%rsp), %xmm3
    addsd %xmm3, %xmm2
    movsd 32(%rsi), %xmm3
    mulsd 8(%rsi), %xmm3
    subsd %xmm3, %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, USR+32(%rsp)

    /* F_R + S_R*(U*_R-U_R), component by component. */
    xorl %eax, %eax
.Lhllc_right_loop:
    movsd FR(%rsp,%rax,1), %xmm0
    movsd USR(%rsp,%rax,1), %xmm1
    subsd UR(%rsp,%rax,1), %xmm1
    mulsd SR(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r9,%rax,1)
    addq $8, %rax
    cmpq $40, %rax
    jne .Lhllc_right_loop
    jmp .Ladvance

.Lhlle:
    movsd SL(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lcopy_FL                    /* S_L > 0 */

    movsd SR(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb .Lcopy_FR                    /* S_R < 0 */

    /* (S_R*F_L-S_L*F_R+S_R*S_L*(U_R-U_L))/(S_R-S_L). */
    xorl %eax, %eax
.Lhlle_loop:
    movsd SR(%rsp), %xmm0
    mulsd FL(%rsp,%rax,1), %xmm0

    movsd SL(%rsp), %xmm1
    mulsd FR(%rsp,%rax,1), %xmm1
    subsd %xmm1, %xmm0

    movsd SR(%rsp), %xmm1
    mulsd SL(%rsp), %xmm1
    movsd UR(%rsp,%rax,1), %xmm2
    subsd UL(%rsp,%rax,1), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    movsd SR(%rsp), %xmm1
    subsd SL(%rsp), %xmm1
    divsd %xmm1, %xmm0

    movsd %xmm0, (%r9,%rax,1)
    addq $8, %rax
    cmpq $40, %rax
    jne .Lhlle_loop
    jmp .Ladvance

.Lcopy_FL:
    movupd FL+0(%rsp), %xmm0
    movupd %xmm0, 0(%r9)
    movupd FL+16(%rsp), %xmm0
    movupd %xmm0, 16(%r9)
    movsd FL+32(%rsp), %xmm0
    movsd %xmm0, 32(%r9)
    jmp .Ladvance

.Lcopy_FR:
    movupd FR+0(%rsp), %xmm0
    movupd %xmm0, 0(%r9)
    movupd FR+16(%rsp), %xmm0
    movupd %xmm0, 16(%r9)
    movsd FR+32(%rsp), %xmm0
    movsd %xmm0, 32(%r9)
    jmp .Ladvance

.Lzero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r9)
    movsd %xmm0, 8(%r9)
    movsd %xmm0, 16(%r9)
    movsd %xmm0, 24(%r9)
    movsd %xmm0, 32(%r9)

.Ladvance:
    addq $56, %r11
    addq $56, %rsi
    addq $8, %rcx
    addq $40, %r9
    decq %r10
    jnz .Lface_loop

    addq $320, %rsp
    ret
    .size spark_riemann, .-spark_riemann

    .section .rodata
    .p2align 3
.LC_half:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
