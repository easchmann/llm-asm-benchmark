/* ============================================================
   double cg(long nx, long ny, long nz, long iters,
             const double *b, double *x, double *work)

   rdi = nx, rsi = ny, rdx = nz, rcx = iters,
   r8 = b, r9 = x, 16(%rbp) = work

   Unpreconditioned conjugate gradient for the 3D 7-point
   Laplacian (6 on the diagonal, -1 for each in-grid neighbour).
   ============================================================ */

    .text

/* ---- local stack slots (all below the pushed callee-saved regs) ---- */
    .set  S_NX,    -48
    .set  S_NY,    -56
    .set  S_NZ,    -64
    .set  S_ITERS, -72
    .set  S_B,     -80
    .set  S_X,     -88
    .set  S_R,     -96
    .set  S_P,    -104
    .set  S_AP,   -112
    .set  S_N,    -120
    .set  S_NYZ,  -128
    .set  S_RR,   -136
    .set  S_RRN,  -144
    .set  S_TMP,  -152
    .set  S_CNT,  -160

/* ---- subtract a length-nz row: d[0..nz-1] -= src[0..nz-1] ----
   rcx = d, r10 = nz, \src = pointer register
   clobbers rax, rdx, ymm0                                      */
    .macro SUBROW src
    xorq    %rax, %rax
    movq    %r10, %rdx
    andq    $-4, %rdx
    je      .Lsr\@_t
.Lsr\@_v:
    vmovupd (%rcx,%rax,8), %ymm0
    vsubpd  (\src,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Lsr\@_v
.Lsr\@_t:
    cmpq    %r10, %rax
    jae     .Lsr\@_e
.Lsr\@_s:
    vmovsd  (%rcx,%rax,8), %xmm0
    vsubsd  (\src,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    addq    $1, %rax
    cmpq    %r10, %rax
    jb      .Lsr\@_s
.Lsr\@_e:
    .endm

/* ---- horizontal sum of ymm3 -> scalar in xmm3 (low lane) ----
   NOTE: this must be done BEFORE any scalar (vaddsd) tail code,
   because VEX.128 writes zero the upper 128 bits of ymm3.      */
    .macro HSUM
    vextractf128 $1, %ymm3, %xmm1
    vaddpd  %xmm1, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    .endm

    .globl cg
    .type cg, @function
cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $168, %rsp              /* locals live from -48 to -160 */

    movq    %rdi, S_NX(%rbp)
    movq    %rsi, S_NY(%rbp)
    movq    %rdx, S_NZ(%rbp)
    movq    %rcx, S_ITERS(%rbp)
    movq    %r8,  S_B(%rbp)
    movq    %r9,  S_X(%rbp)

    movq    %rsi, %rax
    imulq   %rdx, %rax              /* nyz = ny*nz */
    movq    %rax, S_NYZ(%rbp)
    imulq   %rdi, %rax              /* n = nx*ny*nz */
    movq    %rax, S_N(%rbp)

    movq    16(%rbp), %r11          /* work */
    movq    %r11, S_R(%rbp)         /* r  = work        */
    leaq    (%r11,%rax,8), %r11
    movq    %r11, S_P(%rbp)         /* p  = work + n    */
    leaq    (%r11,%rax,8), %r11
    movq    %r11, S_AP(%rbp)        /* ap = work + 2n   */

/* ---------------- r = A x ---------------- */
    movq    S_X(%rbp), %rdi
    movq    S_R(%rbp), %rsi
    leaq    .Lret1(%rip), %r15
    jmp     .Lapply
.Lret1:

/* ------- r = b - r ;  p = r ;  rr = r.r ------- */
    movq    S_N(%rbp), %r11
    movq    S_B(%rbp), %rsi         /* b */
    movq    S_R(%rbp), %rdi         /* r */
    movq    S_P(%rbp), %r9          /* p */
    vxorpd  %ymm3, %ymm3, %ymm3
    xorq    %rax, %rax
    movq    %r11, %rdx
    andq    $-4, %rdx
    je      .Lrs3
.Lrs1:
    vmovupd (%rsi,%rax,8), %ymm0
    vsubpd  (%rdi,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax,8)
    vmovupd %ymm0, (%r9,%rax,8)
    vmulpd  %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm3, %ymm3
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Lrs1
.Lrs3:
    HSUM                            /* reduce before scalar tail */
    cmpq    %r11, %rax
    jae     .Lrs4
.Lrs2:
    vmovsd  (%rsi,%rax,8), %xmm0
    vsubsd  (%rdi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    vmovsd  %xmm0, (%r9,%rax,8)
    vmulsd  %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    addq    $1, %rax
    cmpq    %r11, %rax
    jb      .Lrs2
.Lrs4:
    vmovsd  %xmm3, S_RR(%rbp)

/* ---------------- iterations ---------------- */
    movq    S_ITERS(%rbp), %rax
    movq    %rax, S_CNT(%rbp)
.Liter:
    movq    S_CNT(%rbp), %rax
    testq   %rax, %rax
    jle     .Lfinish

    /* ap = A p */
    movq    S_P(%rbp),  %rdi
    movq    S_AP(%rbp), %rsi
    leaq    .Lret2(%rip), %r15
    jmp     .Lapply
.Lret2:

    /* pap = p . ap */
    movq    S_N(%rbp),  %r11
    movq    S_P(%rbp),  %rsi
    movq    S_AP(%rbp), %rdi
    vxorpd  %ymm3, %ymm3, %ymm3
    xorq    %rax, %rax
    movq    %r11, %rdx
    andq    $-4, %rdx
    je      .Ldp3
.Ldp1:
    vmovupd (%rsi,%rax,8), %ymm0
    vmulpd  (%rdi,%rax,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Ldp1
.Ldp3:
    HSUM                            /* reduce before scalar tail */
    cmpq    %r11, %rax
    jae     .Ldp4
.Ldp2:
    vmovsd  (%rsi,%rax,8), %xmm0
    vmulsd  (%rdi,%rax,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3
    addq    $1, %rax
    cmpq    %r11, %rax
    jb      .Ldp2
.Ldp4:

    /* alpha = rr / pap */
    vmovsd  S_RR(%rbp), %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, S_TMP(%rbp)
    vbroadcastsd S_TMP(%rbp), %ymm7

    /* x += alpha*p ; r -= alpha*ap ; rr_new = r.r */
    movq    S_N(%rbp),  %r11
    movq    S_X(%rbp),  %rsi        /* x  */
    movq    S_P(%rbp),  %rdi        /* p  */
    movq    S_R(%rbp),  %r9         /* r  */
    movq    S_AP(%rbp), %rbx        /* ap */
    vxorpd  %ymm3, %ymm3, %ymm3
    xorq    %rax, %rax
    movq    %r11, %rdx
    andq    $-4, %rdx
    je      .Lax3
.Lax1:
    vmovupd (%rdi,%rax,8), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vaddpd  (%rsi,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax,8)
    vmovupd (%rbx,%rax,8), %ymm1
    vmulpd  %ymm7, %ymm1, %ymm1
    vmovupd (%r9,%rax,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rax,8)
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Lax1
.Lax3:
    HSUM                            /* reduce before scalar tail */
    cmpq    %r11, %rax
    jae     .Lax4
.Lax2:
    vmovsd  (%rdi,%rax,8), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vaddsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)
    vmovsd  (%rbx,%rax,8), %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vmovsd  (%r9,%rax,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rax,8)
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    addq    $1, %rax
    cmpq    %r11, %rax
    jb      .Lax2
.Lax4:
    vmovsd  %xmm3, S_RRN(%rbp)

    /* on the final iteration p is not needed any more */
    movq    S_CNT(%rbp), %rax
    cmpq    $1, %rax
    je      .Literend

    /* beta = rr_new / rr ; p = r + beta*p */
    vmovsd  S_RRN(%rbp), %xmm0
    vdivsd  S_RR(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, S_TMP(%rbp)
    vbroadcastsd S_TMP(%rbp), %ymm7
    movq    S_N(%rbp), %r11
    movq    S_R(%rbp), %rsi         /* r */
    movq    S_P(%rbp), %rdi         /* p */
    xorq    %rax, %rax
    movq    %r11, %rdx
    andq    $-4, %rdx
    je      .Lpb3
.Lpb1:
    vmovupd (%rdi,%rax,8), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vaddpd  (%rsi,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Lpb1
.Lpb3:
    cmpq    %r11, %rax
    jae     .Literend
.Lpb2:
    vmovsd  (%rdi,%rax,8), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vaddsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    addq    $1, %rax
    cmpq    %r11, %rax
    jb      .Lpb2

.Literend:
    vmovsd  S_RRN(%rbp), %xmm0
    vmovsd  %xmm0, S_RR(%rbp)
    movq    S_CNT(%rbp), %rax
    decq    %rax
    movq    %rax, S_CNT(%rbp)
    jmp     .Liter

.Lfinish:
    vmovsd  S_RR(%rbp), %xmm0
    vzeroupper
    leaq    -40(%rbp), %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ============================================================
   .Lapply :  dst = A * src
   entry : rdi = src, rsi = dst, r15 = continuation address
   uses  : r8 = i, r9 = j, r10 = nz, r11 = nyz, r12 = nx,
           r13 = ny, rbx = src row, rcx = dst row,
           r14 = neighbour row pointer, rax/rdx scratch,
           ymm0-ymm3, ymm6
   preserves rdi, rsi, r15 and the stack frame
   ============================================================ */
.Lapply:
    movq    S_NZ(%rbp),  %r10       /* nz  */
    movq    S_NYZ(%rbp), %r11       /* nyz */
    movq    S_NX(%rbp),  %r12       /* nx  */
    movq    S_NY(%rbp),  %r13       /* ny  */
    vbroadcastsd .Lsix(%rip), %ymm6

    xorq    %r8, %r8                /* i = 0 */
.LAi:
    xorq    %r9, %r9                /* j = 0 */
.LAj:
    /* base = (i*ny + j)*nz */
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    imulq   %r10, %rax
    leaq    (%rdi,%rax,8), %rbx     /* s = src + base */
    leaq    (%rsi,%rax,8), %rcx     /* d = dst + base */

    /* ---- k direction: d[k] = 6*s[k] - s[k-1] - s[k+1] ---- */
    cmpq    $1, %r10
    jne     .LAkgen
    vmovsd  (%rbx), %xmm0
    vmulsd  .Lsix(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    jmp     .LAkdone
.LAkgen:
    /* k = 0 */
    vmovsd  (%rbx), %xmm0
    vmulsd  .Lsix(%rip), %xmm0, %xmm0
    vsubsd  8(%rbx), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    /* k = nz-1 */
    movq    %r10, %rax
    decq    %rax
    vmovsd  (%rbx,%rax,8), %xmm0
    vmulsd  .Lsix(%rip), %xmm0, %xmm0
    vsubsd  -8(%rbx,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    /* k = 1 .. nz-2 */
    movq    %r10, %rdx
    decq    %rdx                    /* limit = nz-1 */
    movq    $1, %rax
    cmpq    %rdx, %rax
    jae     .LAkdone
.LAkv:
    leaq    4(%rax), %r14
    cmpq    %rdx, %r14
    ja      .LAksc
    vmovupd (%rbx,%rax,8), %ymm0
    vmulpd  %ymm6, %ymm0, %ymm0
    vsubpd  -8(%rbx,%rax,8), %ymm0, %ymm0
    vsubpd  8(%rbx,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)
    movq    %r14, %rax
    cmpq    %rdx, %rax
    jb      .LAkv
    jmp     .LAkdone
.LAksc:
    vmovsd  (%rbx,%rax,8), %xmm0
    vmulsd  .Lsix(%rip), %xmm0, %xmm0
    vsubsd  -8(%rbx,%rax,8), %xmm0, %xmm0
    vsubsd  8(%rbx,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdx, %rax
    jb      .LAksc
.LAkdone:

    /* ---- j - 1 neighbour (row at base - nz) ---- */
    testq   %r9, %r9
    je      .LAjlo_skip
    movq    %r10, %rax
    negq    %rax
    leaq    (%rbx,%rax,8), %r14
    SUBROW  %r14
.LAjlo_skip:

    /* ---- j + 1 neighbour (row at base + nz) ---- */
    movq    %r13, %rax
    decq    %rax                    /* ny - 1 */
    cmpq    %rax, %r9
    jae     .LAjhi_skip
    leaq    (%rbx,%r10,8), %r14
    SUBROW  %r14
.LAjhi_skip:

    /* ---- i - 1 neighbour (row at base - nyz) ---- */
    testq   %r8, %r8
    je      .LAilo_skip
    movq    %r11, %rax
    negq    %rax
    leaq    (%rbx,%rax,8), %r14
    SUBROW  %r14
.LAilo_skip:

    /* ---- i + 1 neighbour (row at base + nyz) ---- */
    movq    %r12, %rax
    decq    %rax                    /* nx - 1 */
    cmpq    %rax, %r8
    jae     .LAihi_skip
    leaq    (%rbx,%r11,8), %r14
    SUBROW  %r14
.LAihi_skip:

    incq    %r9
    cmpq    %r13, %r9
    jb      .LAj
    incq    %r8
    cmpq    %r12, %r8
    jb      .LAi

    jmp     *%r15

    .size cg, .-cg

    .section .rodata
    .align 8
.Lsix:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
