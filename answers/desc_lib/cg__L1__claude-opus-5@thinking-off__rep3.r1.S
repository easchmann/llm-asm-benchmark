/* cg.S — conjugate gradient with a 7-point Laplacian stencil
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 *   rdi=nx  rsi=ny  rdx=nz  rcx=iters  r8=b  r9=x  16(%rbp)=work
 *
 * work is split into three n-element vectors (n = nx*ny*nz):
 *   r = work,  p = work+n,  q = work+2n
 *
 * Frame layout (offsets from %rbp):
 *    16(%rbp)  : work (7th argument)
 *     8(%rbp)  : return address
 *     0(%rbp)  : saved rbp
 *    -8(%rbp)  : saved rbx
 *   -16(%rbp)  : saved r12
 *   -24(%rbp)  : saved r13
 *   -32(%rbp)  : saved r14
 *   -40(%rbp)  : saved r15
 *   -48(%rbp) and below : local slots  (F_* start at -48)
 *
 * x86-64 System V, GNU as, AT&T syntax, SSE2/AVX/AVX2 only.
 */

    .text
    .globl  cg
    .type   cg, @function

/* ------------- local slots (offsets from %rbp) -------------
 * These all live BELOW the five pushed callee-saved registers
 * (which occupy -8 .. -40), so they never clobber them.        */
    .set    F_NX,     -48
    .set    F_NY,     -56
    .set    F_NZ,     -64
    .set    F_ITERS,  -72
    .set    F_B,      -80
    .set    F_X,      -88
    .set    F_R,      -96
    .set    F_P,      -104
    .set    F_Q,      -112
    .set    F_N,      -120
    .set    F_NYNZ,   -128
    .set    F_RR,     -136
    .set    F_SCAL,   -144
    .set    F_RRNEW,  -152
    .set    F_SRC,    -160
    .set    F_DST,    -168
    .set    F_PIM1,   -176
    .set    F_PIP1,   -184
    .set    F_PJM1,   -192
    .set    F_PJP1,   -200
    .set    F_RET,    -208
    .set    F_SAVEBX, -216
/* bytes to reserve below the pushed registers: 216 - 40 = 176,
 * rounded up to keep %rsp 16-byte aligned.                      */
    .set    F_SIZE,   208

cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx                        /* -8(%rbp)  */
    pushq   %r12                        /* -16(%rbp) */
    pushq   %r13                        /* -24(%rbp) */
    pushq   %r14                        /* -32(%rbp) */
    pushq   %r15                        /* -40(%rbp) */
    subq    $F_SIZE, %rsp               /* locals start at -48(%rbp) */

    movq    16(%rbp), %r10              /* work */

    movq    %rdi, F_NX(%rbp)
    movq    %rsi, F_NY(%rbp)
    movq    %rdx, F_NZ(%rbp)
    movq    %rcx, F_ITERS(%rbp)
    movq    %r8,  F_B(%rbp)
    movq    %r9,  F_X(%rbp)

    movq    %rsi, %rax
    imulq   %rdx, %rax                  /* ny*nz */
    movq    %rax, F_NYNZ(%rbp)
    imulq   %rdi, %rax                  /* n = nx*ny*nz */
    movq    %rax, F_N(%rbp)

    movq    %r10, F_R(%rbp)
    leaq    (%r10,%rax,8), %r11
    movq    %r11, F_P(%rbp)
    leaq    (%r11,%rax,8), %r11
    movq    %r11, F_Q(%rbp)

/* ----------------------- r <- A(x) ----------------------- */
    movq    F_X(%rbp), %rax
    movq    %rax, F_SRC(%rbp)
    movq    F_R(%rbp), %rax
    movq    %rax, F_DST(%rbp)
    movq    $0, F_RET(%rbp)
    jmp     .Lstencil
.Lret0:

/* ------------ r <- b - r ;  p <- r ;  rr <- r.r ---------- */
    movq    F_B(%rbp), %rdi
    movq    F_R(%rbp), %rsi
    movq    F_P(%rbp), %rdx
    movq    F_N(%rbp), %r11
    xorl    %eax, %eax
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    movq    %r11, %r10
    andq    $-4, %r10
    je      .Lin_t
.Lin_v:
    vmovupd (%rdi,%rax,8), %ymm0
    vsubpd  (%rsi,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax,8)
    vmovupd %ymm0, (%rdx,%rax,8)
    vmulpd  %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Lin_v
.Lin_t:
    cmpq    %r11, %rax
    jae     .Lin_d
.Lin_s:
    vmovsd  (%rdi,%rax,8), %xmm0
    vsubsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)
    vmovsd  %xmm0, (%rdx,%rax,8)
    vmulsd  %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm5
    incq    %rax
    cmpq    %r11, %rax
    jb      .Lin_s
.Lin_d:
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, F_RR(%rbp)

/* -------------------- main iteration -------------------- */
    movq    F_ITERS(%rbp), %rbx
    testq   %rbx, %rbx
    jle     .Ldone

.Liter:
    /* q <- A(p) */
    movq    F_P(%rbp), %rax
    movq    %rax, F_SRC(%rbp)
    movq    F_Q(%rbp), %rax
    movq    %rax, F_DST(%rbp)
    movq    $1, F_RET(%rbp)
    jmp     .Lstencil
.Lret1:

    /* p.q */
    movq    F_P(%rbp), %rdi
    movq    F_Q(%rbp), %rsi
    movq    F_N(%rbp), %r11
    xorl    %eax, %eax
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    movq    %r11, %r10
    andq    $-4, %r10
    je      .Lpq_t
.Lpq_v:
    vmovupd (%rdi,%rax,8), %ymm0
    vmulpd  (%rsi,%rax,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Lpq_v
.Lpq_t:
    cmpq    %r11, %rax
    jae     .Lpq_d
.Lpq_s:
    vmovsd  (%rdi,%rax,8), %xmm0
    vmulsd  (%rsi,%rax,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    incq    %rax
    cmpq    %r11, %rax
    jb      .Lpq_s
.Lpq_d:
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0

    /* alpha = rr / (p.q) */
    vmovsd  F_RR(%rbp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, F_SCAL(%rbp)

    /* x += alpha*p ; r -= alpha*q ; rr_new = r.r */
    movq    F_X(%rbp), %rdi
    movq    F_P(%rbp), %rsi
    movq    F_R(%rbp), %rdx
    movq    F_Q(%rbp), %rcx
    movq    F_N(%rbp), %r11
    xorl    %eax, %eax
    vbroadcastsd F_SCAL(%rbp), %ymm3
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    movq    %r11, %r10
    andq    $-4, %r10
    je      .Lup_t
.Lup_v:
    vmovupd (%rsi,%rax,8), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  (%rdi,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax,8)

    vmovupd (%rcx,%rax,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)

    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Lup_v
.Lup_t:
    cmpq    %r11, %rax
    jae     .Lup_d
.Lup_s:
    vmovsd  (%rsi,%rax,8), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vaddsd  (%rdi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)

    vmovsd  (%rcx,%rax,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)

    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5
    incq    %rax
    cmpq    %r11, %rax
    jb      .Lup_s
.Lup_d:
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, F_RRNEW(%rbp)

    /* beta = rr_new / rr */
    vmovsd  F_RR(%rbp), %xmm1
    vdivsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, F_SCAL(%rbp)

    /* p <- r + beta*p */
    movq    F_R(%rbp), %rdi
    movq    F_P(%rbp), %rsi
    movq    F_N(%rbp), %r11
    xorl    %eax, %eax
    vbroadcastsd F_SCAL(%rbp), %ymm3
    movq    %r11, %r10
    andq    $-4, %r10
    je      .Lpu_t
.Lpu_v:
    vmovupd (%rsi,%rax,8), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  (%rdi,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Lpu_v
.Lpu_t:
    cmpq    %r11, %rax
    jae     .Lpu_d
.Lpu_s:
    vmovsd  (%rsi,%rax,8), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vaddsd  (%rdi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)
    incq    %rax
    cmpq    %r11, %rax
    jb      .Lpu_s
.Lpu_d:

    /* rr = rr_new */
    vmovsd  F_RRNEW(%rbp), %xmm0
    vmovsd  %xmm0, F_RR(%rbp)

    decq    %rbx
    jne     .Liter

.Ldone:
    vmovsd  F_RR(%rbp), %xmm0
    vzeroupper
    addq    $F_SIZE, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ================================================================
 *  .Lstencil :  dst <- A(src)
 *
 *  Entered with "jmp"; caller sets F_SRC, F_DST and F_RET (0 or 1).
 *
 *  For a fixed (i,j) the i-1, i+1, j-1, j+1 neighbours are entire
 *  contiguous lines of nz doubles, so they can be subtracted with
 *  full-width vector operations.  Absent neighbour lines are handled
 *  without branching in the inner loop: the pointer is redirected to
 *  the centre line (always readable) and an AND mask of 0 discards
 *  the loaded values.
 *
 *  The k-1 / k+1 contributions are then folded in by two passes over
 *  the output line shifted by one element.
 *
 *  Register use inside the stencil:
 *    rbx = i      r12 = j      r13 = k
 *    r8 = nx      r9 = ny      r10 = nz     r11 = ny*nz
 *    rsi = src line   rdi = dst line
 *    ymm8..ymm11 = neighbour masks   ymm15 = 6.0
 * ================================================================ */
.Lstencil:
    movq    %rbx, F_SAVEBX(%rbp)

    movq    F_NX(%rbp),   %r8
    movq    F_NY(%rbp),   %r9
    movq    F_NZ(%rbp),   %r10
    movq    F_NYNZ(%rbp), %r11
    movq    F_SRC(%rbp),  %r14
    movq    F_DST(%rbp),  %r15

    vbroadcastsd .Lsix(%rip), %ymm15

    xorl    %ebx, %ebx                  /* i = 0 */

.Lst_i:
    xorl    %r12d, %r12d                /* j = 0 */

    /* masks depending only on i */
    vxorpd  %xmm8, %xmm8, %xmm8
    testq   %rbx, %rbx
    je      .Lst_noim1
    vcmpeqpd %ymm8, %ymm8, %ymm8
.Lst_noim1:
    vxorpd  %xmm9, %xmm9, %xmm9
    leaq    -1(%r8), %rax
    cmpq    %rax, %rbx
    jge     .Lst_noip1
    vcmpeqpd %ymm9, %ymm9, %ymm9
.Lst_noip1:

.Lst_j:
    /* line base = (i*ny + j)*nz */
    movq    %rbx, %rax
    imulq   %r9,  %rax
    addq    %r12, %rax
    imulq   %r10, %rax
    leaq    (%r14,%rax,8), %rsi
    leaq    (%r15,%rax,8), %rdi

    /* i-1 line */
    movq    %rsi, %rax
    testq   %rbx, %rbx
    je      .Lst_pim1
    movq    %r11, %rcx
    negq    %rcx
    leaq    (%rsi,%rcx,8), %rax
.Lst_pim1:
    movq    %rax, F_PIM1(%rbp)

    /* i+1 line */
    movq    %rsi, %rax
    leaq    -1(%r8), %rcx
    cmpq    %rcx, %rbx
    jge     .Lst_pip1
    leaq    (%rsi,%r11,8), %rax
.Lst_pip1:
    movq    %rax, F_PIP1(%rbp)

    /* j-1 line + mask */
    vxorpd  %xmm10, %xmm10, %xmm10
    movq    %rsi, %rax
    testq   %r12, %r12
    je      .Lst_pjm1
    vcmpeqpd %ymm10, %ymm10, %ymm10
    movq    %r10, %rcx
    negq    %rcx
    leaq    (%rsi,%rcx,8), %rax
.Lst_pjm1:
    movq    %rax, F_PJM1(%rbp)

    /* j+1 line + mask */
    vxorpd  %xmm11, %xmm11, %xmm11
    movq    %rsi, %rax
    leaq    -1(%r9), %rcx
    cmpq    %rcx, %r12
    jge     .Lst_pjp1
    vcmpeqpd %ymm11, %ymm11, %ymm11
    leaq    (%rsi,%r10,8), %rax
.Lst_pjp1:
    movq    %rax, F_PJP1(%rbp)

    /* ---- k loop: 6*centre - (i,j) neighbour lines ---- */
    xorl    %r13d, %r13d                /* k = 0 */
    movq    %r10, %rcx
    andq    $-4, %rcx                   /* nz rounded down to 4 */
    testq   %rcx, %rcx
    je      .Lst_kt

.Lst_kv:
    vmovupd (%rsi,%r13,8), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm1

    movq    F_PIM1(%rbp), %rax
    vmovupd (%rax,%r13,8), %ymm2
    vandpd  %ymm8, %ymm2, %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1

    movq    F_PIP1(%rbp), %rax
    vmovupd (%rax,%r13,8), %ymm2
    vandpd  %ymm9, %ymm2, %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1

    movq    F_PJM1(%rbp), %rax
    vmovupd (%rax,%r13,8), %ymm2
    vandpd  %ymm10, %ymm2, %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1

    movq    F_PJP1(%rbp), %rax
    vmovupd (%rax,%r13,8), %ymm2
    vandpd  %ymm11, %ymm2, %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1

    vmovupd %ymm1, (%rdi,%r13,8)
    addq    $4, %r13
    cmpq    %rcx, %r13
    jb      .Lst_kv

.Lst_kt:
    cmpq    %r10, %r13
    jae     .Lst_kd
.Lst_ks:
    vmovsd  (%rsi,%r13,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm1

    movq    F_PIM1(%rbp), %rax
    vmovsd  (%rax,%r13,8), %xmm2
    vandpd  %xmm8, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1

    movq    F_PIP1(%rbp), %rax
    vmovsd  (%rax,%r13,8), %xmm2
    vandpd  %xmm9, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1

    movq    F_PJM1(%rbp), %rax
    vmovsd  (%rax,%r13,8), %xmm2
    vandpd  %xmm10, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1

    movq    F_PJP1(%rbp), %rax
    vmovsd  (%rax,%r13,8), %xmm2
    vandpd  %xmm11, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1

    vmovsd  %xmm1, (%rdi,%r13,8)
    incq    %r13
    cmpq    %r10, %r13
    jb      .Lst_ks
.Lst_kd:

    /* ---- k-1 and k+1 contributions (only if nz >= 2) ---- */
    leaq    -1(%r10), %rcx              /* m = nz-1 */
    testq   %rcx, %rcx
    jle     .Lst_knd

    /* dst[t+1] -= src[t]  for t = 0 .. m-1 */
    xorl    %r13d, %r13d
    movq    %rcx, %rax
    andq    $-4, %rax
    je      .Lst_m_t
.Lst_m_v:
    vmovupd 8(%rdi,%r13,8), %ymm1
    vsubpd  (%rsi,%r13,8), %ymm1, %ymm1
    vmovupd %ymm1, 8(%rdi,%r13,8)
    addq    $4, %r13
    cmpq    %rax, %r13
    jb      .Lst_m_v
.Lst_m_t:
    cmpq    %rcx, %r13
    jae     .Lst_m_d
.Lst_m_s:
    vmovsd  8(%rdi,%r13,8), %xmm1
    vsubsd  (%rsi,%r13,8), %xmm1, %xmm1
    vmovsd  %xmm1, 8(%rdi,%r13,8)
    incq    %r13
    cmpq    %rcx, %r13
    jb      .Lst_m_s
.Lst_m_d:

    /* dst[t] -= src[t+1]  for t = 0 .. m-1 */
    xorl    %r13d, %r13d
    movq    %rcx, %rax
    andq    $-4, %rax
    je      .Lst_p_t
.Lst_p_v:
    vmovupd (%rdi,%r13,8), %ymm1
    vsubpd  8(%rsi,%r13,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%r13,8)
    addq    $4, %r13
    cmpq    %rax, %r13
    jb      .Lst_p_v
.Lst_p_t:
    cmpq    %rcx, %r13
    jae     .Lst_p_d
.Lst_p_s:
    vmovsd  (%rdi,%r13,8), %xmm1
    vsubsd  8(%rsi,%r13,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%r13,8)
    incq    %r13
    cmpq    %rcx, %r13
    jb      .Lst_p_s
.Lst_p_d:
.Lst_knd:

    incq    %r12
    cmpq    %r9, %r12
    jb      .Lst_j

    incq    %rbx
    cmpq    %r8, %rbx
    jb      .Lst_i

    movq    F_SAVEBX(%rbp), %rbx
    cmpq    $0, F_RET(%rbp)
    je      .Lret0
    jmp     .Lret1

    .size   cg, .-cg

    .section .rodata
    .align  8
.Lsix:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
