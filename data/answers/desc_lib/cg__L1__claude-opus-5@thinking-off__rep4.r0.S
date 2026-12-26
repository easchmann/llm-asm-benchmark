/* cg.S - conjugate gradient with 7-point Laplacian stencil
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * rdi=nx  rsi=ny  rdx=nz  rcx=iters  r8=b  r9=x  [rsp+8]=work
 *
 * work layout (n = nx*ny*nz doubles each):
 *   r = work          (offset 0)
 *   p = work + n
 *   q = work + 2n
 */

    .text
    .globl cg
    .type cg, @function

/* ---------------------------------------------------------------- */
/* Stack frame layout (relative to rbp)                             */
/*   -8   : nx                                                      */
/*   -16  : ny                                                      */
/*   -24  : nz                                                      */
/*   -32  : iters                                                   */
/*   -40  : b                                                       */
/*   -48  : x                                                       */
/*   -56  : r   (= work)                                            */
/*   -64  : p                                                       */
/*   -72  : q                                                       */
/*   -80  : n   (total points)                                      */
/*   -88  : nz*8   (row byte stride)                                */
/*   -96  : ny*nz*8 (plane byte stride)                             */
/*   -104 : rr                                                      */
/*   -112 : alpha / temp                                            */
/*   -120 : beta  / temp                                            */
/*   -128 : saved loop counter                                      */
/* ---------------------------------------------------------------- */

cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $160, %rsp

    /* stash arguments */
    movq    %rdi, -8(%rbp)          /* nx */
    movq    %rsi, -16(%rbp)         /* ny */
    movq    %rdx, -24(%rbp)         /* nz */
    movq    %rcx, -32(%rbp)         /* iters */
    movq    %r8,  -40(%rbp)         /* b */
    movq    %r9,  -48(%rbp)         /* x */

    movq    16(%rbp), %rax          /* work */
    movq    %rax, -56(%rbp)         /* r = work */

    /* n = nx*ny*nz */
    movq    -8(%rbp), %rax
    imulq   -16(%rbp), %rax
    imulq   -24(%rbp), %rax
    movq    %rax, -80(%rbp)         /* n */

    leaq    0(,%rax,8), %rcx        /* n*8 */
    movq    16(%rbp), %rdx
    addq    %rcx, %rdx
    movq    %rdx, -64(%rbp)         /* p = work + n */
    addq    %rcx, %rdx
    movq    %rdx, -72(%rbp)         /* q = work + 2n */

    /* byte strides */
    movq    -24(%rbp), %rax
    shlq    $3, %rax
    movq    %rax, -88(%rbp)         /* rowbytes = nz*8 */
    movq    -16(%rbp), %rax
    imulq   -24(%rbp), %rax
    shlq    $3, %rax
    movq    %rax, -96(%rbp)         /* planebytes = ny*nz*8 */

    /* ---------------- r = A(x) ---------------- */
    movq    -48(%rbp), %rdi         /* in  = x */
    movq    -56(%rbp), %rsi         /* out = r */
    call_stencil_1:
    leaq    stencil_ret1(%rip), %r15
    jmp     stencil

stencil_ret1:
    /* ---------------- r = b - r ; p = r ; rr = r.r ---------------- */
    movq    -40(%rbp), %rdi         /* b */
    movq    -56(%rbp), %rsi         /* r */
    movq    -64(%rbp), %rdx         /* p */
    movq    -80(%rbp), %rcx         /* n */
    vxorpd  %xmm4, %xmm4, %xmm4     /* accumulator for rr (xmm) */
    vxorpd  %ymm5, %ymm5, %ymm5     /* accumulator for rr (ymm) */
    xorq    %rax, %rax

    movq    %rcx, %r10
    andq    $-4, %r10               /* vector count */
    testq   %r10, %r10
    jz      .Lsub_tail

.Lsub_loop:
    vmovupd (%rdi,%rax,8), %ymm0    /* b */
    vmovupd (%rsi,%rax,8), %ymm1    /* A(x) */
    vsubpd  %ymm1, %ymm0, %ymm0     /* r = b - A(x) */
    vmovupd %ymm0, (%rsi,%rax,8)
    vmovupd %ymm0, (%rdx,%rax,8)
    vfmadd231pd_emul_rr:
    vmulpd  %ymm0, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Lsub_loop

.Lsub_tail:
    cmpq    %rcx, %rax
    jae     .Lsub_done
.Lsub_tail_loop:
    vmovsd  (%rdi,%rax,8), %xmm0
    vmovsd  (%rsi,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)
    vmovsd  %xmm0, (%rdx,%rax,8)
    vmulsd  %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    addq    $1, %rax
    cmpq    %rcx, %rax
    jb      .Lsub_tail_loop

.Lsub_done:
    /* horizontal sum of ymm5 into xmm4 */
    vextractf128 $1, %ymm5, %xmm0
    vaddpd  %xmm0, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, -104(%rbp)       /* rr */

    /* ---------------- main iteration loop ---------------- */
    movq    -32(%rbp), %rbx         /* iters */
    testq   %rbx, %rbx
    jle     .Lfinish

.Literloop:
    movq    %rbx, -128(%rbp)

    /* q = A(p) */
    movq    -64(%rbp), %rdi         /* in  = p */
    movq    -72(%rbp), %rsi         /* out = q */
    leaq    stencil_ret2(%rip), %r15
    jmp     stencil

stencil_ret2:
    /* pq = p.q */
    movq    -64(%rbp), %rdi
    movq    -72(%rbp), %rsi
    movq    -80(%rbp), %rcx
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %ymm5, %ymm5, %ymm5
    xorq    %rax, %rax
    movq    %rcx, %r10
    andq    $-4, %r10
    testq   %r10, %r10
    jz      .Ldot_tail
.Ldot_loop:
    vmovupd (%rdi,%rax,8), %ymm0
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm5, %ymm5
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Ldot_loop
.Ldot_tail:
    cmpq    %rcx, %rax
    jae     .Ldot_done
.Ldot_tail_loop:
    vmovsd  (%rdi,%rax,8), %xmm0
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    addq    $1, %rax
    cmpq    %rcx, %rax
    jb      .Ldot_tail_loop
.Ldot_done:
    vextractf128 $1, %ymm5, %xmm0
    vaddpd  %xmm0, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4     /* xmm4 = p.q */

    /* alpha = rr / pq */
    vmovsd  -104(%rbp), %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, -112(%rbp)       /* alpha */

    /* x += alpha*p ; r -= alpha*q ; rr_new = r.r */
    movq    -48(%rbp), %rdi         /* x */
    movq    -64(%rbp), %rsi         /* p */
    movq    -56(%rbp), %rdx         /* r */
    movq    -72(%rbp), %r8          /* q */
    movq    -80(%rbp), %rcx         /* n */
    vbroadcastsd -112(%rbp), %ymm7  /* alpha (ymm) */
    vmovsd  -112(%rbp), %xmm8       /* alpha (xmm) */
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %ymm5, %ymm5, %ymm5
    xorq    %rax, %rax
    movq    %rcx, %r10
    andq    $-4, %r10
    testq   %r10, %r10
    jz      .Lupd_tail
.Lupd_loop:
    vmovupd (%rdi,%rax,8), %ymm0    /* x */
    vmovupd (%rsi,%rax,8), %ymm1    /* p */
    vmulpd  %ymm7, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax,8)

    vmovupd (%rdx,%rax,8), %ymm0    /* r */
    vmovupd (%r8,%rax,8), %ymm1     /* q */
    vmulpd  %ymm7, %ymm1, %ymm2
    vsubpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)

    vmulpd  %ymm0, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5

    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Lupd_loop
.Lupd_tail:
    cmpq    %rcx, %rax
    jae     .Lupd_done
.Lupd_tail_loop:
    vmovsd  (%rdi,%rax,8), %xmm0
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm8, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)

    vmovsd  (%rdx,%rax,8), %xmm0
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  %xmm8, %xmm1, %xmm2
    vsubsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)

    vmulsd  %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    addq    $1, %rax
    cmpq    %rcx, %rax
    jb      .Lupd_tail_loop
.Lupd_done:
    vextractf128 $1, %ymm5, %xmm0
    vaddpd  %xmm0, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4     /* rr_new */

    /* beta = rr_new / rr */
    vmovsd  -104(%rbp), %xmm1
    vmovsd  %xmm4, %xmm4, %xmm0
    vdivsd  %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, -120(%rbp)       /* beta */
    vmovsd  %xmm4, -104(%rbp)       /* rr = rr_new */

    /* p = r + beta*p */
    movq    -56(%rbp), %rdi         /* r */
    movq    -64(%rbp), %rsi         /* p */
    movq    -80(%rbp), %rcx
    vbroadcastsd -120(%rbp), %ymm7
    vmovsd  -120(%rbp), %xmm8
    xorq    %rax, %rax
    movq    %rcx, %r10
    andq    $-4, %r10
    testq   %r10, %r10
    jz      .Lpupd_tail
.Lpupd_loop:
    vmovupd (%rsi,%rax,8), %ymm1    /* p */
    vmovupd (%rdi,%rax,8), %ymm0    /* r */
    vmulpd  %ymm7, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Lpupd_loop
.Lpupd_tail:
    cmpq    %rcx, %rax
    jae     .Lpupd_done
.Lpupd_tail_loop:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdi,%rax,8), %xmm0
    vmulsd  %xmm8, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)
    addq    $1, %rax
    cmpq    %rcx, %rax
    jb      .Lpupd_tail_loop
.Lpupd_done:

    movq    -128(%rbp), %rbx
    decq    %rbx
    jnz     .Literloop

.Lfinish:
    vmovsd  -104(%rbp), %xmm0
    vzeroupper
    addq    $160, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret


/* ================================================================ */
/* stencil: out = A(in)                                             */
/*   entry: rdi = in, rsi = out, r15 = return address (jmp target)  */
/*   clobbers: rax,rbx,rcx,rdx,r8,r9,r10,r11,r12,r13,r14, xmm/ymm   */
/*   preserves: rbp frame, r15                                      */
/* ================================================================ */
stencil:
    movq    %rdi, -136(%rbp)        /* in base */
    movq    %rsi, -144(%rbp)        /* out base */

    /* r12 = i loop counter, r13 = in row ptr, r14 = out row ptr */
    xorq    %r12, %r12              /* i = 0 */

.Lsi_loop:
    xorq    %rbx, %rbx              /* j = 0 */

.Lsj_loop:
    /* base offset = (i*ny + j)*nz*8 */
    movq    %r12, %rax
    imulq   -16(%rbp), %rax
    addq    %rbx, %rax
    imulq   -24(%rbp), %rax
    shlq    $3, %rax                /* byte offset of row start */

    movq    -136(%rbp), %r13
    addq    %rax, %r13              /* in  row */
    movq    -144(%rbp), %r14
    addq    %rax, %r14              /* out row */

    /* ---- neighbour row pointers (0 means absent) ---- */
    /* i-1 : r8 */
    xorq    %r8, %r8
    testq   %r12, %r12
    jz      .Lno_im
    movq    %r13, %r8
    subq    -96(%rbp), %r8
.Lno_im:
    /* i+1 : r9 */
    xorq    %r9, %r9
    movq    %r12, %rax
    incq    %rax
    cmpq    -8(%rbp), %rax
    jae     .Lno_ip
    movq    %r13, %r9
    addq    -96(%rbp), %r9
.Lno_ip:
    /* j-1 : r10 */
    xorq    %r10, %r10
    testq   %rbx, %rbx
    jz      .Lno_jm
    movq    %r13, %r10
    subq    -88(%rbp), %r10
.Lno_jm:
    /* j+1 : r11 */
    xorq    %r11, %r11
    movq    %rbx, %rax
    incq    %rax
    cmpq    -16(%rbp), %rax
    jae     .Lno_jp
    movq    %r13, %r11
    addq    -88(%rbp), %r11
.Lno_jp:

    movq    -24(%rbp), %rcx         /* nz */

    /* ===== pass 1: out[k] = 6*in[k] - (i,j neighbours) ===== */
    vmovsd  .Lsix(%rip), %xmm9
    vbroadcastsd .Lsix(%rip), %ymm9

    xorq    %rax, %rax
    movq    %rcx, %rdx
    andq    $-4, %rdx
    testq   %rdx, %rdx
    jz      .Lp1_tail

.Lp1_loop:
    vmovupd (%r13,%rax,8), %ymm0
    vmulpd  %ymm9, %ymm0, %ymm0     /* 6*u */

    testq   %r8, %r8
    jz      .Lp1_a
    vmovupd (%r8,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.Lp1_a:
    testq   %r9, %r9
    jz      .Lp1_b
    vmovupd (%r9,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.Lp1_b:
    testq   %r10, %r10
    jz      .Lp1_c
    vmovupd (%r10,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.Lp1_c:
    testq   %r11, %r11
    jz      .Lp1_d
    vmovupd (%r11,%rax,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
.Lp1_d:
    vmovupd %ymm0, (%r14,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Lp1_loop

.Lp1_tail:
    cmpq    %rcx, %rax
    jae     .Lp1_done
.Lp1_tail_loop:
    vmovsd  (%r13,%rax,8), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    testq   %r8, %r8
    jz      .Lp1t_a
    vmovsd  (%r8,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lp1t_a:
    testq   %r9, %r9
    jz      .Lp1t_b
    vmovsd  (%r9,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lp1t_b:
    testq   %r10, %r10
    jz      .Lp1t_c
    vmovsd  (%r10,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lp1t_c:
    testq   %r11, %r11
    jz      .Lp1t_d
    vmovsd  (%r11,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lp1t_d:
    vmovsd  %xmm0, (%r14,%rax,8)
    addq    $1, %rax
    cmpq    %rcx, %rax
    jb      .Lp1_tail_loop
.Lp1_done:

    /* ===== pass 2: subtract in[k-1] for k=1..nz-1 ===== */
    cmpq    $2, %rcx
    jb      .Lp3                    /* nz < 2 : nothing to do */

    movq    %rcx, %rdx
    decq    %rdx                    /* count = nz-1 */
    movq    %rdx, %r9               /* save count */
    andq    $-4, %rdx
    movq    $1, %rax                /* k = 1 */
    testq   %rdx, %rdx
    jz      .Lp2_tail
    addq    $1, %rdx                /* end index for vector part */

.Lp2_loop:
    vmovupd (%r14,%rax,8), %ymm0
    vmovupd -8(%r13,%rax,8), %ymm1  /* in[k-1] */
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Lp2_loop

.Lp2_tail:
    cmpq    %rcx, %rax
    jae     .Lp2_done
.Lp2_tail_loop:
    vmovsd  (%r14,%rax,8), %xmm0
    vmovsd  -8(%r13,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax,8)
    addq    $1, %rax
    cmpq    %rcx, %rax
    jb      .Lp2_tail_loop
.Lp2_done:

    /* ===== pass 3: subtract in[k+1] for k=0..nz-2 ===== */
    movq    %rcx, %rdx
    decq    %rdx                    /* count = nz-1 */
    movq    %rdx, %r11              /* limit index (exclusive) */
    andq    $-4, %rdx
    xorq    %rax, %rax
    testq   %rdx, %rdx
    jz      .Lp3_tail

.Lp3_loop:
    vmovupd (%r14,%rax,8), %ymm0
    vmovupd 8(%r13,%rax,8), %ymm1   /* in[k+1] */
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Lp3_loop

.Lp3_tail:
    cmpq    %r11, %rax
    jae     .Lp3_done
.Lp3_tail_loop:
    vmovsd  (%r14,%rax,8), %xmm0
    vmovsd  8(%r13,%rax,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax,8)
    addq    $1, %rax
    cmpq    %r11, %rax
    jb      .Lp3_tail_loop
.Lp3_done:
    jmp     .Lrow_done

.Lp3:
    /* nz == 1 : no k-neighbours at all */
.Lrow_done:

    incq    %rbx
    cmpq    -16(%rbp), %rbx
    jb      .Lsj_loop

    incq    %r12
    cmpq    -8(%rbp), %r12
    jb      .Lsi_loop

    jmp     *%r15

    .section .rodata
    .align 8
.Lsix:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
