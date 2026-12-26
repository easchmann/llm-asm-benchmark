/* mm3.S  --  G = (A*B) * (C*D)
 *
 *  void mm3(long ni, long nj, long nk, long nl, long nm,
 *           double *E, const double *A, const double *B,
 *           double *F, const double *C, const double *D, double *G)
 *
 *  E = A*B   (ni x nj)  =  (ni x nk) * (nk x nj)
 *  F = C*D   (nj x nl)  =  (nj x nm) * (nm x nl)
 *  G = E*F   (ni x nl)  =  (ni x nj) * (nj x nl)
 *
 *  SysV AMD64:
 *      rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
 *      16(%rbp) = A, 24(%rbp) = B, 32(%rbp) = F,
 *      40(%rbp) = C, 48(%rbp) = D, 56(%rbp) = G
 *
 *  Only SSE2 / AVX / AVX2 instructions are used (no FMA, no AVX-512).
 */

    .text

/* ---------------------------------------------------------------------------
 * MMKERNEL : out = Am x Bm,  Am is m x k, Bm is k x n, out is m x n
 *
 *  entry:  %r8  = A base pointer
 *          %r9  = out base pointer
 *          %r10 = m
 *          %r11 = n
 *          %r12 = k
 *          %r14 = B base pointer
 *          %rbp = frame pointer (valid)
 *
 *  The loops are ordered  (column-panel) -> (row) -> (k)  so that the
 *  16-wide panel of B stays resident in cache while all rows of A are
 *  streamed through it.  Dot products are accumulated in registers in
 *  increasing k order (same order as the textbook i/j/k loop nest).
 *
 *  clobbers: rax, rbx, rcx, rdx, rsi, rdi, r9, r11, r13, r14, r15,
 *            ymm0-ymm8
 * ------------------------------------------------------------------------- */
    .macro MMKERNEL
    mov     %r11, %r15
    shl     $3, %r15                 /* r15 = n*8  : B/out row stride      */
    mov     %r11, %rdx               /* rdx = remaining columns            */
    mov     %r14, %r13               /* r13 = B panel pointer              */
    mov     %r12, %r14
    shl     $3, %r14                 /* r14 = k*8  : A row stride          */

/* ---------------- panels of 16 columns ---------------- */
.Lmm\@_p16:
    cmp     $16, %rdx
    jb      .Lmm\@_p8
    mov     %r10, %r11               /* row counter                        */
    mov     %r8,  %rax               /* A row pointer                      */
    mov     %r9,  %rdi               /* out pointer                        */
.Lmm\@_i16:
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    mov     %r12, %rcx
    mov     %rax, %rsi
    mov     %r13, %rbx
.Lmm\@_k16:
    vbroadcastsd (%rsi), %ymm0
    vmulpd  (%rbx), %ymm0, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    vmulpd  32(%rbx), %ymm0, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5
    vmulpd  64(%rbx), %ymm0, %ymm3
    vaddpd  %ymm3, %ymm6, %ymm6
    vmulpd  96(%rbx), %ymm0, %ymm8
    vaddpd  %ymm8, %ymm7, %ymm7
    add     %r15, %rbx
    add     $8, %rsi
    dec     %rcx
    jnz     .Lmm\@_k16
    vmovupd %ymm4, (%rdi)
    vmovupd %ymm5, 32(%rdi)
    vmovupd %ymm6, 64(%rdi)
    vmovupd %ymm7, 96(%rdi)
    add     %r14, %rax
    add     %r15, %rdi
    dec     %r11
    jnz     .Lmm\@_i16
    add     $128, %r13
    add     $128, %r9
    sub     $16, %rdx
    jmp     .Lmm\@_p16

/* ---------------- one panel of 8 columns ---------------- */
.Lmm\@_p8:
    cmp     $8, %rdx
    jb      .Lmm\@_p4
    mov     %r10, %r11
    mov     %r8,  %rax
    mov     %r9,  %rdi
.Lmm\@_i8:
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    mov     %r12, %rcx
    mov     %rax, %rsi
    mov     %r13, %rbx
.Lmm\@_k8:
    vbroadcastsd (%rsi), %ymm0
    vmulpd  (%rbx), %ymm0, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    vmulpd  32(%rbx), %ymm0, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5
    add     %r15, %rbx
    add     $8, %rsi
    dec     %rcx
    jnz     .Lmm\@_k8
    vmovupd %ymm4, (%rdi)
    vmovupd %ymm5, 32(%rdi)
    add     %r14, %rax
    add     %r15, %rdi
    dec     %r11
    jnz     .Lmm\@_i8
    add     $64, %r13
    add     $64, %r9
    sub     $8, %rdx

/* ---------------- one panel of 4 columns ---------------- */
.Lmm\@_p4:
    cmp     $4, %rdx
    jb      .Lmm\@_p1
    mov     %r10, %r11
    mov     %r8,  %rax
    mov     %r9,  %rdi
.Lmm\@_i4:
    vxorpd  %ymm4, %ymm4, %ymm4
    mov     %r12, %rcx
    mov     %rax, %rsi
    mov     %r13, %rbx
.Lmm\@_k4:
    vbroadcastsd (%rsi), %ymm0
    vmulpd  (%rbx), %ymm0, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    add     %r15, %rbx
    add     $8, %rsi
    dec     %rcx
    jnz     .Lmm\@_k4
    vmovupd %ymm4, (%rdi)
    add     %r14, %rax
    add     %r15, %rdi
    dec     %r11
    jnz     .Lmm\@_i4
    add     $32, %r13
    add     $32, %r9
    sub     $4, %rdx

/* ---------------- remaining single columns ---------------- */
.Lmm\@_p1:
    test    %rdx, %rdx
    jz      .Lmm\@_done
.Lmm\@_p1loop:
    mov     %r10, %r11
    mov     %r8,  %rax
    mov     %r9,  %rdi
.Lmm\@_i1:
    vxorpd  %xmm4, %xmm4, %xmm4
    mov     %r12, %rcx
    mov     %rax, %rsi
    mov     %r13, %rbx
.Lmm\@_k1:
    vmovsd  (%rsi), %xmm0
    vmulsd  (%rbx), %xmm0, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    add     %r15, %rbx
    add     $8, %rsi
    dec     %rcx
    jnz     .Lmm\@_k1
    vmovsd  %xmm4, (%rdi)
    add     %r14, %rax
    add     %r15, %rdi
    dec     %r11
    jnz     .Lmm\@_i1
    add     $8, %r13
    add     $8, %r9
    dec     %rdx
    jnz     .Lmm\@_p1loop
.Lmm\@_done:
    .endm

/* ------------------------------------------------------------------------- */

    .globl  mm3
    .type   mm3, @function
    .align  16
mm3:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $72, %rsp

    /* stash the scalar arguments and E (registers get recycled) */
    mov     %rdi, -48(%rbp)          /* ni */
    mov     %rsi, -56(%rbp)          /* nj */
    mov     %rdx, -64(%rbp)          /* nk */
    mov     %rcx, -72(%rbp)          /* nl */
    mov     %r8,  -80(%rbp)          /* nm */
    mov     %r9,  -88(%rbp)          /* E  */

    /* ---- E = A * B : (ni x nk) * (nk x nj) ---- */
    mov     -48(%rbp), %r10          /* m = ni */
    mov     -56(%rbp), %r11          /* n = nj */
    mov     -64(%rbp), %r12          /* k = nk */
    mov     16(%rbp),  %r8           /* A */
    mov     24(%rbp),  %r14          /* B */
    mov     -88(%rbp), %r9           /* E */
    MMKERNEL

    /* ---- F = C * D : (nj x nm) * (nm x nl) ---- */
    mov     -56(%rbp), %r10          /* m = nj */
    mov     -72(%rbp), %r11          /* n = nl */
    mov     -80(%rbp), %r12          /* k = nm */
    mov     40(%rbp),  %r8           /* C */
    mov     48(%rbp),  %r14          /* D */
    mov     32(%rbp),  %r9           /* F */
    MMKERNEL

    /* ---- G = E * F : (ni x nj) * (nj x nl) ---- */
    mov     -48(%rbp), %r10          /* m = ni */
    mov     -72(%rbp), %r11          /* n = nl */
    mov     -56(%rbp), %r12          /* k = nj */
    mov     -88(%rbp), %r8           /* E */
    mov     32(%rbp),  %r14          /* F */
    mov     56(%rbp),  %r9           /* G */
    MMKERNEL

    vzeroupper
    add     $72, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
