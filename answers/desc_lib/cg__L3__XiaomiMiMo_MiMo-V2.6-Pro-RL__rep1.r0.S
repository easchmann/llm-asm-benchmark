    .text

/* ----------------------------------------------------------------- */
/*  rowsub:      dst[i] -= src[i],  i = 0 .. count-1                  */
/*    in :  %rax = dst, %rdx = src, %r8 = count (may be 0)            */
/*    clobbers: %rax, %rdx, %r10, %ymm0/%ymm1                         */
/* ----------------------------------------------------------------- */
.macro rowsub
    movq    %r8, %r10
    shrq    $2, %r10
    testq   %r10, %r10
    jz      .Lrs_tl\@
.Lrs_v\@:
    vmovupd (%rax), %ymm0
    vmovupd (%rdx), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    addq    $32, %rdx
    decq    %r10
    jnz     .Lrs_v\@
.Lrs_tl\@:
    movq    %r8, %r10
    andq    $3, %r10
    testq   %r10, %r10
    jz      .Lrs_d\@
.Lrs_s\@:
    vmovsd  (%rax), %xmm0
    vmovsd  (%rdx), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    addq    $8, %rdx
    decq    %r10
    jnz     .Lrs_s\@
.Lrs_d\@:
.endm

/* ----------------------------------------------------------------- */
/*  matvec :  dst = A * src   (7 point Laplacian, zero at borders)    */
/*    in :  %rsi = src base,  %rdi = dst base                         */
/*    needs: %rbx=nx, %rbp=ny, %r12=nz, %r13=N                        */
/*    uses uses 32/40(%rsp); clobbers rax,rcx,rdx,r8-r11, ymm0..5     */
/* ----------------------------------------------------------------- */
.macro matvec
    movq    %rsi, 32(%rsp)
    movq    %rdi, 40(%rsp)

    /* ---- pass 1 : dst[i] = 6*src[i] ---- */
    vbroadcastsd .LC6(%rip), %ymm5
    movq    %r13, %r8
    movq    %r8, %r10
    shrq    $2, %r10
    testq   %r10, %r10
    jz      .Lmv_tl\@
.Lmv_v\@:
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %r10
    jnz     .Lmv_v\@
.Lmv_tl\@:
    andq    $3, %r8
    testq   %r8, %r8
    jz      .Lmv_td\@
.Lmv_s\@:
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r8
    jnz     .Lmv_s\@
.Lmv_td\@:

    /* ---- pass 2 : neighbours along k ---- */
    movq    32(%rsp), %rsi
    movq    40(%rsp), %rdi
    movq    %rbx, %r11
    imulq   %rbp, %r11                  /* rows = nx*ny */
    testq   %r11, %r11
    jz      .Lmv_p2d\@
.Lmv_p2\@:
    leaq    -1(%r12), %r8
    testq   %r8, %r8
    jz      .Lmv_p2n\@
    movq    %rdi, %rax
    leaq    8(%rsi), %rdx
    rowsub
    leaq    8(%rdi), %rax
    movq    %rsi, %rdx
    leaq    -1(%r12), %r8
    rowsub
.Lmv_p2n\@:
    leaq    (%rsi,%r12,8), %rsi
    leaq    (%rdi,%r12,8), %rdi
    decq    %r11
    jnz     .Lmv_p2\@
.Lmv_p2d\@:

    /* ---- pass 3 : neighbours along j (pairs of rows in a slab) ---- */
    movq    32(%rsp), %rsi
    movq    40(%rsp), %rdi
    movq    %rbx, %rcx                  /* nx slabs */
    testq   %rcx, %rcx
    jz      .Lmv_p3d\@
.Lmv_sl\@:
    movq    %rbp, %r11
    decq    %r11                        /* ny-1 pairs */
    testq   %r11, %r11
    jz      .Lmv_slx\@
.Lmv_p3\@:
    movq    %r12, %r8
    movq    %rdi, %rax
    leaq    (%rsi,%r12,8), %rdx
    rowsub
    leaq    (%rdi,%r12,8), %rax
    movq    %rsi, %rdx
    movq    %r12, %r8
    rowsub
    leaq    (%rsi,%r12,8), %rsi
    leaq    (%rdi,%r12,8), %rdi
    decq    %r11
    jnz     .Lmv_p3\@
.Lmv_slx\@:
    leaq    (%rsi,%r12,8), %rsi
    leaq    (%rdi,%r12,8), %rdi
    decq    %rcx
    jnz     .Lmv_sl\@
.Lmv_p3d\@:

    /* ---- pass 4 : neighbours along i (pairs of rows, ny*nz apart) ---- */
    movq    %rbp, %r9
    imulq   %r12, %r9
    shlq    $3, %r9                     /* 8*ny*nz */
    movq    %rbx, %r11
    decq    %r11
    imulq   %rbp, %r11                  /* (nx-1)*ny rows */
    testq   %r11, %r11
    jle     .Lmv_p4d\@
    movq    32(%rsp), %rsi
    movq    40(%rsp), %rdi
.Lmv_p4\@:
    movq    %r12, %r8
    movq    %rdi, %rax
    leaq    (%rsi,%r9), %rdx
    rowsub
    leaq    (%rdi,%r9), %rax
    movq    %rsi, %rdx
    movq    %r12, %r8
    rowsub
    leaq    (%rsi,%r12,8), %rsi
    leaq    (%rdi,%r12,8), %rdi
    decq    %r11
    jnz     .Lmv_p4\@
.Lmv_p4d\@:
.endm

/* ----------------------------------------------------------------- */
/*  dots : sum_i a[i]*b[i]                                            */
/*    in : %rsi = a, %rdi = b, %r13 = N    out : %xmm0                 */
/* ----------------------------------------------------------------- */
.macro dots
    vpxor   %ymm0, %ymm0, %ymm0
    movq    %r13, %rax
    movq    %rax, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      .Ldot_tl\@
.Ldot_v\@:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jnz     .Ldot_v\@
.Ldot_tl\@:
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Ldot_rd\@
.Ldot_s\@:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .Ldot_s\@
.Ldot_rd\@:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
.endm

/* ================================================================= */
    .p2align 4
    .globl   cg
    .type    cg, @function
cg:
    movq    8(%rsp), %r11              /* work (7th argument) */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $56, %rsp

    movq    %rdi, %rbx                 /* nx */
    movq    %rsi, %rbp                 /* ny */
    movq    %rdx, %r12                 /* nz */
    movq    %rcx, %r15                 /* iters */
    movq    %r9,  %r14                 /* x */
    movq    %r8,  0(%rsp)              /* b */
    movq    %r11, 8(%rsp)              /* rbuf  = work */

    movq    %rbx, %rax
    imulq   %rbp, %rax
    imulq   %r12, %rax                 /* N */
    movq    %rax, %r13
    leaq    (,%rax,8), %rdx            /* 8*N */
    addq    %rdx, %r11
    movq    %r11, 16(%rsp)             /* pbuf  = work + N */
    addq    %rdx, %r11
    movq    %r11, 24(%rsp)             /* apbuf = work + 2*N */

    /* r = b - A x ,  p = r */
    movq    %r14, %rsi
    movq    24(%rsp), %rdi
    matvec

    movq    0(%rsp), %rax              /* b */
    movq    24(%rsp), %rdx             /* A x */
    movq    8(%rsp), %rcx              /* r */
    movq    16(%rsp), %rsi             /* p */
    movq    %r13, %r8
    movq    %r8, %r10
    shrq    $2, %r10
    testq   %r10, %r10
    jz      .Lin tl\@
.Lin_v\@:
    vmovupd (%rax), %ymm0
    vmovupd (%rdx), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    vmovupd %ymm0, (%rsi)
    addq    $32, %rax
    addq    $32, %rdx
    addq    $32, %rcx
    addq    $32, %rsi
    decq    %r10
    jnz     .Lin_v\@
.Lin tl\@:
    andq    $3, %r8
    testq   %r8, %r8
    jz      .Lin_d\@
.Lin_s\@:
    vmovsd  (%rax), %xmm0
    vmovsd  (%rdx), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rax
    addq    $8, %rdx
    addq    $8, %rcx
    addq    $8, %rsi
    decq    %r8
    jnz     .Lin_s\@
.Lin_d\@:

    /* rr = r.r */
    movq    8(%rsp), %rsi
    movq    %rsi, %rdi
    dots
    vmovsd  %xmm0, %xmm15              /* rr */

.Lloop:
    testq   %r15, %r15
    jle     .Ldone

    /* Ap = A p */
    movq    16(%rsp), %rsi
    movq    24(%rsp), %rdi
    matvec

    /* pAp = p . Ap */
    movq    16(%rsp), %rsi
    movq    24(%rsp), %rdi
    dots

    /* alpha = rr / pAp */
    vmovsd  %xmm15, %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 48(%rsp)
    vbroadcastsd 48(%rsp), %ymm8

    /* x += alpha p ,  r -= alpha Ap */
    movq    16(%rsp), %rax             /* p */
    movq    %r14, %rcx                 /* x */
    movq    24(%rsp), %rdx             /* Ap */
    movq    8(%rsp), %rsi              /* r */
    movq    %r13, %r8
    movq    %r8, %r10
    shrq    $2, %r10
    testq   %r10, %r10
    jz      .Lupd_tl\@
.Lupd_v\@:
    vmovupd (%rax), %ymm0
    vmovupd (%rcx), %ymm1
    vmovupd (%rdx), %ymm2
    vmovupd (%rsi), %ymm3
    vmulpd  %ymm8, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx)
    vmulpd  %ymm8, %ymm2, %ymm2
    vsubpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)
    addq    $32, %rax
    addq    $32, %rcx
    addq    $32, %rdx
    addq    $32, %rsi
    decq    %r10
    jnz     .Lupd_v\@
.Lupd_tl\@:
    movq    %r8, %r10
    andq    $3, %r10
    testq   %r10, %r10
    jz      .Lupd_d\@
.Lupd_s\@:
    vmovsd  (%rax), %xmm0
    vmovsd  (%rcx), %xmm1
    vmovsd  (%rdx), %xmm2
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm8, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx)
    vmulsd  %xmm8, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi)
    addq    $8, %rax
    addq    $8, %rcx
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %r10
    jnz     .Lupd_s\@
.Lupd_d\@:

    /* rr_new = r.r */
    movq    8(%rsp), %rsi
    movq    %rsi, %rdi
    dots
    vmovsd  %xmm0, %xmm12              /* rr_new */
    vmovsd  %xmm15, %xmm1              /* rr_old */
    vdivsd  %xmm1, %xmm12, %xmm2       /* beta = rr_new / rr_old */
    vmovsd  %xmm2, 48(%rsp)
    vbroadcastsd 48(%rsp), %ymm9

    /* p = r + beta p */
    movq    8(%rsp), %rax              /* r */
    movq    16(%rsp), %rcx             /* p */
    movq    %r13, %r8
    movq    %r8, %r10
    shrq    $2, %r10
    testq   %r10, %r10
    jz      .Lpu_tl\@
.Lpu_v\@:
    vmovupd (%rax), %ymm0
    vmovupd (%rcx), %ymm1
    vmulpd  %ymm9, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    addq    $32, %rax
    addq    $32, %rcx
    decq    %r10
    jnz     .Lpu_v\@
.Lpu_tl\@:
    movq    %r8, %r10
    andq    $3, %r10
    testq   %r10, %r10
    jz      .Lpu_d\@
.Lpu_s\@:
    vmovsd  (%rax), %xmm0
    vmovsd  (%rcx), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r10
    jnz     .Lpu_s\@
.Lpu_d\@:

    vmovsd  %xmm12, %xmm15             /* rr = rr_new */
    decq    %r15
    jmp     .Lloop

.Ldone:
    vmovsd  %xmm15, %xmm0
    vzeroupper
    addq    $56, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size cg, .-cg

    .section .rodata
    .p2align 3
.LC6:
    .double 6.0
