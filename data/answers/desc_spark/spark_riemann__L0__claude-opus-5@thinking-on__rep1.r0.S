/* spark_riemann: HLLC / hybrid-HLL Riemann solver, x86-64 SysV, SSE2 */

        .section .rodata
        .align 8
.Lhalf:
        .double 0.5

        .text
        .globl spark_riemann
        .type  spark_riemann, @function

/* ---------------------------------------------------------------
   MKSTATE: build conserved state U[5] and flux F[5] for the state
   pointed to by \ptr, storing U at \uoff(%rsp) and F at \foff(%rsp).
   Clobbers xmm0-xmm9.  Preserves xmm10-xmm15.
   On exit xmm7 holds U[4].
   --------------------------------------------------------------- */
        .macro MKSTATE ptr, uoff, foff
        movsd   8(\ptr), %xmm0                  /* u */
        movsd   16(\ptr), %xmm2                 /* v */
        movsd   24(\ptr), %xmm4                 /* w */
        movapd  %xmm0, %xmm1
        mulsd   %xmm1, %xmm1                    /* u*u */
        movapd  %xmm2, %xmm3
        mulsd   %xmm3, %xmm3                    /* v*v */
        addsd   %xmm3, %xmm1
        movapd  %xmm4, %xmm5
        mulsd   %xmm5, %xmm5                    /* w*w */
        addsd   %xmm5, %xmm1                    /* u2 */
        movsd   0(\ptr), %xmm6                  /* rho */
        movsd   %xmm6, \uoff+0(%rsp)            /* U[0] */
        movapd  %xmm6, %xmm7
        mulsd   %xmm0, %xmm7
        movsd   %xmm7, \uoff+8(%rsp)            /* U[1] */
        movapd  %xmm6, %xmm7
        mulsd   %xmm2, %xmm7
        movsd   %xmm7, \uoff+16(%rsp)           /* U[2] */
        movapd  %xmm6, %xmm7
        mulsd   %xmm4, %xmm7
        movsd   %xmm7, \uoff+24(%rsp)           /* U[3] */
        movapd  %xmm6, %xmm7
        mulsd   .Lhalf(%rip), %xmm7             /* 0.5*rho */
        mulsd   %xmm1, %xmm7                    /* *u2 */
        addsd   48(\ptr), %xmm7                 /* + rhoe */
        movsd   %xmm7, \uoff+32(%rsp)           /* U[4] */
        movapd  %xmm6, %xmm8
        mulsd   %xmm0, %xmm8                    /* F[0] = rho*u */
        movsd   %xmm8, \foff+0(%rsp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm0, %xmm9
        addsd   32(\ptr), %xmm9                 /* F[0]*u + p */
        movsd   %xmm9, \foff+8(%rsp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, \foff+16(%rsp)
        movapd  %xmm8, %xmm9
        mulsd   %xmm4, %xmm9
        movsd   %xmm9, \foff+24(%rsp)
        movapd  %xmm7, %xmm9                    /* U[4] */
        addsd   32(\ptr), %xmm9                 /* + p */
        mulsd   %xmm0, %xmm9                    /* * u */
        movsd   %xmm9, \foff+32(%rsp)
        .endm

/* ---------------------------------------------------------------
   void spark_riemann(long n, const double *qm, const double *qp,
                      const long *shock, long hybrid, double tiny,
                      double *flux)
   rdi=n  rsi=qm  rdx=qp  rcx=shock  r8=hybrid  xmm0=tiny  r9=flux

   stack frame (256 bytes):
      0(%rsp)   UL[5]
     40(%rsp)   UR[5]
     80(%rsp)   FL[5]
    120(%rsp)   FR[5]
    160(%rsp)   US[5]
   --------------------------------------------------------------- */
spark_riemann:
        .cfi_startproc
        push    %rbx
        .cfi_def_cfa_offset 16
        .cfi_offset 3, -16
        push    %r12
        .cfi_def_cfa_offset 24
        .cfi_offset 12, -24
        push    %rbp
        .cfi_def_cfa_offset 32
        .cfi_offset 6, -32
        sub     $256, %rsp
        .cfi_def_cfa_offset 288

        movapd  %xmm0, %xmm15                   /* tiny */
        xorpd   %xmm12, %xmm12                  /* 0.0  */

        mov     %rdx, %rax                      /* L = qp          */
        lea     56(%rsi), %rbx                  /* R = qm + 7      */
        mov     %r9, %r11                       /* F = flux        */
        mov     %rcx, %r12                      /* shock ptr       */
        xor     %r10, %r10                      /* f = 0           */

.Lloop:
        /* ---- degenerate (too small but positive) checks ---- */
        movsd   0(%rax), %xmm0                  /* rL */
        ucomisd %xmm15, %xmm0
        jnb     1f
        ucomisd %xmm12, %xmm0
        ja      .Lzero
1:
        movsd   0(%rbx), %xmm0                  /* rR */
        ucomisd %xmm15, %xmm0
        jnb     2f
        ucomisd %xmm12, %xmm0
        ja      .Lzero
2:
        movsd   32(%rax), %xmm0                 /* pL */
        ucomisd %xmm15, %xmm0
        jnb     3f
        ucomisd %xmm12, %xmm0
        ja      .Lzero
3:
        movsd   32(%rbx), %xmm0                 /* pR */
        ucomisd %xmm15, %xmm0
        jnb     4f
        ucomisd %xmm12, %xmm0
        ja      .Lzero
4:
        /* ---- sound speeds and signal speeds ---- */
        movsd   40(%rax), %xmm0                 /* gL */
        mulsd   32(%rax), %xmm0                 /* *pL */
        divsd   0(%rax), %xmm0                  /* /rL */
        sqrtsd  %xmm0, %xmm0                    /* cL */
        movsd   40(%rbx), %xmm1
        mulsd   32(%rbx), %xmm1
        divsd   0(%rbx), %xmm1
        sqrtsd  %xmm1, %xmm1                    /* cR */

        movsd   8(%rax), %xmm2                  /* uL */
        movsd   8(%rbx), %xmm3                  /* uR */
        movapd  %xmm2, %xmm4
        subsd   %xmm0, %xmm4                    /* uL-cL */
        movapd  %xmm3, %xmm5
        subsd   %xmm1, %xmm5                    /* uR-cR */
        minsd   %xmm5, %xmm4
        movapd  %xmm4, %xmm13                   /* SL */
        addsd   %xmm0, %xmm2                    /* uL+cL */
        addsd   %xmm1, %xmm3                    /* uR+cR */
        maxsd   %xmm3, %xmm2
        movapd  %xmm2, %xmm14                   /* SR */

        /* ---- conserved states and physical fluxes ---- */
        MKSTATE %rax, 0, 80
        MKSTATE %rbx, 40, 120

        /* ---- hybrid (shock) path ---- */
        test    %r8, %r8
        jz      .Lnohyb
        mov     0(%r12), %rsi
        or      8(%r12), %rsi
        jz      .Lnohyb

        ucomisd %xmm12, %xmm13
        ja      .LcopyFL                        /* SL > 0 */
        ucomisd %xmm12, %xmm14
        jb      .LcopyFR                        /* SR < 0 */

        movapd  %xmm14, %xmm10
        subsd   %xmm13, %xmm10                  /* SR - SL */
        movapd  %xmm14, %xmm11
        mulsd   %xmm13, %xmm11                  /* SR * SL */
        xor     %rsi, %rsi
.Lhll:
        movsd   80(%rsp,%rsi,8), %xmm0          /* FL[v] */
        mulsd   %xmm14, %xmm0                   /* SR*FL */
        movsd   120(%rsp,%rsi,8), %xmm1         /* FR[v] */
        mulsd   %xmm13, %xmm1                   /* SL*FR */
        subsd   %xmm1, %xmm0
        movsd   40(%rsp,%rsi,8), %xmm2          /* UR[v] */
        subsd   0(%rsp,%rsi,8), %xmm2           /* UR-UL */
        mulsd   %xmm11, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm10, %xmm0
        movsd   %xmm0, (%r11,%rsi,8)
        inc     %rsi
        cmp     $5, %rsi
        jb      .Lhll
        jmp     .Lnext

        /* ---- plain HLLC path ---- */
.Lnohyb:
        ucomisd %xmm12, %xmm13
        jae     .LcopyFL                        /* SL >= 0 */

        movsd   0(%rbx), %xmm0                  /* rR */
        movsd   8(%rbx), %xmm1                  /* uR */
        movapd  %xmm14, %xmm2
        subsd   %xmm1, %xmm2                    /* nR = SR-uR */
        movsd   0(%rax), %xmm3                  /* rL */
        movsd   8(%rax), %xmm4                  /* uL */
        movapd  %xmm13, %xmm5
        subsd   %xmm4, %xmm5                    /* nL = SL-uL */

        movapd  %xmm0, %xmm6
        mulsd   %xmm1, %xmm6                    /* rR*uR */
        mulsd   %xmm2, %xmm6                    /* *(SR-uR) */
        movapd  %xmm3, %xmm7
        mulsd   %xmm4, %xmm7                    /* rL*uL */
        mulsd   %xmm5, %xmm7                    /* *(SL-uL) */
        subsd   %xmm7, %xmm6
        addsd   32(%rax), %xmm6                 /* + pL */
        subsd   32(%rbx), %xmm6                 /* - pR */
        movapd  %xmm0, %xmm8
        mulsd   %xmm2, %xmm8                    /* rR*(SR-uR) */
        movapd  %xmm3, %xmm9
        mulsd   %xmm5, %xmm9                    /* rL*(SL-uL) */
        subsd   %xmm9, %xmm8
        divsd   %xmm8, %xmm6                    /* qs */
        movapd  %xmm6, %xmm11                   /* qs */

        movapd  %xmm3, %xmm7
        mulsd   %xmm5, %xmm7                    /* rL*nL */
        movapd  %xmm11, %xmm8
        subsd   %xmm4, %xmm8                    /* qs-uL */
        mulsd   %xmm8, %xmm7
        addsd   32(%rax), %xmm7                 /* ps */
        movapd  %xmm7, %xmm8                    /* ps -> xmm8 */

        ucomisd %xmm12, %xmm11
        jb      .Lqsneg
        /* left star state */
        movapd  %xmm13, %xmm7                   /* S  = SL */
        movapd  %xmm5,  %xmm10                  /* n  = nL */
        movapd  %xmm13, %xmm9
        subsd   %xmm11, %xmm9                   /* d  = SL-qs */
        lea     0(%rsp), %rsi                   /* U  = UL */
        lea     80(%rsp), %rdx                  /* FF = FL */
        movsd   32(%rax), %xmm6                 /* p  = pL */
        movsd   8(%rax), %xmm4                  /* u  = uL */
        jmp     .Lstar
.Lqsneg:
        ucomisd %xmm12, %xmm14
        jb      .LcopyFR                        /* SR < 0 */
        movapd  %xmm14, %xmm7                   /* S  = SR */
        movapd  %xmm2,  %xmm10                  /* n  = nR */
        movapd  %xmm14, %xmm9
        subsd   %xmm11, %xmm9                   /* d  = SR-qs */
        lea     40(%rsp), %rsi                  /* U  = UR */
        lea     120(%rsp), %rdx                 /* FF = FR */
        movsd   32(%rbx), %xmm6                 /* p  = pR */
        movsd   8(%rbx), %xmm4                  /* u  = uR */
.Lstar:
        movsd   0(%rsi), %xmm0
        mulsd   %xmm10, %xmm0
        divsd   %xmm9, %xmm0
        movsd   %xmm0, 160(%rsp)                /* US[0] */
        mulsd   %xmm11, %xmm0
        movsd   %xmm0, 168(%rsp)                /* US[1] = US[0]*qs */
        movsd   16(%rsi), %xmm0
        mulsd   %xmm10, %xmm0
        divsd   %xmm9, %xmm0
        movsd   %xmm0, 176(%rsp)                /* US[2] */
        movsd   24(%rsi), %xmm0
        mulsd   %xmm10, %xmm0
        divsd   %xmm9, %xmm0
        movsd   %xmm0, 184(%rsp)                /* US[3] */
        movsd   32(%rsi), %xmm0
        mulsd   %xmm10, %xmm0
        divsd   %xmm9, %xmm0                    /* U[4]*n/d */
        movapd  %xmm8, %xmm1
        mulsd   %xmm11, %xmm1                   /* ps*qs */
        movapd  %xmm6, %xmm2
        mulsd   %xmm4, %xmm2                    /* p*u */
        subsd   %xmm2, %xmm1
        divsd   %xmm9, %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, 192(%rsp)                /* US[4] */

        xor     %rcx, %rcx
.Lstarloop:
        movsd   160(%rsp,%rcx,8), %xmm0         /* US[v] */
        subsd   (%rsi,%rcx,8), %xmm0            /* - U[v] */
        mulsd   %xmm7, %xmm0                    /* * S */
        addsd   (%rdx,%rcx,8), %xmm0            /* + FF[v] */
        movsd   %xmm0, (%r11,%rcx,8)
        inc     %rcx
        cmp     $5, %rcx
        jb      .Lstarloop
        jmp     .Lnext

.LcopyFL:
        lea     80(%rsp), %rsi
        jmp     .Lcopy5
.LcopyFR:
        lea     120(%rsp), %rsi
.Lcopy5:
        movsd   0(%rsi), %xmm0
        movsd   %xmm0, 0(%r11)
        movsd   8(%rsi), %xmm0
        movsd   %xmm0, 8(%r11)
        movsd   16(%rsi), %xmm0
        movsd   %xmm0, 16(%r11)
        movsd   24(%rsi), %xmm0
        movsd   %xmm0, 24(%r11)
        movsd   32(%rsi), %xmm0
        movsd   %xmm0, 32(%r11)
        jmp     .Lnext

.Lzero:
        movsd   %xmm12, 0(%r11)
        movsd   %xmm12, 8(%r11)
        movsd   %xmm12, 16(%r11)
        movsd   %xmm12, 24(%r11)
        movsd   %xmm12, 32(%r11)

.Lnext:
        add     $56, %rax
        add     $56, %rbx
        add     $40, %r11
        add     $8,  %r12
        inc     %r10
        cmp     %rdi, %r10
        jle     .Lloop

        add     $256, %rsp
        .cfi_def_cfa_offset 32
        pop     %rbp
        .cfi_def_cfa_offset 24
        pop     %r12
        .cfi_def_cfa_offset 16
        pop     %rbx
        .cfi_def_cfa_offset 8
        ret
        .cfi_endproc
        .size   spark_riemann, .-spark_riemann
        .section .note.GNU-stack,"",@progbits
