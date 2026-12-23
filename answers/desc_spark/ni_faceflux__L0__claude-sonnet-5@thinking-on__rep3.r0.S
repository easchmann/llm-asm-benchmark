/* ni_faceflux - x86-64 SysV AT&T syntax, SSE2 only */

.text
.globl ni_faceflux
.type ni_faceflux,@function

/* stack frame offsets (bytes from rsp) */
.equ QM,       0
.equ QP,       56
.equ PREVP,    112
.equ CP1,      168
.equ CP2,      176
.equ CP3,      184
.equ CM1,      192
.equ CM2,      200
.equ CM3,      208
.equ B1,       216
.equ B2,       224
.equ B3,       232
.equ TAU,      240
.equ UPV,      248
.equ UMV,      256
.equ DP,       264
.equ AL,       272
.equ AR,       280
.equ SL,       288
.equ SR,       296
.equ LM,       304
.equ RM,       312
.equ CONTACT,  320
.equ PSTAR,    328
.equ UL,       336
.equ UR,       376
.equ FL,       416
.equ FR,       456
.equ US,       496
.equ NU,       536
.equ UA,       544
.equ UB,       584
.equ FRAMESZ,  624

ni_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12          /* n */
    mov %rsi, %r13          /* q */
    mov %rdx, %r14           /* shock */
    mov %rcx, %r15           /* hybrid */
    mov %r8,  %rbx           /* flux */

    movsd %xmm3, %xmm12       /* cvisc */
    movsd %xmm0, %xmm13       /* tiny */
    movsd %xmm1, %xmm14       /* smalldens */
    movsd %xmm2, %xmm15       /* smallpres */
    movsd ABSMASK(%rip), %xmm11

    sub $FRAMESZ, %rsp

    mov $-1, %rbp

outer_loop:
    cmp %r12, %rbp
    jg outer_end

    mov %rbp, %r9
    imul $56, %r9
    add %r13, %r9            /* r9 = BASE = q + 56*c */

    /* ---------- flattening ---------- */
    movsd 256(%r9), %xmm0
    subsd 144(%r9), %xmm0
    andpd %xmm11, %xmm0
    movsd %xmm0, DP(%rsp)

    movsd 312(%r9), %xmm1
    subsd 88(%r9), %xmm1
    andpd %xmm11, %xmm1
    movsd C1E99(%rip), %xmm2
    maxsd %xmm1, %xmm2
    divsd %xmm2, %xmm0       /* xmm0 = b */

    movsd 208(%r9), %xmm4
    mulsd 200(%r9), %xmm4
    movsd DP(%rsp), %xmm5
    divsd %xmm4, %xmm5       /* xmm5 = z */

    movsd C085(%rip), %xmm6
    subsd %xmm0, %xmm6
    movsd C01(%rip), %xmm7
    divsd %xmm7, %xmm6       /* a */
    movsd C1(%rip), %xmm7
    minsd %xmm7, %xmm6
    pxor %xmm7, %xmm7
    maxsd %xmm7, %xmm6       /* xmm6 = a */

    movsd 232(%r9), %xmm8
    movsd 176(%r9), %xmm9
    comisd %xmm9, %xmm8
    jb flat_true
    movsd C1(%rip), %xmm10
    jmp flat_minimize
flat_true:
    movsd C075(%rip), %xmm1
    subsd %xmm5, %xmm1
    movsd C050(%rip), %xmm2
    divsd %xmm2, %xmm1
    movsd C1(%rip), %xmm2
    minsd %xmm2, %xmm1
    movsd %xmm6, %xmm10
    maxsd %xmm1, %xmm10
flat_minimize:
    movsd C1(%rip), %xmm4
    minsd %xmm4, %xmm10      /* xmm10 = f */

    /* ---------- reconstruct loop v=0..6 ---------- */
    xor %r10, %r10
recon_loop:
    mov %r10, %r11
    shl $3, %r11

    movsd 56(%r9,%r11,1), %xmm0
    movsd 112(%r9,%r11,1), %xmm1
    movsd 168(%r9,%r11,1), %xmm2
    movsd 224(%r9,%r11,1), %xmm3
    movsd 280(%r9,%r11,1), %xmm4

    /* cp1 */
    movsd %xmm0, %xmm5
    mulsd C2(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd C7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd C11(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd C6(%rip), %xmm5
    movsd %xmm5, CP1(%rsp)

    /* cp2 */
    pxor %xmm5, %xmm5
    subsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd C5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd C2(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd C6(%rip), %xmm5
    movsd %xmm5, CP2(%rsp)

    /* cp3 */
    movsd %xmm2, %xmm5
    mulsd C2(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd C5(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    divsd C6(%rip), %xmm5
    movsd %xmm5, CP3(%rsp)

    /* cm1 */
    pxor %xmm5, %xmm5
    subsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd C5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd C2(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd C6(%rip), %xmm5
    movsd %xmm5, CM1(%rsp)

    /* cm2 */
    movsd %xmm1, %xmm5
    mulsd C2(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd C5(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    divsd C6(%rip), %xmm5
    movsd %xmm5, CM2(%rsp)

    /* cm3 */
    movsd %xmm2, %xmm5
    mulsd C11(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd C7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd C2(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd C6(%rip), %xmm5
    movsd %xmm5, CM3(%rsp)

    /* b1 */
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd C2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd C1312(%rip), %xmm5
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd C4(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd C3(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    mulsd C025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, B1(%rsp)

    /* b2 */
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd C2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    mulsd C1312(%rip), %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd C025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, B2(%rsp)

    /* b3 */
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    mulsd C2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd C1312(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd C3(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd C4(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd C025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, B3(%rsp)

    movsd B1(%rsp), %xmm5
    subsd B3(%rsp), %xmm5
    andpd %xmm11, %xmm5
    movsd %xmm5, TAU(%rsp)

    movsd B1(%rsp), %xmm5
    addsd C1EM36(%rip), %xmm5
    movsd TAU(%rsp), %xmm6
    divsd %xmm5, %xmm6
    movsd C1(%rip), %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, B1(%rsp)

    movsd B2(%rsp), %xmm5
    addsd C1EM36(%rip), %xmm5
    movsd TAU(%rsp), %xmm6
    divsd %xmm5, %xmm6
    movsd C1(%rip), %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, B2(%rsp)

    movsd B3(%rsp), %xmm5
    addsd C1EM36(%rip), %xmm5
    movsd TAU(%rsp), %xmm6
    divsd %xmm5, %xmm6
    movsd C1(%rip), %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, B3(%rsp)

    /* up */
    movsd B1(%rsp), %xmm5
    mulsd C01(%rip), %xmm5
    movsd B2(%rsp), %xmm6
    mulsd C06(%rip), %xmm6
    movsd B3(%rsp), %xmm7
    mulsd C03(%rip), %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    movsd %xmm5, %xmm9
    divsd %xmm8, %xmm9
    mulsd CP1(%rsp), %xmm9
    movsd %xmm6, %xmm0
    divsd %xmm8, %xmm0
    mulsd CP2(%rsp), %xmm0
    addsd %xmm0, %xmm9
    movsd %xmm7, %xmm0
    divsd %xmm8, %xmm0
    mulsd CP3(%rsp), %xmm0
    addsd %xmm0, %xmm9
    movsd %xmm9, UPV(%rsp)

    /* um */
    movsd B1(%rsp), %xmm5
    mulsd C03(%rip), %xmm5
    movsd B2(%rsp), %xmm6
    mulsd C06(%rip), %xmm6
    movsd B3(%rsp), %xmm7
    mulsd C01(%rip), %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    movsd %xmm5, %xmm9
    divsd %xmm8, %xmm9
    mulsd CM1(%rsp), %xmm9
    movsd %xmm6, %xmm0
    divsd %xmm8, %xmm0
    mulsd CM2(%rsp), %xmm0
    addsd %xmm0, %xmm9
    movsd %xmm7, %xmm0
    divsd %xmm8, %xmm0
    mulsd CM3(%rsp), %xmm0
    addsd %xmm0, %xmm9
    movsd %xmm9, UMV(%rsp)

    movsd UMV(%rsp), %xmm5
    mulsd %xmm10, %xmm5
    movsd C1(%rip), %xmm6
    subsd %xmm10, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, UMV(%rsp)

    movsd UPV(%rsp), %xmm5
    mulsd %xmm10, %xmm5
    movsd C1(%rip), %xmm6
    subsd %xmm10, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, UPV(%rsp)

    movsd UPV(%rsp), %xmm5
    subsd %xmm2, %xmm5
    movsd %xmm2, %xmm6
    subsd UMV(%rsp), %xmm6
    mulsd %xmm6, %xmm5
    pxor %xmm6, %xmm6
    comisd %xmm6, %xmm5
    jbe mono_set
    jmp mono_done
mono_set:
    movsd %xmm2, UMV(%rsp)
    movsd %xmm2, UPV(%rsp)
mono_done:
    movsd UMV(%rsp), %xmm0
    movsd %xmm0, QM(%rsp,%r11,1)
    movsd UPV(%rsp), %xmm0
    movsd %xmm0, QP(%rsp,%r11,1)

    inc %r10
    cmp $7, %r10
    jl recon_loop

    /* clamp qm/qp DENS/PRES */
    movsd QM(%rsp), %xmm0
    maxsd %xmm14, %xmm0
    movsd %xmm0, QM(%rsp)
    movsd QM+32(%rsp), %xmm0
    maxsd %xmm15, %xmm0
    movsd %xmm0, QM+32(%rsp)
    movsd QP(%rsp), %xmm0
    maxsd %xmm14, %xmm0
    movsd %xmm0, QP(%rsp)
    movsd QP+32(%rsp), %xmm0
    maxsd %xmm15, %xmm0
    movsd %xmm0, QP+32(%rsp)

    cmp $0, %rbp
    jl copy_qp

    mov %rbp, %rax
    imul $40, %rax
    add %rbx, %rax
    mov %rax, %r8

    xor %r10d, %r10d
    test %r15, %r15
    jz hll_flag_done
    mov %rbp, %rax
    imul $8, %rax
    add %r14, %rax
    mov (%rax), %rcx
    mov 8(%rax), %rdx
    or %rdx, %rcx
    jz hll_flag_done
    mov $1, %r10d
hll_flag_done:

    movsd PREVP(%rsp), %xmm0
    movsd QM(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd PREVP+32(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd QM+32(%rsp), %xmm1
    minsd %xmm1, %xmm0
    comisd %xmm13, %xmm0
    jb riemann_zero

    movsd PREVP+40(%rsp), %xmm0
    mulsd PREVP+32(%rsp), %xmm0
    movsd PREVP(%rsp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, AL(%rsp)

    movsd QM+40(%rsp), %xmm0
    mulsd QM+32(%rsp), %xmm0
    movsd QM(%rsp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, AR(%rsp)

    movsd PREVP+8(%rsp), %xmm0
    subsd AL(%rsp), %xmm0
    movsd QM+8(%rsp), %xmm1
    subsd AR(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, SL(%rsp)

    movsd PREVP+8(%rsp), %xmm0
    addsd AL(%rsp), %xmm0
    movsd QM+8(%rsp), %xmm1
    addsd AR(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, SR(%rsp)

    /* cons(L,ul) */
    movsd PREVP(%rsp), %xmm0
    movsd %xmm0, UL(%rsp)
    movsd PREVP+8(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, UL+8(%rsp)
    movsd PREVP+16(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, UL+16(%rsp)
    movsd PREVP+24(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, UL+24(%rsp)
    movsd PREVP+8(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    movsd PREVP+16(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd PREVP+24(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd C05(%rip), %xmm1
    movsd PREVP+48(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, UL+32(%rsp)

    /* cons(R,ur) */
    movsd QM(%rsp), %xmm0
    movsd %xmm0, UR(%rsp)
    movsd QM+8(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, UR+8(%rsp)
    movsd QM+16(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, UR+16(%rsp)
    movsd QM+24(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, UR+24(%rsp)
    movsd QM+8(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    movsd QM+16(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd QM+24(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd C05(%rip), %xmm1
    movsd QM+48(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, UR+32(%rsp)

    /* phys(L,ul,fl) */
    movsd PREVP+8(%rsp), %xmm0
    movsd UL(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, FL(%rsp)
    movsd UL+8(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd PREVP+32(%rsp), %xmm1
    movsd %xmm1, FL+8(%rsp)
    movsd UL+16(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, FL+16(%rsp)
    movsd UL+24(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, FL+24(%rsp)
    movsd UL+32(%rsp), %xmm1
    addsd PREVP+32(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, FL+32(%rsp)

    /* phys(R,ur,fr) */
    movsd QM+8(%rsp), %xmm0
    movsd UR(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, FR(%rsp)
    movsd UR+8(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd QM+32(%rsp), %xmm1
    movsd %xmm1, FR+8(%rsp)
    movsd UR+16(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, FR+16(%rsp)
    movsd UR+24(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, FR+24(%rsp)
    movsd UR+32(%rsp), %xmm1
    addsd QM+32(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, FR+32(%rsp)

    test %r10, %r10
    jnz do_hll
    jmp do_exact

do_hll:
    movsd SL(%rsp), %xmm0
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja hll_left
    movsd SR(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb hll_right
    jmp hll_mid
hll_left:
    .irp OFF,0,8,16,24,32
    movsd FL+\OFF(%rsp), %xmm0
    movsd %xmm0, \OFF(%r8)
    .endr
    jmp riemann_done
hll_right:
    .irp OFF,0,8,16,24,32
    movsd FR+\OFF(%rsp), %xmm0
    movsd %xmm0, \OFF(%r8)
    .endr
    jmp riemann_done
hll_mid:
    movsd SR(%rsp), %xmm8
    movsd SL(%rsp), %xmm9
    movsd %xmm8, %xmm7
    subsd %xmm9, %xmm7
    movsd %xmm8, %xmm6
    mulsd %xmm9, %xmm6
    .irp OFF,0,8,16,24,32
    movsd FL+\OFF(%rsp), %xmm0
    mulsd %xmm8, %xmm0
    movsd FR+\OFF(%rsp), %xmm1
    mulsd %xmm9, %xmm1
    subsd %xmm1, %xmm0
    movsd UR+\OFF(%rsp), %xmm2
    subsd UL+\OFF(%rsp), %xmm2
    mulsd %xmm6, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm7, %xmm0
    movsd %xmm0, \OFF(%r8)
    .endr
    jmp riemann_done

do_exact:
    movsd SL(%rsp), %xmm0
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae exact_left
    movsd SR(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb exact_right
    jmp exact_mid
exact_left:
    .irp OFF,0,8,16,24,32
    movsd FL+\OFF(%rsp), %xmm0
    movsd %xmm0, \OFF(%r8)
    .endr
    jmp riemann_done
exact_right:
    .irp OFF,0,8,16,24,32
    movsd FR+\OFF(%rsp), %xmm0
    movsd %xmm0, \OFF(%r8)
    .endr
    jmp riemann_done
exact_mid:
    movsd SL(%rsp), %xmm0
    subsd PREVP+8(%rsp), %xmm0
    mulsd PREVP(%rsp), %xmm0
    movsd %xmm0, LM(%rsp)

    movsd SR(%rsp), %xmm0
    subsd QM+8(%rsp), %xmm0
    mulsd QM(%rsp), %xmm0
    movsd %xmm0, RM(%rsp)

    movsd RM(%rsp), %xmm0
    mulsd QM+8(%rsp), %xmm0
    movsd LM(%rsp), %xmm1
    mulsd PREVP+8(%rsp), %xmm1
    subsd %xmm1, %xmm0
    addsd PREVP+32(%rsp), %xmm0
    subsd QM+32(%rsp), %xmm0
    movsd RM(%rsp), %xmm1
    subsd LM(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, CONTACT(%rsp)

    movsd CONTACT(%rsp), %xmm0
    subsd PREVP+8(%rsp), %xmm0
    mulsd LM(%rsp), %xmm0
    addsd PREVP+32(%rsp), %xmm0
    movsd %xmm0, PSTAR(%rsp)

    movsd CONTACT(%rsp), %xmm0
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb exact_use_R_star

    movsd SL(%rsp), %xmm2
    movsd %xmm2, %xmm3
    subsd PREVP+8(%rsp), %xmm3
    movsd %xmm2, %xmm4
    subsd CONTACT(%rsp), %xmm4
    movsd PREVP(%rsp), %xmm5
    mulsd %xmm3, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, US(%rsp)
    movsd UL+16(%rsp), %xmm5
    mulsd %xmm3, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, US+16(%rsp)
    movsd UL+24(%rsp), %xmm5
    mulsd %xmm3, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, US+24(%rsp)
    movsd US(%rsp), %xmm5
    mulsd CONTACT(%rsp), %xmm5
    movsd %xmm5, US+8(%rsp)
    movsd UL+32(%rsp), %xmm5
    mulsd %xmm3, %xmm5
    movsd PSTAR(%rsp), %xmm6
    mulsd CONTACT(%rsp), %xmm6
    addsd %xmm6, %xmm5
    movsd PREVP+32(%rsp), %xmm6
    mulsd PREVP+8(%rsp), %xmm6
    subsd %xmm6, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, US+32(%rsp)

    .irp OFF,0,8,16,24,32
    movsd US+\OFF(%rsp), %xmm0
    subsd UL+\OFF(%rsp), %xmm0
    mulsd SL(%rsp), %xmm0
    addsd FL+\OFF(%rsp), %xmm0
    movsd %xmm0, \OFF(%r8)
    .endr
    jmp riemann_done

exact_use_R_star:
    movsd SR(%rsp), %xmm2
    movsd %xmm2, %xmm3
    subsd QM+8(%rsp), %xmm3
    movsd %xmm2, %xmm4
    subsd CONTACT(%rsp), %xmm4
    movsd QM(%rsp), %xmm5
    mulsd %xmm3, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, US(%rsp)
    movsd UR+16(%rsp), %xmm5
    mulsd %xmm3, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, US+16(%rsp)
    movsd UR+24(%rsp), %xmm5
    mulsd %xmm3, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, US+24(%rsp)
    movsd US(%rsp), %xmm5
    mulsd CONTACT(%rsp), %xmm5
    movsd %xmm5, US+8(%rsp)
    movsd UR+32(%rsp), %xmm5
    mulsd %xmm3, %xmm5
    movsd PSTAR(%rsp), %xmm6
    mulsd CONTACT(%rsp), %xmm6
    addsd %xmm6, %xmm5
    movsd QM+32(%rsp), %xmm6
    mulsd QM+8(%rsp), %xmm6
    subsd %xmm6, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, US+32(%rsp)

    .irp OFF,0,8,16,24,32
    movsd US+\OFF(%rsp), %xmm0
    subsd UR+\OFF(%rsp), %xmm0
    mulsd SR(%rsp), %xmm0
    addsd FR+\OFF(%rsp), %xmm0
    movsd %xmm0, \OFF(%r8)
    .endr
    jmp riemann_done

riemann_zero:
    pxor %xmm0, %xmm0
    movsd %xmm0, 0(%r8)
    movsd %xmm0, 8(%r8)
    movsd %xmm0, 16(%r8)
    movsd %xmm0, 24(%r8)
    movsd %xmm0, 32(%r8)

riemann_done:
    pxor %xmm0, %xmm0
    comisd %xmm0, %xmm12
    je copy_qp

    movsd 120(%r9), %xmm0
    subsd 176(%r9), %xmm0
    pxor %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm0, NU(%rsp)

    movsd 112(%r9), %xmm0
    movsd %xmm0, UA(%rsp)
    movsd 120(%r9), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, UA+8(%rsp)
    movsd 128(%r9), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, UA+16(%rsp)
    movsd 136(%r9), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, UA+24(%rsp)
    movsd 120(%r9), %xmm1
    mulsd %xmm1, %xmm1
    movsd 128(%r9), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 136(%r9), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd C05(%rip), %xmm1
    movsd 160(%r9), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, UA+32(%rsp)

    movsd 168(%r9), %xmm0
    movsd %xmm0, UB(%rsp)
    movsd 176(%r9), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, UB+8(%rsp)
    movsd 184(%r9), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, UB+16(%rsp)
    movsd 192(%r9), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, UB+24(%rsp)
    movsd 176(%r9), %xmm1
    mulsd %xmm1, %xmm1
    movsd 184(%r9), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 192(%r9), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd C05(%rip), %xmm1
    movsd 216(%r9), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, UB+32(%rsp)

    .irp OFF,0,8,16,24,32
    movsd UA+\OFF(%rsp), %xmm0
    subsd UB+\OFF(%rsp), %xmm0
    mulsd NU(%rsp), %xmm0
    addsd \OFF(%r8), %xmm0
    movsd %xmm0, \OFF(%r8)
    .endr

copy_qp:
    .irp OFF,0,8,16,24,32,40,48
    movsd QP+\OFF(%rsp), %xmm0
    movsd %xmm0, PREVP+\OFF(%rsp)
    .endr

    inc %rbp
    jmp outer_loop

outer_end:
    add $FRAMESZ, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size ni_faceflux, .-ni_faceflux

.section .rodata
.align 8
C1E99:   .double 1.0e-99
C1EM36:  .double 1.0e-36
C085:    .double 0.85
C01:     .double 0.1
C06:     .double 0.6
C03:     .double 0.3
C075:    .double 0.75
C050:    .double 0.50
C1:      .double 1.0
C2:      .double 2.0
C3:      .double 3.0
C4:      .double 4.0
C5:      .double 5.0
C6:      .double 6.0
C7:      .double 7.0
C11:     .double 11.0
C1312:   .double 1.0833333333333333
C025:    .double 0.25
C05:     .double 0.5
.align 16
ABSMASK: .quad 0x7FFFFFFFFFFFFFFF
         .quad 0
