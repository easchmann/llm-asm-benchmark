/* call-id: 827569
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Unpreconditioned conjugate gradient for the 3D 7-point Laplacian.
 * work layout:  r = work, p = work + n, Ap = work + 2n   (n = nx*ny*nz)
 */

    .section .rodata
    .p2align 3
.Lsix:
    .double 6.0

    .text

/* ---- stack slot offsets relative to %rbp -------------------------------- */
    .set S_NX,      -56
    .set S_NY,      -64
    .set S_NZ,      -72
    .set S_N,       -80
    .set S_ITERS,   -88
    .set S_B,       -96
    .set S_X,      -104
    .set S_R,      -112
    .set S_P,      -120
    .set S_AP,     -128
    .set S_NYZ8,   -136
    .set S_NXM1,   -144
    .set S_NYM1,   -152
    .set S_MIDEND, -160
    .set S_NEGNYZ8,-168
    .set S_NZ8,    -176
    .set S_RR,     -184
    .set S_ALPHA,  -192
    .set S_BETA,   -200
    .set S_N8,     -208

/* ---- one stencil output element ----------------------------------------
 * %r8  = base of current input line (u)
 * %r9  = base of current output line
 * %rax = byte offset of k inside the line
 * %r10/%r11 = byte offsets to i-1 / i+1 line (0 if absent)
 * %rcx/%rdx = byte offsets to j-1 / j+1 line (0 if absent)
 * xmm10..xmm13 = all-ones / zero masks for those four neighbours
 * xmm14 = 6.0
 * clobbers %rsi, xmm0..xmm3
 */
.macro SCALAR_ELEM dol, dor
    lea     (%r8,%rax), %rsi
    vmovsd  (%rsi,%r10), %xmm1
    vandpd  %xmm10, %xmm1, %xmm1
    vmovsd  (%rsi,%r11), %xmm2
    vandpd  %xmm11, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%rsi,%rcx), %xmm2
    vandpd  %xmm12, %xmm2, %xmm2
    vmovsd  (%rsi,%rdx), %xmm3
    vandpd  %xmm13, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
.if \dol
    vaddsd  -8(%rsi), %xmm1, %xmm1
.endif
.if \dor
    vaddsd  8(%rsi), %xmm1, %xmm1
.endif
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax)
.endm

/* ---- four stencil output elements (both k-neighbours present) ---------- */
.macro VEC_ELEM
    lea     (%r8,%rax), %rsi
    vmovupd (%rsi,%r10), %ymm1
    vandpd  %ymm10, %ymm1, %ymm1
    vmovupd (%rsi,%r11), %ymm2
    vandpd  %ymm11, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd (%rsi,%rcx), %ymm2
    vandpd  %ymm12, %ymm2, %ymm2
    vmovupd (%rsi,%rdx), %ymm3
    vandpd  %ymm13, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd -8(%rsi), %ymm2
    vmovupd 8(%rsi), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax)
.endm

    .globl cg
    .type cg,@function
cg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $232, %rsp

    mov     %rdi, S_NX(%rbp)
    mov     %rsi, S_NY(%rbp)
    mov     %rdx, S_NZ(%rbp)
    mov     %rcx, S_ITERS(%rbp)
    mov     %r8,  S_B(%rbp)
    mov     %r9,  S_X(%rbp)
    mov     16(%rbp), %r10              /* work */

    /* n = nx*ny*nz ; n8 = 8*n */
    mov     %rdi, %rax
    imul    %rsi, %rax
    imul    %rdx, %rax
    mov     %rax, S_N(%rbp)
    shl     $3, %rax
    mov     %rax, S_N8(%rbp)

    mov     %r10, S_R(%rbp)
    add     %rax, %r10
    mov     %r10, S_P(%rbp)
    add     %rax, %r10
    mov     %r10, S_AP(%rbp)

    /* nyz8 = 8*ny*nz */
    mov     %rsi, %rax
    imul    %rdx, %rax
    shl     $3, %rax
    mov     %rax, S_NYZ8(%rbp)
    neg     %rax
    mov     %rax, S_NEGNYZ8(%rbp)

    /* nz8, midend = 8*(nz-1) */
    mov     %rdx, %rax
    shl     $3, %rax
    mov     %rax, S_NZ8(%rbp)
    sub     $8, %rax
    mov     %rax, S_MIDEND(%rbp)

    mov     %rdi, %rax
    dec     %rax
    mov     %rax, S_NXM1(%rbp)
    mov     %rsi, %rax
    dec     %rax
    mov     %rax, S_NYM1(%rbp)

/* ---- Ap <- A*x --------------------------------------------------------- */
    mov     S_X(%rbp), %rdi
    mov     S_AP(%rbp), %rsi
    call    .Lstencil

/* ---- r = b - A*x ; p = r ; rr = r.r ------------------------------------ */
    mov     S_B(%rbp), %rdi
    mov     S_AP(%rbp), %rsi
    mov     S_R(%rbp), %rdx
    mov     S_P(%rbp), %rcx
    mov     S_N8(%rbp), %r8
    sub     $32, %r8
    xor     %rax, %rax
    vxorpd  %xmm0, %xmm0, %xmm0
    cmp     %r8, %rax
    jg      .Lres_vd
.Lres_v:
    vmovupd (%rdi,%rax), %ymm1
    vmovupd (%rsi,%rax), %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax)
    vmovupd %ymm1, (%rcx,%rax)
    vmulpd  %ymm1, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $32, %rax
    cmp     %r8, %rax
    jle     .Lres_v
.Lres_vd:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    mov     S_N8(%rbp), %r8
.Lres_s:
    cmp     %r8, %rax
    jge     .Lres_d
    vmovsd  (%rdi,%rax), %xmm1
    vmovsd  (%rsi,%rax), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax)
    vmovsd  %xmm1, (%rcx,%rax)
    vmulsd  %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $8, %rax
    jmp     .Lres_s
.Lres_d:
    vmovsd  %xmm0, S_RR(%rbp)

/* ---- main CG loop ------------------------------------------------------ */
.Lmain:
    mov     S_ITERS(%rbp), %rax
    test    %rax, %rax
    jle     .Ldone
    dec     %rax
    mov     %rax, S_ITERS(%rbp)

    /* Ap = A*p */
    mov     S_P(%rbp), %rdi
    mov     S_AP(%rbp), %rsi
    call    .Lstencil

    /* pAp = p.Ap */
    mov     S_P(%rbp), %rdi
    mov     S_AP(%rbp), %rsi
    call    .Ldot

    /* alpha = rr / pAp */
    vmovsd  S_RR(%rbp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, S_ALPHA(%rbp)
    vbroadcastsd S_ALPHA(%rbp), %ymm7

    /* x += alpha*p ; r -= alpha*Ap ; rrnew = r.r */
    mov     S_X(%rbp), %rdi
    mov     S_P(%rbp), %rsi
    mov     S_R(%rbp), %rdx
    mov     S_AP(%rbp), %rcx
    mov     S_N8(%rbp), %r8
    sub     $32, %r8
    xor     %rax, %rax
    vxorpd  %xmm0, %xmm0, %xmm0
    cmp     %r8, %rax
    jg      .Lupd_vd
.Lupd_v:
    vmovupd (%rsi,%rax), %ymm1
    vmulpd  %ymm7, %ymm1, %ymm1
    vmovupd (%rdi,%rax), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rax)
    vmovupd (%rcx,%rax), %ymm3
    vmulpd  %ymm7, %ymm3, %ymm3
    vmovupd (%rdx,%rax), %ymm4
    vsubpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%rax)
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $32, %rax
    cmp     %r8, %rax
    jle     .Lupd_v
.Lupd_vd:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    mov     S_N8(%rbp), %r8
.Lupd_s:
    cmp     %r8, %rax
    jge     .Lupd_d
    vmovsd  (%rsi,%rax), %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  (%rdi,%rax), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rax)
    vmovsd  (%rcx,%rax), %xmm2
    vmulsd  %xmm7, %xmm2, %xmm2
    vmovsd  (%rdx,%rax), %xmm3
    vsubsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx,%rax)
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    add     $8, %rax
    jmp     .Lupd_s
.Lupd_d:
    /* beta = rrnew / rrold ; rr = rrnew */
    vmovsd  S_RR(%rbp), %xmm1
    vmovsd  %xmm0, S_RR(%rbp)
    vdivsd  %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, S_BETA(%rbp)
    vbroadcastsd S_BETA(%rbp), %ymm7

    /* p = r + beta*p */
    mov     S_R(%rbp), %rdi
    mov     S_P(%rbp), %rsi
    mov     S_N8(%rbp), %r8
    sub     $32, %r8
    xor     %rax, %rax
    cmp     %r8, %rax
    jg      .Lp_vd
.Lp_v:
    vmovupd (%rsi,%rax), %ymm1
    vmulpd  %ymm7, %ymm1, %ymm1
    vaddpd  (%rdi,%rax), %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax)
    add     $32, %rax
    cmp     %r8, %rax
    jle     .Lp_v
.Lp_vd:
    mov     S_N8(%rbp), %r8
.Lp_s:
    cmp     %r8, %rax
    jge     .Lp_d
    vmovsd  (%rsi,%rax), %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  (%rdi,%rax), %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax)
    add     $8, %rax
    jmp     .Lp_s
.Lp_d:
    jmp     .Lmain

.Ldone:
    vmovsd  S_RR(%rbp), %xmm0
    vzeroupper
    add     $232, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

/* ---- dot product: %rdi . %rsi over n elements, result in %xmm0 --------- */
.Ldot:
    mov     S_N8(%rbp), %r8
    sub     $32, %r8
    xor     %rax, %rax
    vxorpd  %xmm0, %xmm0, %xmm0
    cmp     %r8, %rax
    jg      .Ldot_vd
.Ldot_v:
    vmovupd (%rdi,%rax), %ymm2
    vmulpd  (%rsi,%rax), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $32, %rax
    cmp     %r8, %rax
    jle     .Ldot_v
.Ldot_vd:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    mov     S_N8(%rbp), %r8
.Ldot_s:
    cmp     %r8, %rax
    jge     .Ldot_d
    vmovsd  (%rdi,%rax), %xmm2
    vmulsd  (%rsi,%rax), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $8, %rax
    jmp     .Ldot_s
.Ldot_d:
    ret

/* ---- out = A * u ;  %rdi = u, %rsi = out ------------------------------- */
.Lstencil:
    vpcmpeqd %ymm15, %ymm15, %ymm15          /* all ones */
    vbroadcastsd .Lsix(%rip), %ymm14
    mov     %rdi, %r8                        /* current input line  */
    mov     %rsi, %r9                        /* current output line */
    mov     S_NZ(%rbp), %r13
    mov     S_MIDEND(%rbp), %r12
    sub     $32, %r12                        /* vector loop bound   */
    xor     %rbx, %rbx                       /* i */
.Lst_i:
    cmp     S_NX(%rbp), %rbx
    jge     .Lst_iend
    xor     %r10, %r10
    vxorpd  %xmm10, %xmm10, %xmm10
    test    %rbx, %rbx
    jz      1f
    mov     S_NEGNYZ8(%rbp), %r10
    vmovapd %ymm15, %ymm10
1:
    xor     %r11, %r11
    vxorpd  %xmm11, %xmm11, %xmm11
    cmp     S_NXM1(%rbp), %rbx
    jge     2f
    mov     S_NYZ8(%rbp), %r11
    vmovapd %ymm15, %ymm11
2:
    xor     %r15, %r15                       /* j */
.Lst_j:
    cmp     S_NY(%rbp), %r15
    jge     .Lst_jend
    xor     %rcx, %rcx
    vxorpd  %xmm12, %xmm12, %xmm12
    test    %r15, %r15
    jz      3f
    mov     S_NZ8(%rbp), %rcx
    neg     %rcx
    vmovapd %ymm15, %ymm12
3:
    xor     %rdx, %rdx
    vxorpd  %xmm13, %xmm13, %xmm13
    cmp     S_NYM1(%rbp), %r15
    jge     4f
    mov     S_NZ8(%rbp), %rdx
    vmovapd %ymm15, %ymm13
4:
    /* ---- one line of nz points ---- */
    cmp     $1, %r13
    je      .Lst_single
    xor     %rax, %rax
    SCALAR_ELEM 0,1                          /* k = 0        */
    mov     S_MIDEND(%rbp), %rax
    SCALAR_ELEM 1,0                          /* k = nz-1     */
    mov     $8, %rax
    cmp     %r12, %rax
    jg      .Lst_vd
.Lst_v:
    VEC_ELEM
    add     $32, %rax
    cmp     %r12, %rax
    jle     .Lst_v
.Lst_vd:
.Lst_s:
    cmp     S_MIDEND(%rbp), %rax
    jge     .Lst_lend
    SCALAR_ELEM 1,1
    add     $8, %rax
    jmp     .Lst_s
.Lst_single:
    xor     %rax, %rax
    SCALAR_ELEM 0,0
.Lst_lend:
    mov     S_NZ8(%rbp), %rax
    add     %rax, %r8
    add     %rax, %r9
    inc     %r15
    jmp     .Lst_j
.Lst_jend:
    inc     %rbx
    jmp     .Lst_i
.Lst_iend:
    ret

    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
