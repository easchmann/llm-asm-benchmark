        .text
        .p2align 4
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        /* ---------------------------------------------------------------
         * Stack frame (456 bytes, 16-byte aligned after the subtraction)
         *
         *  0x00  scratch: uL            0x08  scratch: cL
         *  0x10  coefA / scratch: cR    0x18  coefB / scratch: uR
         *  0x20  n                     0x28  q
         *  0x30  shock                 0x38  hybrid
         *  0x40  flux                  0x48  tiny
         *  0x50  smalldens             0x58  smallpres
         *  0x60  cvisc                 0x68  SL
         *  0x70  SR
         *  0x80  left face state (7)
         *  0xB8  right face state (7)
         *  0xF0  UL(5)  0x118 FL(5)
         *  0x140 UR(5)  0x168 FR(5)
         *  0x190 step-3 flux buffer (5)
         * --------------------------------------------------------------- */
        subq    $456, %rsp

        movq    %rdi, 0x20(%rsp)            /* n */
        movq    %rsi, 0x28(%rsp)            /* q */
        movq    %rdx, 0x30(%rsp)            /* shock */
        movq    %rcx, 0x38(%rsp)            /* hybrid */
        movq    %r8,  0x40(%rsp)            /* flux */
        movsd   %xmm0, 0x48(%rsp)           /* tiny */
        movsd   %xmm1, 0x50(%rsp)           /* smalldens */
        movsd   %xmm2, 0x58(%rsp)           /* smallpres */
        movsd   %xmm3, 0x60(%rsp)           /* cvisc */

        movq    %rdi, %r15                  /* n */
        xorl    %r14d, %r14d                /* f = 0 */
        leaq    224(%rsi), %r12             /* &q[cell f] */
        movq    %rdx, %r13                  /* &shock[f] */
        movq    %r8,  %r10                  /* &flux[5*f] */
        movq    %rcx, %rbp                  /* hybrid */

.Lfaces:
        /* ================= Step 1: flattening ================= */
        leaq    -56(%r12), %rcx             /* cell c = f-1 */
        leaq    0x10(%rsp), %rbx            /* coefficient destination */
        movl    $2, %r9d
.Lflatcell:
        movsd   .Lone(%rip), %xmm7          /* coefficient */
        leaq    -56(%rcx), %r8              /* base of cell j = c-1 */
        movl    $3, %eax
.Lflatj:
        movsd   88(%r8), %xmm0              /* p[j+1] */
        subsd   -24(%r8), %xmm0             /* p[j+1] - p[j-1] */
        andpd   .Labs(%rip), %xmm0          /* d */
        movsd   144(%r8), %xmm1             /* p[j+2] */
        subsd   -80(%r8), %xmm1             /* p[j+2] - p[j-2] */
        andpd   .Labs(%rip), %xmm1
        movsd   .Leps99(%rip), %xmm2
        maxsd   %xmm1, %xmm2                /* max(denom, 1e-99) */
        movapd  %xmm0, %xmm3
        divsd   %xmm2, %xmm3                /* beta */
        movsd   40(%r8), %xmm4              /* gamma[j] */
        mulsd   32(%r8), %xmm4              /* gamma[j]*p[j] */
        movapd  %xmm0, %xmm5
        divsd   %xmm4, %xmm5                /* z */
        movsd   64(%r8), %xmm6              /* u[j+1] */
        comisd  -48(%r8), %xmm6             /* u[j-1] */
        jae     .Lflat1
        /* u[j+1] < u[j-1] */
        movsd   .L085(%rip), %xmm0
        subsd   %xmm3, %xmm0
        divsd   .L01(%rip), %xmm0
        xorpd   %xmm8, %xmm8
        maxsd   %xmm8, %xmm0                /* clamp to 0 */
        movsd   .Lone(%rip), %xmm8
        minsd   %xmm8, %xmm0                /* clamp to 1 */
        movsd   .L075(%rip), %xmm1
        subsd   %xmm5, %xmm1
        divsd   .Lhalf(%rip), %xmm1
        minsd   %xmm8, %xmm1                /* cap at 1 */
        maxsd   %xmm1, %xmm0
        jmp     .Lflatupd
.Lflat1:
        movsd   .Lone(%rip), %xmm0
.Lflatupd:
        minsd   %xmm0, %xmm7
        addq    $56, %r8
        decl    %eax
        jnz     .Lflatj
        movsd   %xmm7, (%rbx)
        addq    $8, %rbx
        addq    $56, %rcx
        decl    %r9d
        jnz     .Lflatcell

        /* ================= Step 2: reconstruction ================= */
        xorl    %r9d, %r9d                  /* m: 0 -> cell f-1, 1 -> cell f */
.Lstcell:
        leaq    -56(%r12), %rcx             /* &q[cell c] */
        leaq    0x80(%rsp), %rbx            /* destination state */
        leaq    0x10(%rsp), %rdx            /* coefficient pointer */
        testl   %r9d, %r9d
        jz      .Lstinit
        addq    $56, %rcx
        addq    $56, %rbx
        addq    $8, %rdx
.Lstinit:
        xorl    %eax, %eax                  /* v */
.Lvloop:
        leaq    (%rcx,%rax,8), %rsi
        movsd   (%rsi), %xmm0               /* s2 */
        movsd   56(%rsi), %xmm1             /* s3 */
        movsd   112(%rsi), %xmm2            /* s4 */
        movsd   -56(%rsi), %xmm3            /* s1 */
        movsd   -112(%rsi), %xmm4           /* s0 */

        /* ---- b1 ---- */
        movapd  %xmm4, %xmm5
        movapd  %xmm3, %xmm6
        addsd   %xmm6, %xmm6
        subsd   %xmm6, %xmm5
        addsd   %xmm0, %xmm5                /* s0-2 s1+s2 */
        movapd  %xmm4, %xmm6
        movapd  %xmm3, %xmm7
        addsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm7
        subsd   %xmm7, %xmm6
        movapd  %xmm0, %xmm7
        addsd   %xmm0, %xmm7
        addsd   %xmm0, %xmm7
        addsd   %xmm7, %xmm6                /* s0-4 s1+3 s2 */
        mulsd   %xmm5, %xmm5
        mulsd   .L1312(%rip), %xmm5
        mulsd   %xmm6, %xmm6
        mulsd   .L025(%rip), %xmm6
        addsd   %xmm6, %xmm5                /* b1 */

        /* ---- b2 ---- */
        movapd  %xmm3, %xmm6
        movapd  %xmm0, %xmm7
        addsd   %xmm7, %xmm7
        subsd   %xmm7, %xmm6
        addsd   %xmm1, %xmm6                /* s1-2 s2+s3 */
        movapd  %xmm3, %xmm7
        subsd   %xmm1, %xmm7                /* s1-s3 */
        mulsd   %xmm6, %xmm6
        mulsd   .L1312(%rip), %xmm6
        mulsd   %xmm7, %xmm7
        mulsd   .L025(%rip), %xmm7
        addsd   %xmm7, %xmm6                /* b2 */

        /* ---- b3 ---- */
        movapd  %xmm0, %xmm7
        movapd  %xmm1, %xmm8
        addsd   %xmm8, %xmm8
        subsd   %xmm8, %xmm7
        addsd   %xmm2, %xmm7                /* s2-2 s3+s4 */
        movapd  %xmm0, %xmm8
        addsd   %xmm0, %xmm8
        addsd   %xmm0, %xmm8
        movapd  %xmm1, %xmm9
        addsd   %xmm1, %xmm9
        addsd   %xmm1, %xmm9
        addsd   %xmm1, %xmm9
        subsd   %xmm9, %xmm8
        addsd   %xmm2, %xmm8                /* 3 s2-4 s3+s4 */
        mulsd   %xmm7, %xmm7
        mulsd   .L1312(%rip), %xmm7
        mulsd   %xmm8, %xmm8
        mulsd   .L025(%rip), %xmm8
        addsd   %xmm8, %xmm7                /* b3 */

        /* ---- tau, c1, c2, c3 ---- */
        movapd  %xmm5, %xmm8
        subsd   %xmm7, %xmm8
        andpd   .Labs(%rip), %xmm8          /* tau */
        movsd   .Leps36(%rip), %xmm9
        movapd  %xmm9, %xmm10
        addsd   %xmm5, %xmm10
        movapd  %xmm8, %xmm11
        divsd   %xmm10, %xmm11
        addsd   .Lone(%rip), %xmm11         /* c1 */
        movapd  %xmm9, %xmm10
        addsd   %xmm6, %xmm10
        movapd  %xmm8, %xmm12
        divsd   %xmm10, %xmm12
        addsd   .Lone(%rip), %xmm12         /* c2 */
        movapd  %xmm9, %xmm10
        addsd   %xmm7, %xmm10
        movapd  %xmm8, %xmm13
        divsd   %xmm10, %xmm13
        addsd   .Lone(%rip), %xmm13         /* c3 */

        /* ---- right face candidate ---- */
        movapd  %xmm4, %xmm5
        addsd   %xmm4, %xmm5
        movapd  %xmm3, %xmm8
        mulsd   .Lseven(%rip), %xmm8
        subsd   %xmm8, %xmm5
        movapd  %xmm0, %xmm8
        mulsd   .L11(%rip), %xmm8
        addsd   %xmm8, %xmm5
        divsd   .Lsix(%rip), %xmm5          /* P1R */
        movapd  %xmm0, %xmm6
        mulsd   .Lfive(%rip), %xmm6
        subsd   %xmm3, %xmm6
        movapd  %xmm1, %xmm8
        addsd   %xmm1, %xmm8
        addsd   %xmm8, %xmm6
        divsd   .Lsix(%rip), %xmm6          /* P2R */
        movapd  %xmm0, %xmm7
        addsd   %xmm0, %xmm7
        movapd  %xmm8, %xmm1
        mulsd   .Lfive(%rip), %xmm8
        addsd   %xmm8, %xmm7
        subsd   %xmm2, %xmm7
        divsd   .Lsix(%rip), %xmm7          /* P3R */
        movsd   .L01(%rip), %xmm8
        mulsd   %xmm11, %xmm8               /* 0.1 c1 */
        movsd   .L06(%rip), %xmm9
        mulsd   %xmm12, %xmm9               /* 0.6 c2 */
        movsd   .L03(%rip), %xmm10
        mulsd   %xmm13, %xmm10              /* 0.3 c3 */
        mulsd   %xmm8, %xmm5
        mulsd   %xmm9, %xmm6
        mulsd   %xmm10, %xmm7
        addsd   %xmm6, %xmm5
        addsd   %xmm7, %xmm5
        addsd   %xmm9, %xmm8
        addsd   %xmm10, %xmm8
        divsd   %xmm8, %xmm5                /* R */

        /* ---- left face candidate ---- */
        movapd  %xmm3, %xmm6
        mulsd   .Lfive(%rip), %xmm6
        subsd   %xmm4, %xmm6
        movapd  %xmm0, %xmm8
        addsd   %xmm0, %xmm8
        addsd   %xmm8, %xmm6
        divsd   .Lsix(%rip), %xmm6          /* P1L */
        movapd  %xmm3, %xmm7
        addsd   %xmm3, %xmm7
        movapd  %xmm8, %xmm0
        mulsd   .Lfive(%rip), %xmm8
        addsd   %xmm8, %xmm7
        subsd   %xmm1, %xmm7
        divsd   .Lsix(%rip), %xmm7          /* P2L */
        movapd  %xmm8, %xmm0
        mulsd   .L11(%rip), %xmm8
        movapd  %xmm9, %xmm1
        mulsd   .Lseven(%rip), %xmm9
        subsd   %xmm9, %xmm8
        movapd  %xmm9, %xmm2
        addsd   %xmm2, %xmm9
        addsd   %xmm9, %xmm8
        divsd   .Lsix(%rip), %xmm8          /* P3L */
        movsd   .L03(%rip), %xmm9
        mulsd   %xmm11, %xmm9               /* 0.3 c1 */
        movsd   .L06(%rip), %xmm10
        mulsd   %xmm12, %xmm10              /* 0.6 c2 */
        movsd   .L01(%rip), %xmm11
        mulsd   %xmm13, %xmm11              /* 0.1 c3 */
        mulsd   %xmm9, %xmm6
        mulsd   %xmm10, %xmm7
        mulsd   %xmm11, %xmm8
        addsd   %xmm7, %xmm6
        addsd   %xmm8, %xmm6
        addsd   %xmm10, %xmm9
        addsd   %xmm11, %xmm9
        divsd   %xmm9, %xmm6               /* L */

        /* ---- mixing with the cell value ---- */
        movsd   (%rdx), %xmm8               /* coefficient */
        movapd  %xmm8, %xmm9
        mulsd   %xmm5, %xmm9                /* coef * R */
        movsd   .Lone(%rip), %xmm10
        subsd   %xmm8, %xmm10               /* 1 - coef */
        mulsd   %xmm0, %xmm10               /* (1-coef) * s2 */
        addsd   %xmm10, %xmm9               /* right */
        movapd  %xmm11, %xmm8
        mulsd   %xmm6, %xmm11               /* coef * L */
        addsd   %xmm10, %xmm11              /* left */
        movapd  %xmm12, %xmm9
        subsd   %xmm0, %xmm12
        movapd  %xmm13, %xmm0
        subsd   %xmm11, %xmm13
        mulsd   %xmm13, %xmm12
        xorpd   %xmm13, %xmm13
        comisd  %xmm13, %xmm12
        ja      .Lstore
        movapd  %xmm0, %xmm9
        movapd  %xmm0, %xmm11
.Lstore:
        cmpl    $0, %eax
        jne     .Lchkp
        movsd   0x50(%rsp), %xmm12
        maxsd   %xmm12, %xmm9
        maxsd   %xmm12, %xmm11
        jmp     .Lstore1
.Lchkp:
        cmpl    $4, %eax
        jne     .Lstore1
        movsd   0x58(%rsp), %xmm12
        maxsd   %xmm12, %xmm9
        maxsd   %xmm12, %xmm11
.Lstore1:
        testl   %r9d, %r9d
        jz      .LstoreR
        movsd   %xmm11, (%rbx,%rax,8)       /* left face state */
        jmp     .Lvnext
.LstoreR:
        movsd   %xmm9, (%rbx,%rax,8)        /* right face state */
.Lvnext:
        incl    %eax
        cmpl    $7, %eax
        jl      .Lvloop
        incl    %r9d
        cmpl    $2, %r9d
        jl      .Lstcell

        /* ================= Step 3: Riemann solver ================= */
        xorpd   %xmm7, %xmm7
        movsd   0x48(%rsp), %xmm8           /* tiny */
        movsd   0x80(%rsp), %xmm0
        comisd  %xmm7, %xmm0
        jbe     .Lc1
        comisd  %xmm8, %xmm0
        jb      .Lzero
.Lc1:
        movsd   0xA0(%rsp), %xmm0
        comisd  %xmm7, %xmm0
        jbe     .Lc2
        comisd  %xmm8, %xmm0
        jb      .Lzero
.Lc2:
        movsd   0xB8(%rsp), %xmm0
        comisd  %xmm7, %xmm0
        jbe     .Lc3
        comisd  %xmm8, %xmm0
        jb      .Lzero
.Lc3:
        movsd   0xD8(%rsp), %xmm0
        comisd  %xmm7, %xmm0
        jbe     .Lrial
        comisd  %xmm8, %xmm0
        jb      .Lzero

.Lrial:
        /* ---- left side: UL, FL, cL ---- */
        movsd   0x80(%rsp), %xmm0          /* rhoL */
        movsd   0x88(%rsp), %xmm1          /* uL */
        movsd   0x90(%rsp), %xmm2          /* vL */
        movsd   0x98(%rsp), %xmm3          /* wL */
        movsd   0xA0(%rsp), %xmm4          /* pL */
        movsd   0xA8(%rsp), %xmm5          /* gL */
        movsd   0xB0(%rsp), %xmm6          /* ieL */
        movapd  %xmm5, %xmm7
        mulsd   %xmm4, %xmm7
        divsd   %xmm0, %xmm7
        sqrtsd  %xmm7, %xmm7               /* cL */
        movsd   %xmm7, 0x08(%rsp)
        movsd   %xmm1, 0x00(%rsp)          /* uL */
        movapd  %xmm8, %xmm1
        mulsd   %xmm1, %xmm8
        movapd  %xmm9, %xmm2
        mulsd   %xmm2, %xmm9
        addsd   %xmm9, %xmm8
        movapd  %xmm9, %xmm3
        mulsd   %xmm3, %xmm9
        addsd   %xmm9, %xmm8
        mulsd   %xmm0, %xmm8
        mulsd   .Lhalf(%rip), %xmm8
        addsd   %xmm6, %xmm8                /* EL */
        movsd   %xmm0, 0xF0(%rsp)
        movapd  %xmm9, %xmm0
        mulsd   %xmm1, %xmm9
        movsd   %xmm9, 0xF8(%rsp)
        movapd  %xmm9, %xmm0
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, 0x100(%rsp)
        movapd  %xmm9, %xmm0
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, 0x108(%rsp)
        movsd   %xmm8, 0x110(%rsp)
        movapd  %xmm9, %xmm0
        mulsd   %xmm1, %xmm9
        movsd   %xmm9, 0x118(%rsp)         /* F0L */
        movapd  %xmm10, %xmm9
        mulsd   %xmm1, %xmm10
        addsd   %xmm4, %xmm10
        movsd   %xmm10, 0x120(%rsp)        /* F1L */
        movapd  %xmm10, %xmm9
        mulsd   %xmm2, %xmm10
        movsd   %xmm10, 0x128(%rsp)        /* F2L */
        movapd  %xmm10, %xmm9
        mulsd   %xmm3, %xmm10
        movsd   %xmm10, 0x130(%rsp)        /* F3L */
        movapd  %xmm10, %xmm8
        addsd   %xmm4, %xmm10
        mulsd   %xmm1, %xmm10
        movsd   %xmm10, 0x138(%rsp)        /* F4L */
        movapd  %xmm10, %xmm1
        subsd   %xmm7, %xmm10
        movsd   %xmm10, 0x68(%rsp)         /* uL - cL */
        movapd  %xmm10, %xmm1
        addsd   %xmm7, %xmm10
        movsd   %xmm10, 0x70(%rsp)         /* uL + cL */

        /* ---- right side: UR, FR, cR ---- */
        movsd   0xB8(%rsp), %xmm0
        movsd   0xC0(%rsp), %xmm1
        movsd   0xC8(%rsp), %xmm2
        movsd   0xD0(%rsp), %xmm3
        movsd   0xD8(%rsp), %xmm4
        movsd   0xE0(%rsp), %xmm5
        movsd   0xE8(%rsp), %xmm6
        movapd  %xmm5, %xmm7
        mulsd   %xmm4, %xmm7
        divsd   %xmm0, %xmm7
        sqrtsd  %xmm7, %xmm7               /* cR */
        movsd   %xmm7, 0x10(%rsp)
        movsd   %xmm1, 0x18(%rsp)          /* uR */
        movapd  %xmm8, %xmm1
        mulsd   %xmm1, %xmm8
        movapd  %xmm9, %xmm2
        mulsd   %xmm2, %xmm9
        addsd   %xmm9, %xmm8
        movapd  %xmm9, %xmm3
        mulsd   %xmm3, %xmm9
        addsd   %xmm9, %xmm8
        mulsd   %xmm0, %xmm8
        mulsd   .Lhalf(%rip), %xmm8
        addsd   %xmm6, %xmm8                /* ER */
        movsd   %xmm0, 0x140(%rsp)
        movapd  %xmm9, %xmm0
        mulsd   %xmm1, %xmm9
        movsd   %xmm9, 0x148(%rsp)
        movapd  %xmm9, %xmm0
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, 0x150(%rsp)
        movapd  %xmm9, %xmm0
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, 0x158(%rsp)
        movsd   %xmm8, 0x160(%rsp)
        movapd  %xmm9, %xmm0
        mulsd   %xmm1, %xmm9
        movsd   %xmm9, 0x168(%rsp)         /* F0R */
        movapd  %xmm10, %xmm9
        mulsd   %xmm1, %xmm10
        addsd   %xmm4, %xmm10
        movsd   %xmm10, 0x170(%rsp)        /* F1R */
        movapd  %xmm10, %xmm9
        mulsd   %xmm2, %xmm10
        movsd   %xmm10, 0x178(%rsp)        /* F2R */
        movapd  %xmm10, %xmm9
        mulsd   %xmm3, %xmm10
        movsd   %xmm10, 0x180(%rsp)        /* F3R */
        movapd  %xmm10, %xmm8
        addsd   %xmm4, %xmm10
        mulsd   %xmm1, %xmm10
        movsd   %xmm10, 0x188(%rsp)        /* F4R */

        /* ---- SL, SR (Davis estimates) ---- */
        movsd   0x68(%rsp), %xmm0
        movsd   0x10(%rsp), %xmm1
        movsd   0x18(%rsp), %xmm2
        movapd  %xmm3, %xmm2
        subsd   %xmm1, %xmm3               /* uR - cR */
        minsd   %xmm3, %xmm0               /* SL */
        movsd   0x70(%rsp), %xmm4
        movapd  %xmm5, %xmm2
        addsd   %xmm1, %xmm5               /* uR + cR */
        maxsd   %xmm5, %xmm4               /* SR */
        movsd   %xmm0, 0x68(%rsp)
        movsd   %xmm4, 0x70(%rsp)

        /* ---- hybrid / shock selection ---- */
        testq   %rbp, %rbp
        jz      .Lhllc
        cmpq    $0, (%r13)
        jne     .Lhll
        cmpq    $0, 8(%r13)
        jne     .Lhll

.Lhllc:
        movsd   0x68(%rsp), %xmm0          /* SL */
        xorpd   %xmm13, %xmm13
        comisd  %xmm13, %xmm0
        jae     .Lhllc_FL                  /* SL >= 0 */
        /* qs = (rhoR uR (SR-uR) - rhoL uL (SL-uL) + pL - pR)
                / (rhoR (SR-uR) - rhoL (SL-uL)) */
        movsd   0x70(%rsp), %xmm1          /* SR */
        movsd   0xB8(%rsp), %xmm2          /* rhoR */
        movsd   0x18(%rsp), %xmm3          /* uR */
        movapd  %xmm4, %xmm1
        subsd   %xmm3, %xmm4               /* SR - uR */
        movapd  %xmm5, %xmm2
        mulsd   %xmm4, %xmm5               /* rhoR (SR-uR) */
        movsd   0x80(%rsp), %xmm6          /* rhoL */
        movapd  %xmm8, %xmm0
        subsd   0x00(%rsp), %xmm8          /* SL - uL */
        movapd  %xmm9, %xmm6
        mulsd   %xmm8, %xmm9               /* rhoL (SL-uL) */
        movapd  %xmm10, %xmm5
        subsd   %xmm9, %xmm10              /* denominator */
        movapd  %xmm11, %xmm5
        mulsd   %xmm3, %xmm11              /* rhoR uR (SR-uR) */
        movapd  %xmm12, %xmm9
        mulsd   0x00(%rsp), %xmm12         /* rhoL uL (SL-uL) */
        subsd   %xmm12, %xmm11
        addsd   0xA0(%rsp), %xmm11
        subsd   0xD8(%rsp), %xmm11
        divsd   %xmm10, %xmm11             /* qs */
        movsd   %xmm11, 0x08(%rsp)
        /* ps = rhoL (SL-uL)(qs-uL) + pL */
        movapd  %xmm12, %xmm11
        subsd   0x00(%rsp), %xmm12         /* qs - uL */
        mulsd   %xmm9, %xmm12
        addsd   0xA0(%rsp), %xmm12         /* ps */
        movsd   %xmm12, 0x10(%rsp)
        comisd  %xmm13, %xmm11
        jae     .Lstar_left
        movsd   0x70(%rsp), %xmm2
        comisd  %xmm13, %xmm2
        jae     .Lstar_right
        jmp     .Lhll_FR

.Lhll:
        movsd   0x68(%rsp), %xmm0          /* SL */
        xorpd   %xmm7, %xmm7
        comisd  %xmm7, %xmm0
        jbe     .Lhll_neg
        jmp     .Lhll_FL
.Lhll_neg:
        movsd   0x70(%rsp), %xmm1          /* SR */
        comisd  %xmm7, %xmm1
        jb      .Lhll_FR
        /* HLL flux */
        movsd   0x68(%rsp), %xmm0
        movsd   0x70(%rsp), %xmm1
        movapd  %xmm2, %xmm1
        subsd   %xmm0, %xmm2               /* SR - SL */
        movapd  %xmm3, %xmm1
        mulsd   %xmm0, %xmm3               /* SR * SL */
        xorl    %r8d, %r8d
.Lhllloop:
        movsd   %xmm1, %xmm4
        mulsd   0x118(%rsp,%r8,8), %xmm4   /* SR * FL[i] */
        movsd   %xmm0, %xmm5
        mulsd   0x168(%rsp,%r8,8), %xmm5   /* SL * FR[i] */
        subsd   %xmm5, %xmm4
        movsd   0x140(%rsp,%r8,8), %xmm5
        subsd   0xF0(%rsp,%r8,8), %xmm5    /* UR[i] - UL[i] */
        mulsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm4
        divsd   %xmm2, %xmm4
        movsd   %xmm4, 0x190(%rsp,%r8,8)
        incq    %r8
        cmpq    $5, %r8
        jb      .Lhllloop
        jmp     .Lvisc

.Lhll_FL:
.Lhllc_FL:
        leaq    0x118(%rsp), %rsi
        jmp     .Lcopy
.Lhll_FR:
        leaq    0x168(%rsp), %rsi
.Lcopy:
        xorl    %r8d, %r8d
.Lcopyloop:
        movsd   (%rsi,%r8,8), %xmm0
        movsd   %xmm0, 0x190(%rsp,%r8,8)
        incl    %r8d
        cmpl    $5, %r8d
        jb      .Lcopyloop
        jmp     .Lvisc

.Lstar_left:
        movsd   0x68(%rsp), %xmm0          /* S = SL */
        movsd   0x08(%rsp), %xmm2          /* qs */
        movsd   0x10(%rsp), %xmm3          /* ps */
        leaq    0x80(%rsp), %rbx           /* state */
        leaq    0xF0(%rsp), %rdi           /* U base */
        jmp     .Lstar
.Lstar_right:
        movsd   0x70(%rsp), %xmm0          /* S = SR */
        movsd   0x08(%rsp), %xmm2
        movsd   0x10(%rsp), %xmm3
        leaq    0xB8(%rsp), %rbx
        leaq    0x140(%rsp), %rdi

.Lstar:
        /* r = (S - u)/(S - qs); flux[i] = F[i] + S*(star[i] - U[i]) */
        movsd   8(%rbx), %xmm1             /* u */
        movapd  %xmm4, %xmm0
        subsd   %xmm1, %xmm4               /* S - u */
        movapd  %xmm5, %xmm0
        subsd   %xmm2, %xmm5               /* S - qs */
        movapd  %xmm6, %xmm4
        divsd   %xmm5, %xmm6               /* r */
        /* mass */
        movsd   (%rbx), %xmm7
        movapd  %xmm8, %xmm7
        mulsd   %xmm6, %xmm8
        subsd   %xmm7, %xmm8
        movapd  %xmm9, %xmm0
        mulsd   %xmm8, %xmm9
        addsd   0x28(%rdi), %xmm9
        movsd   %xmm9, 0x190(%rsp)
        /* x momentum */
        movapd  %xmm8, %xmm7
        mulsd   %xmm6, %xmm8
        mulsd   %xmm2, %xmm8
        subsd   8(%rdi), %xmm8
        movapd  %xmm9, %xmm0
        mulsd   %xmm8, %xmm9
        addsd   0x30(%rdi), %xmm9
        movsd   %xmm9, 0x198(%rsp)
        /* y momentum */
        movapd  %xmm8, %xmm7
        mulsd   16(%rbx), %xmm8
        mulsd   %xmm6, %xmm8
        subsd   0x10(%rdi), %xmm8
        movapd  %xmm9, %xmm0
        mulsd   %xmm8, %xmm9
        addsd   0x38(%rdi), %xmm9
        movsd   %xmm9, 0x1A0(%rsp)
        /* z momentum */
        movapd  %xmm8, %xmm7
        mulsd   24(%rbx), %xmm8
        mulsd   %xmm6, %xmm8
        subsd   0x18(%rdi), %xmm8
        movapd  %xmm9, %xmm0
        mulsd   %xmm8, %xmm9
        addsd   0x40(%rdi), %xmm9
        movsd   %xmm9, 0x1A8(%rsp)
        /* energy */
        movsd   0x20(%rdi), %xmm8
        mulsd   %xmm6, %xmm8
        movapd  %xmm9, %xmm3
        mulsd   %xmm2, %xmm9
        movsd   32(%rbx), %xmm10
        mulsd   %xmm1, %xmm10
        subsd   %xmm10, %xmm9
        divsd   %xmm5, %xmm9
        addsd   %xmm9, %xmm8
        subsd   0x20(%rdi), %xmm8
        movapd  %xmm9, %xmm0
        mulsd   %xmm8, %xmm9
        addsd   0x48(%rdi), %xmm9
        movsd   %xmm9, 0x1B0(%rsp)
        jmp     .Lvisc

.Lzero:
        xorpd   %xmm1, %xmm1
        movsd   %xmm1, 0x190(%rsp)
        movsd   %xmm1, 0x198(%rsp)
        movsd   %xmm1, 0x1A0(%rsp)
        movsd   %xmm1, 0x1A8(%rsp)
        movsd   %xmm1, 0x1B0(%rsp)

        /* ================= Step 4: viscosity ================= */
.Lvisc:
        leaq    -56(%r12), %rbx            /* A = cell f-1 */
        movq    %r12, %rdi                 /* B = cell f */
        movsd   8(%rbx), %xmm0
        subsd   8(%rdi), %xmm0
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   0x60(%rsp), %xmm0          /* nu */

        /* mass */
        movsd   (%rbx), %xmm1
        subsd   (%rdi), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   0x190(%rsp), %xmm1
        movsd   %xmm1, (%r10)
        /* x momentum */
        movsd   (%rbx), %xmm1
        mulsd   8(%rbx), %xmm1
        movsd   (%rdi), %xmm2
        mulsd   8(%rdi), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   0x198(%rsp), %xmm1
        movsd   %xmm1, 8(%r10)
        /* y momentum */
        movsd   (%rbx), %xmm1
        mulsd   16(%rbx), %xmm1
        movsd   (%rdi), %xmm2
        mulsd   16(%rdi), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   0x1A0(%rsp), %xmm1
        movsd   %xmm1, 16(%r10)
        /* z momentum */
        movsd   (%rbx), %xmm1
        mulsd   24(%rbx), %xmm1
        movsd   (%rdi), %xmm2
        mulsd   24(%rdi), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   0x1A8(%rsp), %xmm1
        movsd   %xmm1, 24(%r10)
        /* energy */
        movsd   8(%rbx), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(%rbx), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(%rbx), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   (%rbx), %xmm1
        mulsd   .Lhalf(%rip), %xmm1
        addsd   48(%rbx), %xmm1            /* EA */
        movsd   8(%rdi), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   16(%rdi), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   24(%rdi), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   (%rdi), %xmm2
        mulsd   .Lhalf(%rip), %xmm2
        addsd   48(%rdi), %xmm2            /* EB */
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   0x1B0(%rsp), %xmm1
        movsd   %xmm1, 32(%r10)

        /* ---- next face ---- */
        addq    $56, %r12
        addq    $8, %r13
        addq    $40, %r10
        incq    %r14
        cmpq    %r15, %r14
        jle     .Lfaces

        addq    $456, %rsp
        ret
        .size   spark_faceflux, .-spark_faceflux

        .section        .rodata
        .align  16
.Labs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align  8
.Lzero:  .double 0.0
.Lone:   .double 1.0
.Lhalf:  .double 0.5
.L025:   .double 0.25
.L01:    .double 0.1
.L03:    .double 0.3
.L06:    .double 0.6
.L085:   .double 0.85
.L075:   .double 0.75
.L1312:  .double 1.0833333333333333
.Lfive:  .double 5.0
.Lsix:   .double 6.0
.Lseven: .double 7.0
.L11:    .double 11.0
.Leps99: .double 1e-99
.Leps36: .double 1e-36
