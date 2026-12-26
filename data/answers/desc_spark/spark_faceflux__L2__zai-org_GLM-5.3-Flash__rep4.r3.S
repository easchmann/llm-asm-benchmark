/* spark_faceflux.S — GNU as, AT&T syntax, x86-64 SysV */
    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

/* load q[f + dd + kk][cc] into rg: cell i is at q + 56*i + 224 + 8*cc */
    .macro CP rg, dd, kk, cc
    lea 56*\dd+56*\kk+224+8*\cc(%r12,%r11,1), %rax
    movsd (%rax), \rg
    .endm

/* flattening factor f~_j for j = f+dd, stored at slot(%rsp) */
    .macro FLATT dd, slot
    CP %xmm0, \dd, 1, 4
    CP %xmm1, \dd, -1, 4
    subsd %xmm1, %xmm0
    movupd .LCABS(%rip), %xmm7
    andpd %xmm7, %xmm0              /* Delta p_j = |p_{j+1} - p_{j-1}| */
    movapd %xmm0, %xmm6
    CP %xmm1, \dd, 2, 4
    CP %xmm2, \dd, -2, 4
    subsd %xmm2, %xmm1              /* p_{j+2} - p_{j-2} */
    andpd %xmm7, %xmm1
    maxsd .LETA99(%rip), %xmm1
    divsd %xmm1, %xmm0              /* b_j */
    movsd .LC085(%rip), %xmm2
    subsd %xmm0, %xmm2              /* 0.85 - b_j */
    movsd .LC085(%rip), %xmm3
    subsd .LC075(%rip), %xmm3       /* 0.10 */
    divsd %xmm3, %xmm2
    minsd .LONE(%rip), %xmm2
    maxsd .LCZERO(%rip), %xmm2
    movapd %xmm2, %xmm5             /* a_j */
    CP %xmm1, \dd, 0, 5             /* gamma_j */
    CP %xmm2, \dd, 0, 4             /* p_j */
    mulsd %xmm1, %xmm2              /* gamma_j p_j */
    movapd %xmm6, %xmm1
    divsd %xmm2, %xmm1              /* Z_j */
    movsd .LC075(%rip), %xmm2
    subsd %xmm1, %xmm2              /* 0.75 - Z_j */
    addsd %xmm2, %xmm2              /* (0.75 - Z_j) / 0.5 */
    minsd .LONE(%rip), %xmm2
    maxsd %xmm5, %xmm2              /* f~_j candidate */
    CP %xmm0, \dd, 1, 1             /* u_{j+1} */
    CP %xmm1, \dd, -1, 1            /* u_{j-1} */
    comisd %xmm1, %xmm0
    jae .Lft1\@
    movsd %xmm2, \slot(%rsp)
    jmp .Lft2\@
.Lft1\@:
    movsd .LONE(%rip), %xmm2
    movsd %xmm2, \slot(%rsp)
.Lft2\@:
    .endm

/* WENO reconstruction for cell f + (ADJ/56 - 4); FS = f_C slot, OS = output
   slot base, SP = 1: store limited q+_C, SP = 0: store limited q-_C */
    .macro RECON1 ADJ, FS, OS, SP
    lea \ADJ(%r12,%r11,1), %rdx
    xor %ecx, %ecx
.Lrv\@:
    mov %rcx, %rax
    shl $3, %rax
    movsd -112(%rdx,%rax,1), %xmm0
    movsd %xmm0, 592(%rsp)
    movsd -56(%rdx,%rax,1), %xmm0
    movsd %xmm0, 600(%rsp)
    movsd (%rdx,%rax,1), %xmm0
    movsd %xmm0, 608(%rsp)
    movsd 56(%rdx,%rax,1), %xmm0
    movsd %xmm0, 616(%rsp)
    movsd 112(%rdx,%rax,1), %xmm0
    movsd %xmm0, 624(%rsp)
    /* beta1..beta3 */
    lea .LBT(%rip), %rdi
    xor %r9d, %r9d
.Lbk\@:
    mov %rdi, %rsi
    add $40, %rsi
    xorps %xmm0, %xmm0
    xor %r8d, %r8d
.Lba\@:
    movsd 592(%rsp,%r8,1), %xmm1
    mulsd (%rdi,%r8,1), %xmm1
    addsd %xmm1, %xmm0
    add $8, %r8d
    cmp $40, %r8d
    jne .Lba\@
    xorps %xmm1, %xmm1
    xor %r8d, %r8d
.Lbb\@:
    movsd 592(%rsp,%r8,1), %xmm2
    mulsd (%rsi,%r8,1), %xmm2
    addsd %xmm2, %xmm1
    add $8, %r8d
    cmp $40, %r8d
    jne .Lbb\@
    mulsd %xmm0, %xmm0
    mulsd %xmm1, %xmm1
    mulsd .LD1312(%rip), %xmm0
    mulsd .LDQ(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 632(%rsp,%r9,8)
    add $80, %rdi
    inc %r9d
    cmp $3, %r9d
    jne .Lbk\@
    movsd 632(%rsp), %xmm3
    subsd 648(%rsp), %xmm3
    movupd .LCABS(%rip), %xmm6
    andpd %xmm6, %xmm3
    movapd %xmm3, %xmm7             /* tau5 = |beta1 - beta3| */
    /* P1, P2, P3, M1, M2, M3 */
    lea .LPT(%rip), %rdi
    xor %r9d, %r9d
.Lpk\@:
    xorps %xmm0, %xmm0
    xor %r8d, %r8d
.Lpi\@:
    movsd 592(%rsp,%r8,1), %xmm1
    mulsd (%rdi,%r8,1), %xmm1
    addsd %xmm1, %xmm0
    add $8, %r8d
    cmp $40, %r8d
    jne .Lpi\@
    movsd %xmm0, 656(%rsp,%r9,8)
    add $40, %rdi
    inc %r9d
    cmp $6, %r9d
    jne .Lpk\@
    movsd 608(%rsp), %xmm5          /* q_0 */
    movsd \FS(%rsp), %xmm4          /* f_C */
    /* alpha^+ (g+ = 0.1, 0.6, 0.3), sum */
    lea .LGP(%rip), %rdi
    xorps %xmm1, %xmm1
    xor %r9d, %r9d
.Lapk\@:
    movsd 632(%rsp,%r9,8), %xmm2
    addsd .LE36(%rip), %xmm2
    movapd %xmm7, %xmm6
    divsd %xmm2, %xmm6
    addsd .LONE(%rip), %xmm6
    mulsd (%rdi,%r9,8), %xmm6
    movsd %xmm6, 704(%rsp,%r9,8)
    addsd %xmm6, %xmm1
    inc %r9d
    cmp $3, %r9d
    jne .Lapk\@
    /* omega^+_k = alpha^+_k / sum, then sum omega P */
    xorps %xmm2, %xmm2
    xor %r9d, %r9d
.Ladotp\@:
    movsd 704(%rsp,%r9,8), %xmm3
    divsd %xmm1, %xmm3
    mulsd 656(%rsp,%r9,8), %xmm3    /* omega^+_k * P_k */
    addsd %xmm3, %xmm2
    inc %r9d
    cmp $3, %r9d
    jne .Ladotp\@
    movsd .LONE(%rip), %xmm0
    subsd %xmm4, %xmm0
    mulsd %xmm4, %xmm2
    mulsd %xmm5, %xmm0
    addsd %xmm0, %xmm2
    movsd %xmm2, 728(%rsp)          /* q+ */
    /* alpha^- (g- = 0.3, 0.6, 0.1), sum */
    lea .LGM(%rip), %rdi
    xorps %xmm1, %xmm1
    xor %r9d, %r9d
.Lamk\@:
    movsd 632(%rsp,%r9,8), %xmm2
    addsd .LE36(%rip), %xmm2
    movapd %xmm7, %xmm6
    divsd %xmm2, %xmm6
    addsd .LONE(%rip), %xmm6
    mulsd (%rdi,%r9,8), %xmm6
    movsd %xmm6, 704(%rsp,%r9,8)
    addsd %xmm6, %xmm1
    inc %r9d
    cmp $3, %r9d
    jne .Lamk\@
    /* omega^-_k = alpha^-_k / sum, then sum omega M */
    xorps %xmm2, %xmm2
    xor %r9d, %r9d
.Lamdot\@:
    movsd 704(%rsp,%r9,8), %xmm3
    divsd %xmm1, %xmm3
    mulsd 680(%rsp,%r9,8), %xmm3    /* omega^-_k * M_k (M1@680, M2@688, M3@696) */
    addsd %xmm3, %xmm2
    inc %r9d
    cmp $3, %r9d
    jne .Lamdot\@
    movsd .LONE(%rip), %xmm0
    subsd %xmm4, %xmm0
    mulsd %xmm4, %xmm2
    mulsd %xmm5, %xmm0
    addsd %xmm0, %xmm2
    movsd %xmm2, 736(%rsp)          /* q- */
    /* limiter: if (q+ - q_0)(q_0 - q-) <= 0, both become q_0 */
    movsd 728(%rsp), %xmm0
    subsd %xmm5, %xmm0              /* q+ - q_0 */
    movsd %xmm5, %xmm1
    subsd 736(%rsp), %xmm1          /* q_0 - q- */
    mulsd %xmm1, %xmm0
    comisd .LCZERO(%rip), %xmm0
    ja .Lkeep\@
    movsd %xmm5, \OS(%rsp,%rax)
    jmp .Lrnd\@
.Lkeep\@:
    .if \SP
    movsd 728(%rsp), %xmm2
    .else
    movsd 736(%rsp), %xmm2
    .endif
    movsd %xmm2, \OS(%rsp,%rax)
.Lrnd\@:
    inc %rcx
    cmp $7, %rcx
    jne .Lrv\@
    .endm

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $800, %rsp
    mov %rsi, %r12                  /* q */
    mov %rdx, %r13                  /* shock */
    mov %rcx, %r15                  /* hybrid */
    mov %r8, %r14                   /* flux */
    movsd %xmm0, (%rsp)             /* tiny */
    movsd %xmm1, 8(%rsp)            /* smalldens */
    movsd %xmm2, 16(%rsp)           /* smallpres */
    movsd %xmm3, 24(%rsp)           /* cvisc */
    mov %rdi, 792(%rsp)             /* n */
    xor %r10d, %r10d                /* f = 0 */
.Lface:
    imul $56, %r10, %r11
    /* flattening */
    FLATT -2, 160
    FLATT -1, 168
    FLATT 0, 176
    FLATT 1, 184
    movsd 160(%rsp), %xmm0
    minsd 168(%rsp), %xmm0
    minsd 176(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)          /* f_A = f_{f-1} */
    movsd 168(%rsp), %xmm0
    minsd 176(%rsp), %xmm0
    minsd 184(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)          /* f_B = f_f */
    /* reconstruction: cell A stores limited q+_A, cell B stores limited q-_B */
    RECON1 168, 192, 32, 1
    RECON1 224, 200, 96, 0
    /* clamp rho, p */
    movsd 32(%rsp), %xmm0
    maxsd 8(%rsp), %xmm0
    movsd %xmm0, 32(%rsp)
    movsd 64(%rsp), %xmm0
    maxsd 16(%rsp), %xmm0
    movsd %xmm0, 64(%rsp)
    movsd 96(%rsp), %xmm0
    maxsd 8(%rsp), %xmm0
    movsd %xmm0, 96(%rsp)
    movsd 128(%rsp), %xmm0
    maxsd 16(%rsp), %xmm0
    movsd %xmm0, 128(%rsp)
    /* degeneracy: rho_s < tiny or p_s < tiny on either side */
    movsd 32(%rsp), %xmm0
    comisd (%rsp), %xmm0
    jb .Lzf
    movsd 64(%rsp), %xmm0
    comisd (%rsp), %xmm0
    jb .Lzf
    movsd 96(%rsp), %xmm0
    comisd (%rsp), %xmm0
    jb .Lzf
    movsd 128(%rsp), %xmm0
    comisd (%rsp), %xmm0
    jb .Lzf
    /* sound speeds */
    movsd 72(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    divsd 32(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 544(%rsp)
    movsd 136(%rsp), %xmm0
    mulsd 128(%rsp), %xmm0
    divsd 96(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 552(%rsp)
    /* S_L, S_R */
    movsd 40(%rsp), %xmm0
    subsd 544(%rsp), %xmm0
    movsd 104(%rsp), %xmm1
    subsd 552(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 560(%rsp)
    movsd 40(%rsp), %xmm0
    addsd 544(%rsp), %xmm0
    movsd 104(%rsp), %xmm1
    addsd 552(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 568(%rsp)
    /* U_L, E_L, F_L */
    movsd 32(%rsp), %xmm0
    movsd %xmm0, 304(%rsp)
    movsd 32(%rsp), %xmm0
    mulsd 40(%rsp), %xmm0
    movsd %xmm0, 312(%rsp)
    movsd %xmm0, 208(%rsp)
    movsd 32(%rsp), %xmm0
    mulsd 48(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)
    movsd 32(%rsp), %xmm0
    mulsd 56(%rsp), %xmm0
    movsd %xmm0, 328(%rsp)
    movsd 40(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 48(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 56(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 32(%rsp), %xmm0
    mulsd .LHALF(%rip), %xmm0
    addsd 80(%rsp), %xmm0
    movsd %xmm0, 336(%rsp)
    movsd 312(%rsp), %xmm0
    mulsd 40(%rsp), %xmm0
    addsd 64(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)
    movsd 312(%rsp), %xmm0
    mulsd 48(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)
    movsd 312(%rsp), %xmm0
    mulsd 56(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)
    movsd 336(%rsp), %xmm0
    addsd 64(%rsp), %xmm0
    mulsd 40(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)
    /* U_R, E_R, F_R */
    movsd 96(%rsp), %xmm0
    movsd %xmm0, 352(%rsp)
    movsd 96(%rsp), %xmm0
    mulsd 104(%rsp), %xmm0
    movsd %xmm0, 360(%rsp)
    movsd %xmm0, 256(%rsp)
    movsd 96(%rsp), %xmm0
    mulsd 112(%rsp), %xmm0
    movsd %xmm0, 368(%rsp)
    movsd 96(%rsp), %xmm0
    mulsd 120(%rsp), %xmm0
    movsd %xmm0, 376(%rsp)
    movsd 104(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 112(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 120(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 96(%rsp), %xmm0
    mulsd .LHALF(%rip), %xmm0
    addsd 144(%rsp), %xmm0
    movsd %xmm0, 384(%rsp)
    movsd 360(%rsp), %xmm0
    mulsd 104(%rsp), %xmm0
    addsd 128(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)
    movsd 360(%rsp), %xmm0
    mulsd 112(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)
    movsd 360(%rsp), %xmm0
    mulsd 120(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)
    movsd 384(%rsp), %xmm0
    addsd 128(%rsp), %xmm0
    mulsd 104(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)
    /* q* */
    movsd 568(%rsp), %xmm1
    subsd 104(%rsp), %xmm1          /* N_R */
    movsd 104(%rsp), %xmm0
    mulsd %xmm1, %xmm0
    mulsd 96(%rsp), %xmm0           /* rho_R u_R N_R */
    movsd 96(%rsp), %xmm3
    mulsd %xmm1, %xmm3              /* rho_R N_R */
    movsd 560(%rsp), %xmm4
    subsd 40(%rsp), %xmm4           /* N_L */
    movsd 40(%rsp), %xmm5
    mulsd %xmm4, %xmm5
    mulsd 32(%rsp), %xmm5           /* rho_L u_L N_L */
    movsd 32(%rsp), %xmm6
    mulsd %xmm4, %xmm6              /* rho_L N_L */
    subsd %xmm5, %xmm0
    addsd 64(%rsp), %xmm0
    subsd 128(%rsp), %xmm0
    subsd %xmm6, %xmm3
    divsd %xmm3, %xmm0
    movsd %xmm0, 576(%rsp)
    /* p* */
    movsd 560(%rsp), %xmm0
    subsd 40(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    movsd 576(%rsp), %xmm1
    subsd 40(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 64(%rsp), %xmm0
    movsd %xmm0, 584(%rsp)
    /* U*_L */
    movsd 560(%rsp), %xmm0
    subsd 40(%rsp), %xmm0           /* N_L */
    movsd 560(%rsp), %xmm1
    subsd 576(%rsp), %xmm1          /* D_L */
    movsd 32(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, %xmm3
    divsd %xmm1, %xmm3
    movsd %xmm3, 400(%rsp)
    mulsd 576(%rsp), %xmm3
    movsd %xmm3, 408(%rsp)
    movsd 400(%rsp), %xmm3
    mulsd 48(%rsp), %xmm3
    movsd %xmm3, 416(%rsp)
    movsd 400(%rsp), %xmm3
    mulsd 56(%rsp), %xmm3
    movsd %xmm3, 424(%rsp)
    movsd 336(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    movsd 584(%rsp), %xmm4
    mulsd 576(%rsp), %xmm4
    addsd %xmm4, %xmm3
    movsd 64(%rsp), %xmm4
    mulsd 40(%rsp), %xmm4
    subsd %xmm4, %xmm3
    divsd %xmm1, %xmm3
    movsd %xmm3, 432(%rsp)
    /* U*_R */
    movsd 568(%rsp), %xmm0
    subsd 104(%rsp), %xmm0          /* N_R */
    movsd 568(%rsp), %xmm1
    subsd 576(%rsp), %xmm1          /* D_R */
    movsd 96(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, %xmm3
    divsd %xmm1, %xmm3
    movsd %xmm3, 448(%rsp)
    mulsd 576(%rsp), %xmm3
    movsd %xmm3, 456(%rsp)
    movsd 448(%rsp), %xmm3
    mulsd 112(%rsp), %xmm3
    movsd %xmm3, 464(%rsp)
    movsd 448(%rsp), %xmm3
    mulsd 120(%rsp), %xmm3
    movsd %xmm3, 472(%rsp)
    movsd 384(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    movsd 584(%rsp), %xmm4
    mulsd 576(%rsp), %xmm4
    addsd %xmm4, %xmm3
    movsd 128(%rsp), %xmm4
    mulsd 104(%rsp), %xmm4
    subsd %xmm4, %xmm3
    divsd %xmm1, %xmm3
    movsd %xmm3, 480(%rsp)
    /* select mode */
    test %r15, %r15
    jz .Lmhl
    mov %r10, %rax
    shl $3, %rax
    lea (%r13,%rax,1), %r8
    mov (%r8), %rax
    or 8(%r8), %rax
    jz .Lmhl                        /* not a shock face */
    movsd 560(%rsp), %xmm0
    comisd .LCZERO(%rip), %xmm0
    ja .Lm0
    movsd 568(%rsp), %xmm0
    comisd .LCZERO(%rip), %xmm0
    jb .Lm3
    mov $4, %edi
    jmp .Lmode
.Lm0:
    xor %edi, %edi
    jmp .Lmode
.Lm3:
    mov $3, %edi
    jmp .Lmode
.Lmhl:
    movsd 560(%rsp), %xmm0
    comisd .LCZERO(%rip), %xmm0
    jae .Lmh0
    movsd 576(%rsp), %xmm0
    comisd .LCZERO(%rip), %xmm0
    jae .Lmh1
    movsd 568(%rsp), %xmm0
    comisd .LCZERO(%rip), %xmm0
    jae .Lmh2
    mov $3, %edi
    jmp .Lmode
.Lmh0:
    xor %edi, %edi
    jmp .Lmode
.Lmh1:
    mov $1, %edi
    jmp .Lmode
.Lmh2:
    mov $2, %edi
.Lmode:
    xor %ecx, %ecx
.Lfv:
    mov %rcx, %rax
    shl $3, %rax
    test %edi, %edi
    jz .Lfc0
    cmp $1, %edi
    je .Lfc1
    cmp $2, %edi
    je .Lfc2
    cmp $3, %edi
    je .Lfc3
    /* HLLE: (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    movsd 208(%rsp,%rax,1), %xmm0
    mulsd 568(%rsp), %xmm0          /* F_L * S_R */
    movsd 256(%rsp,%rax,1), %xmm1
    mulsd 560(%rsp), %xmm1          /* F_R * S_L */
    subsd %xmm1, %xmm0
    movsd 568(%rsp), %xmm1
    mulsd 560(%rsp), %xmm1          /* S_R S_L */
    movsd 352(%rsp,%rax,1), %xmm2
    mulsd %xmm1, %xmm2              /* U_R * S_R S_L */
    movsd 304(%rsp,%rax,1), %xmm3
    mulsd %xmm1, %xmm3              /* U_L * S_R S_L */
    subsd %xmm3, %xmm2              /* S_R S_L (U_R - U_L) */
    addsd %xmm2, %xmm0
    movsd 568(%rsp), %xmm1
    subsd 560(%rsp), %xmm1          /* S_R - S_L */
    divsd %xmm1, %xmm0
    jmp .Lfst
.Lfc0:
    movsd 208(%rsp,%rax,1), %xmm0
    jmp .Lfst
.Lfc1:
    movsd 400(%rsp,%rax,1), %xmm0
    subsd 304(%rsp,%rax,1), %xmm0
    mulsd 560(%rsp), %xmm0
    addsd 208(%rsp,%rax,1), %xmm0
    jmp .Lfst
.Lfc2:
    movsd 448(%rsp,%rax,1), %xmm0
    subsd 352(%rsp,%rax,1), %xmm0
    mulsd 568(%rsp), %xmm0
    addsd 256(%rsp,%rax,1), %xmm0
    jmp .Lfst
.Lfc3:
    movsd 256(%rsp,%rax,1), %xmm0
.Lfst:
    movsd %xmm0, 496(%rsp,%rax,1)
    inc %rcx
    cmp $5, %rcx
    jne .Lfv
    jmp .Lvis
.Lzf:
    pxor %xmm0, %xmm0
    movsd %xmm0, 496(%rsp)
    movsd %xmm0, 504(%rsp)
    movsd %xmm0, 512(%rsp)
    movsd %xmm0, 520(%rsp)
    movsd %xmm0, 528(%rsp)
.Lvis:
    /* artificial viscosity: nu = cvisc * max(u_A - u_B, 0) */
    CP %xmm0, -1, 0, 1
    CP %xmm1, 0, 0, 1
    subsd %xmm1, %xmm0
    maxsd .LCZERO(%rip), %xmm0
    mulsd 24(%rsp), %xmm0
    /* mass: nu (rho_A - rho_B) */
    CP %xmm1, -1, 0, 0
    CP %xmm2, 0, 0, 0
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 496(%rsp), %xmm1
    movsd %xmm1, 496(%rsp)
    /* x-momentum: nu ((rho u)_A - (rho u)_B) */
    CP %xmm1, -1, 0, 0
    CP %xmm2, -1, 0, 1
    mulsd %xmm2, %xmm1
    CP %xmm2, 0, 0, 0
    CP %xmm3, 0, 0, 1
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 504(%rsp), %xmm1
    movsd %xmm1, 504(%rsp)
    /* y-momentum: nu ((rho v)_A - (rho v)_B) */
    CP %xmm1, -1, 0, 0
    CP %xmm2, -1, 0, 2
    mulsd %xmm2, %xmm1
    CP %xmm2, 0, 0, 0
    CP %xmm3, 0, 0, 2
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 512(%rsp), %xmm1
    movsd %xmm1, 512(%rsp)
    /* z-momentum: nu ((rho w)_A - (rho w)_B) */
    CP %xmm1, -1, 0, 0
    CP %xmm2, -1, 0, 3
    mulsd %xmm2, %xmm1
    CP %xmm2, 0, 0, 0
    CP %xmm3, 0, 0, 3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 520(%rsp), %xmm1
    movsd %xmm1, 520(%rsp)
    /* energy: nu (E^v_A - E^v_B), E^v = 1/2 rho |u|^2 + eps */
    CP %xmm1, -1, 0, 1
    CP %xmm2, -1, 0, 2
    CP %xmm3, -1, 0, 3
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm1
    CP %xmm2, -1, 0, 0
    mulsd %xmm2, %xmm1
    mulsd .LHALF(%rip), %xmm1
    CP %xmm2, -1, 0, 6
    addsd %xmm2, %xmm1              /* E^v_A */
    CP %xmm2, 0, 0, 1
    CP %xmm3, 0, 0, 2
    CP %xmm4, 0, 0, 3
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm2
    CP %xmm3, 0, 0, 0
    mulsd %xmm3, %xmm2
    mulsd .LHALF(%rip), %xmm2
    CP %xmm3, 0, 0, 6
    addsd %xmm3, %xmm2              /* E^v_B */
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 528(%rsp), %xmm1
    movsd %xmm1, 528(%rsp)
    /* store flux[5*f + v] */
    mov %r10, %rax
    shl $3, %rax
    lea (%rax,%rax,4), %r9
    add %r14, %r9
    xor %ecx, %ecx
.Lstf:
    mov %rcx, %rax
    shl $3, %rax
    movsd 496(%rsp,%rax,1), %xmm0
    movsd %xmm0, (%r9,%rax,1)
    inc %rcx
    cmp $5, %rcx
    jne .Lstf
    inc %r10
    mov 792(%rsp), %rax
    cmp %rax, %r10
    jle .Lface
    add $800, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size spark_faceflux, .-spark_faceflux

    .section .rodata
.LCABS:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.LETA99:
    .double 1e-99
.LC085:
    .double 0.85
.LC075:
    .double 0.75
.LONE:
    .double 1.0
.LCZERO:
    .double 0.0
.LHALF:
    .double 0.5
.LD1312:
    .double 1.0833333333333333
.LDQ:
    .double 0.25
.LE36:
    .double 1e-36
.LGP:
    .double 0.1
    .double 0.6
    .double 0.3
.LGM:
    .double 0.3
    .double 0.6
    .double 0.1
/* beta rows: [a-row(5), b-row(5)] x 3, over s_{-2..2} */
.LBT:
    .double 1.0, -2.0, 1.0, 0.0, 0.0
    .double 1.0, -4.0, 3.0, 0.0, 0.0
    .double 0.0, 1.0, -2.0, 1.0, 0.0
    .double 0.0, 1.0, 0.0, -1.0, 0.0
    .double 0.0, 0.0, 1.0, -2.0, 1.0
    .double 0.0, 0.0, 3.0, -4.0, 1.0
/* P1, P2, P3, M1, M2, M3 rows over (s_{-2}, s_{-1}, s_0, s_1, s_2) */
.LPT:
    .double 0.333333333333333333, -1.166666666666666667, 1.833333333333333333, 0.0, 0.0
    .double 0.0, -0.166666666666666667, 0.833333333333333333, 0.333333333333333333, 0.0
    .double 0.0, 0.0, 0.333333333333333333, 0.833333333333333333, -0.166666666666666667
    .double -0.166666666666666667, 0.833333333333333333, 0.333333333333333333, 0.0, 0.0
    .double 0.0, 0.333333333333333333, 0.833333333333333333, -0.166666666666666667, 0.0
    .double 0.0, 0.0, 1.833333333333333333, -1.166666666666666667, 0.333333333333333333
    .section .note.GNU-stack,"",@progbits
