.section .rodata
.align 16
.LC_0_85:    .double 0.85
.LC_0_75:    .double 0.75
.LC_10_0:    .double 10.0
.LC_2_0:     .double 2.0
.LC_1e_99:   .double 1e-99
.LC_1_0:     .double 1.0
.LC_0_0:     .double 0.0
.LC_absmask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.section .text
.globl spark_flattening
.type spark_flattening, @function
spark_flattening:
    /* Save callee-saved XMM registers (%xmm8-%xmm15) */
    sub $128, %rsp
    movaps %xmm8, 0(%rsp)
    movaps %xmm9, 16(%rsp)
    movaps %xmm10, 32(%rsp)
    movaps %xmm11, 48(%rsp)
    movaps %xmm12, 64(%rsp)
    movaps %xmm13, 80(%rsp)
    movaps %xmm14, 96(%rsp)
    movaps %xmm15, 112(%rsp)

    /* Load constants into xmm8-xmm15 */
    movsd .LC_0_85(%rip), %xmm8      /* 0.85 */
    movsd .LC_0_75(%rip), %xmm9      /* 0.75 */
    movsd .LC_10_0(%rip), %xmm10     /* 10.0 */
    movsd .LC_2_0(%rip), %xmm11      /* 2.0 */
    movsd .LC_1e_99(%rip), %xmm12    /* 1e-99 */
    movsd .LC_1_0(%rip), %xmm13      /* 1.0 */
    movsd .LC_0_0(%rip), %xmm14      /* 0.0 */
    movapd .LC_absmask(%rip), %xmm15 /* abs mask (sign bit clear) */

    /* Arguments: n in %rdi, q in %rsi, flat in %rdx */
    mov %rdi, %rcx            /* rcx = n (loop counter) */
    /* %rsi = q pointer (cell -3), will be advanced */
    /* %rdx = flat pointer, will be advanced */

    test %rcx, %rcx
    jz .Lrestore

.Lloop_i:
    /* Initialize m = 1.0 (in %xmm0) */
    movsd %xmm13, %xmm0

    /* ============================================================
     * Iteration 0: ii = i-1
     * Offsets from %rsi (cell i-3):
     * Cell i-3: base
     * Cell i-2: +56  -> PRES @ 88
     * Cell i-1: +112 -> PRES @ 144, VELX @ 120, GAMC @ 152
     * Cell i  : +168 -> PRES @ 200, VELX @ 176, GAMC @ 208
     * Cell i+1: +224 -> PRES @ 256, VELX @ 232
     * Cell i+2: +280 -> PRES @ 312
     * Cell i+3: +336 -> PRES @ 368
     *
     * ii = i-1:
     * dp   = P(i)   - P(i-2) = 200 - 88
     * dp2  = P(i+1) - P(i-3) = 256 - 32
     * z    = ad / (GAMC(i-1)*P(i-1)) = ad / (152 * 144)
     * cond = VELX(i) < VELX(i-2)   = 176 < 64
     * ============================================================ */
    movsd 200(%rsi), %xmm4       /* Pp1 = P(i) */
    subsd 88(%rsi), %xmm4        /* dp = Pp1 - Pm1 */
    andpd %xmm15, %xmm4          /* ad = |dp| (in %xmm4) */
    movsd %xmm4, %xmm1           /* save ad in %xmm1 */

    movsd 256(%rsi), %xmm5       /* Pp2 = P(i+1) */
    subsd 32(%rsi), %xmm5        /* dp2 = Pp2 - Pm2 */
    andpd %xmm15, %xmm5          /* ad2 = |dp2| (in %xmm5) */

    maxsd %xmm12, %xmm5          /* denom = max(ad2, 1e-99) */
    divsd %xmm5, %xmm1           /* beta = ad / denom (in %xmm1) */

    /* z = ad / (GAMC * P) */
    movsd 152(%rsi), %xmm5       /* GAMC(i-1) */
    mulsd 144(%rsi), %xmm5       /* GAMC * P */
    divsd %xmm5, %xmm4           /* z = ad / (GAMC*P) (in %xmm4) */

    /* f = (0.85 - beta) * 10.0 */
    movsd %xmm8, %xmm5           /* 0.85 */
    subsd %xmm1, %xmm5           /* 0.85 - beta */
    mulsd %xmm10, %xmm5          /* * 10.0 */
    maxsd %xmm14, %xmm5          /* clamp low 0 */
    minsd %xmm13, %xmm5          /* clamp high 1 -> f in %xmm5 */

    /* if (VELX(i) < VELX(i-2))  176 < 64 */
    movsd 64(%rsi), %xmm6        /* VELXm1 */
    movsd 176(%rsi), %xmm7       /* VELXp1 */
    comisd %xmm7, %xmm6          /* compare VELXm1 - VELXp1 */
    ja .Lthen_0                  /* jump if VELXm1 > VELXp1 (i.e. VELXp1 < VELXm1) */

    /* else f = 1.0 */
    movsd %xmm13, %xmm5
    jmp .Lendif_0

.Lthen_0:
    /* fz = (0.75 - z) * 2.0 */
    movsd %xmm9, %xmm6           /* 0.75 */
    subsd %xmm4, %xmm6           /* 0.75 - z */
    mulsd %xmm11, %xmm6          /* * 2.0 */
    maxsd %xmm14, %xmm6
    minsd %xmm13, %xmm6          /* fz in %xmm6 */
    maxsd %xmm6, %xmm5           /* f = max(f, fz) */

.Lendif_0:
    minsd %xmm5, %xmm0           /* m = min(m, f) */

    /* ============================================================
     * Iteration 1: ii = i
     * dp   = P(i+1) - P(i-1) = 256 - 144
     * dp2  = P(i+2) - P(i-2) = 312 - 88
     * z    = ad / (GAMC(i)*P(i)) = ad / (208 * 200)
     * cond = VELX(i+1) < VELX(i-1) = 232 < 120
     * ============================================================ */
    movsd 256(%rsi), %xmm4       /* Pp1 = P(i+1) */
    subsd 144(%rsi), %xmm4       /* dp */
    andpd %xmm15, %xmm4          /* ad */
    movsd %xmm4, %xmm1           /* save ad */

    movsd 312(%rsi), %xmm5       /* Pp2 = P(i+2) */
    subsd 88(%rsi), %xmm5        /* dp2 */
    andpd %xmm15, %xmm5          /* ad2 */

    maxsd %xmm12, %xmm5
    divsd %xmm5, %xmm1           /* beta */

    movsd 208(%rsi), %xmm5       /* GAMC(i) */
    mulsd 200(%rsi), %xmm5       /* GAMC * P */
    divsd %xmm5, %xmm4           /* z */

    movsd %xmm8, %xmm5           /* 0.85 */
    subsd %xmm1, %xmm5
    mulsd %xmm10, %xmm5
    maxsd %xmm14, %xmm5
    minsd %xmm13, %xmm5          /* f */

    movsd 120(%rsi), %xmm6       /* VELXm1 */
    movsd 232(%rsi), %xmm7       /* VELXp1 */
    comisd %xmm7, %xmm6
    ja .Lthen_1

    movsd %xmm13, %xmm5
    jmp .Lendif_1

.Lthen_1:
    movsd %xmm9, %xmm6
    subsd %xmm4, %xmm6
    mulsd %xmm11, %xmm6
    maxsd %xmm14, %xmm6
    minsd %xmm13, %xmm6
    maxsd %xmm6, %xmm5

.Lendif_1:
    minsd %xmm5, %xmm0

    /* ============================================================
     * Iteration 2: ii = i+1
     * dp   = P(i+2) - P(i)   = 312 - 200
     * dp2  = P(i+3) - P(i-1) = 368 - 144
     * z    = ad / (GAMC(i+1)*P(i+1)) = ad / (264 * 256)
     * cond = VELX(i+2) < VELX(i) = 288 < 176
     * ============================================================ */
    movsd 312(%rsi), %xmm4       /* Pp1 = P(i+2) */
    subsd 200(%rsi), %xmm4       /* dp */
    andpd %xmm15, %xmm4          /* ad */
    movsd %xmm4, %xmm1           /* save ad */

    movsd 368(%rsi), %xmm5       /* Pp2 = P(i+3) */
    subsd 144(%rsi), %xmm5       /* dp2 */
    andpd %xmm15, %xmm5          /* ad2 */

    maxsd %xmm12, %xmm5
    divsd %xmm5, %xmm1           /* beta */

    movsd 264(%rsi), %xmm5       /* GAMC(i+1) */
    mulsd 256(%rsi), %xmm5       /* GAMC * P */
    divsd %xmm5, %xmm4           /* z */

    movsd %xmm8, %xmm5
    subsd %xmm1, %xmm5
    mulsd %xmm10, %xmm5
    maxsd %xmm14, %xmm5
    minsd %xmm13, %xmm5          /* f */

    movsd 176(%rsi), %xmm6       /* VELXm1 */
    movsd 288(%rsi), %xmm7       /* VELXp1 */
    comisd %xmm7, %xmm6
    ja .Lthen_2

    movsd %xmm13, %xmm5
    jmp .Lendif_2

.Lthen_2:
    movsd %xmm9, %xmm6
    subsd %xmm4, %xmm6
    mulsd %xmm11, %xmm6
    maxsd %xmm14, %xmm6
    minsd %xmm13, %xmm6
    maxsd %xmm6, %xmm5

.Lendif_2:
    minsd %xmm5, %xmm0

    /* Store result */
    movsd %xmm0, (%rdx)

    /* Advance pointers */
    add $56, %rsi        /* next cell (7 doubles * 8 bytes) */
    add $8, %rdx         /* next flat element */
    dec %rcx
    jnz .Lloop_i

.Lrestore:
    /* Restore callee-saved XMM registers */
    movaps 0(%rsp), %xmm8
    movaps 16(%rsp), %xmm9
    movaps 32(%rsp), %xmm10
    movaps 48(%rsp), %xmm11
    movaps 64(%rsp), %xmm12
    movaps 80(%rsp), %xmm13
    movaps 96(%rsp), %xmm14
    movaps 112(%rsp), %xmm15
    add $128, %rsp
    ret
.size spark_flattening, .-spark_flattening
