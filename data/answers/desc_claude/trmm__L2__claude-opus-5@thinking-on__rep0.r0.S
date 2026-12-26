/* B = alpha * A^T * B, A unit lower triangular (m x m), B is m x n row-major.
   void trmm(long m, long n, double alpha, const double *A, double *B)
   rdi=m  rsi=n  xmm0=alpha  rdx=A  rcx=B                                  */

    .text
    .globl  trmm
    .type   trmm, @function

/* ---------------------------------------------------------------------- */
/* row(rax) += bcast(ymm14) * row(r14) , r9 elements.  clobbers rax,r14,rbp */
.macro AXPYW
    mov     %r9, %rbp
    sub     $4, %rbp
    js      2f
1:
    vmovupd (%r14), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0
    vaddpd  (%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    add     $32, %r14
    add     $32, %rax
    sub     $4, %rbp
    jns     1b
2:
    add     $4, %rbp
    jz      4f
3:
    vmovsd  (%r14), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  (%rax), %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    add     $8, %r14
    add     $8, %rax
    dec     %rbp
    jnz     3b
4:
.endm

/* row(rax) *= alpha(ymm15) , r9 elements.  clobbers rax,rbp */
.macro SCALEROW
    mov     %r9, %rbp
    sub     $4, %rbp
    js      2f
1:
    vmovupd (%rax), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    add     $32, %rax
    sub     $4, %rbp
    jns     1b
2:
    add     $4, %rbp
    jz      4f
3:
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    add     $8, %rax
    dec     %rbp
    jnz     3b
4:
.endm

/* ---------------------------------------------------------------------- */
trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp
/*  (%rsp) = &B[i0][jb]   8(%rsp) = &A[(i0+4)*m+i0]   16(%rsp) = kcount   */

    test    %rdi, %rdi
    jle     .Lexit
    test    %rsi, %rsi
    jle     .Lexit

    vbroadcastsd %xmm0, %ymm15          /* alpha                          */
    mov     %rsi, %rbx
    shl     $3, %rbx                    /* rbx = n*8  (B row stride)      */
    mov     %rdi, %r10
    shl     $3, %r10                    /* r10 = m*8  (A row stride)      */
    lea     (%rbx,%rbx,2), %r12         /* r12 = 3*rowstride              */
    xor     %r8, %r8                    /* jb = 0                         */

/* ======================= column panel loop ============================ */
.Lpanel:
    mov     %rsi, %r9
    sub     %r8, %r9
    cmp     $32, %r9
    jle     .Lpw
    mov     $32, %r9                    /* r9 = panel width w             */
.Lpw:
    xor     %r11, %r11                  /* i0 = 0                         */

/* ------------------ blocks of 4 output rows --------------------------- */
.Lblk:
    lea     4(%r11), %rax
    cmp     %rdi, %rax
    jg      .Lblkdone

    mov     %r11, %rax
    imul    %rbx, %rax
    lea     (%rcx,%r8,8), %rbp
    add     %rbp, %rax
    mov     %rax, (%rsp)                /* &B[i0][jb]                     */
    lea     4(%r11), %rax
    imul    %r10, %rax
    add     %rdx, %rax
    lea     (%rax,%r11,8), %rax
    mov     %rax, 8(%rsp)               /* &A[(i0+4)*m + i0]              */
    mov     %rdi, %rax
    sub     %r11, %rax
    sub     $4, %rax
    mov     %rax, 16(%rsp)              /* kcount = m-i0-4                */

/* in-block triangle: r = 0..2 , kk = r+1..3 (ascending r keeps sources
   unmodified; results stay unscaled and are picked up below)             */
    xor     %r13, %r13
.Ltri_r:
    cmp     $3, %r13
    jge     .Ltri_end
    lea     1(%r13), %r15
.Ltri_k:
    cmp     $4, %r15
    jge     .Ltri_rnext
    mov     %r15, %rax
    add     %r11, %rax
    imul    %r10, %rax
    add     %rdx, %rax                  /* &A[(i0+kk)*m]                  */
    mov     %r13, %rbp
    add     %r11, %rbp                  /* i0+r                           */
    vbroadcastsd (%rax,%rbp,8), %ymm14
    mov     %r13, %rax
    imul    %rbx, %rax
    add     (%rsp), %rax                /* dst row i0+r                   */
    mov     %r15, %r14
    imul    %rbx, %r14
    add     (%rsp), %r14                /* src row i0+kk                  */
    AXPYW
    inc     %r15
    jmp     .Ltri_k
.Ltri_rnext:
    inc     %r13
    jmp     .Ltri_r
.Ltri_end:

    mov     (%rsp), %rax                /* current chunk ptr (row i0)     */
    mov     %r9, %rbp                   /* columns left in panel          */

/* ---- 8 column chunk -------------------------------------------------- */
.Lc8:
    cmp     $8, %rbp
    jl      .Lc4
    mov     8(%rsp), %r14
    mov     16(%rsp), %r15
    lea     (%rax,%rbx,4), %r13
    vmovupd (%rax), %ymm0
    vmovupd 32(%rax), %ymm1
    vmovupd (%rax,%rbx,1), %ymm2
    vmovupd 32(%rax,%rbx,1), %ymm3
    vmovupd (%rax,%rbx,2), %ymm4
    vmovupd 32(%rax,%rbx,2), %ymm5
    vmovupd (%rax,%r12,1), %ymm6
    vmovupd 32(%rax,%r12,1), %ymm7
    test    %r15, %r15
    jle     .L8_sc
.L8_k:
    vmovupd (%r13), %ymm8
    vmovupd 32(%r13), %ymm9
    vbroadcastsd (%r14), %ymm10
    vbroadcastsd 8(%r14), %ymm11
    vbroadcastsd 16(%r14), %ymm12
    vbroadcastsd 24(%r14), %ymm13
    vmulpd  %ymm8, %ymm10, %ymm14
    vaddpd  %ymm14, %ymm0, %ymm0
    vmulpd  %ymm9, %ymm10, %ymm14
    vaddpd  %ymm14, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm11, %ymm14
    vaddpd  %ymm14, %ymm2, %ymm2
    vmulpd  %ymm9, %ymm11, %ymm14
    vaddpd  %ymm14, %ymm3, %ymm3
    vmulpd  %ymm8, %ymm12, %ymm14
    vaddpd  %ymm14, %ymm4, %ymm4
    vmulpd  %ymm9, %ymm12, %ymm14
    vaddpd  %ymm14, %ymm5, %ymm5
    vmulpd  %ymm8, %ymm13, %ymm14
    vaddpd  %ymm14, %ymm6, %ymm6
    vmulpd  %ymm9, %ymm13, %ymm14
    vaddpd  %ymm14, %ymm7, %ymm7
    add     %rbx, %r13
    add     %r10, %r14
    dec     %r15
    jnz     .L8_k
.L8_sc:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm5, %ymm5
    vmulpd  %ymm15, %ymm6, %ymm6
    vmulpd  %ymm15, %ymm7, %ymm7
    vmovupd %ymm0, (%rax)
    vmovupd %ymm1, 32(%rax)
    vmovupd %ymm2, (%rax,%rbx,1)
    vmovupd %ymm3, 32(%rax,%rbx,1)
    vmovupd %ymm4, (%rax,%rbx,2)
    vmovupd %ymm5, 32(%rax,%rbx,2)
    vmovupd %ymm6, (%rax,%r12,1)
    vmovupd %ymm7, 32(%rax,%r12,1)
    add     $64, %rax
    sub     $8, %rbp
    jmp     .Lc8

/* ---- 4 column chunk -------------------------------------------------- */
.Lc4:
    cmp     $4, %rbp
    jl      .Lc1
    mov     8(%rsp), %r14
    mov     16(%rsp), %r15
    lea     (%rax,%rbx,4), %r13
    vmovupd (%rax), %ymm0
    vmovupd (%rax,%rbx,1), %ymm1
    vmovupd (%rax,%rbx,2), %ymm2
    vmovupd (%rax,%r12,1), %ymm3
    test    %r15, %r15
    jle     .L4_sc
.L4_k:
    vmovupd (%r13), %ymm8
    vbroadcastsd (%r14), %ymm10
    vbroadcastsd 8(%r14), %ymm11
    vbroadcastsd 16(%r14), %ymm12
    vbroadcastsd 24(%r14), %ymm13
    vmulpd  %ymm8, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm0, %ymm0
    vmulpd  %ymm8, %ymm11, %ymm11
    vaddpd  %ymm11, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm12, %ymm12
    vaddpd  %ymm12, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm3, %ymm3
    add     %rbx, %r13
    add     %r10, %r14
    dec     %r15
    jnz     .L4_k
.L4_sc:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm0, (%rax)
    vmovupd %ymm1, (%rax,%rbx,1)
    vmovupd %ymm2, (%rax,%rbx,2)
    vmovupd %ymm3, (%rax,%r12,1)
    add     $32, %rax
    sub     $4, %rbp

/* ---- single columns -------------------------------------------------- */
.Lc1:
    test    %rbp, %rbp
    jz      .Lblknext
.Lc1loop:
    mov     8(%rsp), %r14
    mov     16(%rsp), %r15
    lea     (%rax,%rbx,4), %r13
    vmovsd  (%rax), %xmm0
    vmovsd  (%rax,%rbx,1), %xmm1
    vmovsd  (%rax,%rbx,2), %xmm2
    vmovsd  (%rax,%r12,1), %xmm3
    test    %r15, %r15
    jle     .L1_sc
.L1_k:
    vmovsd  (%r13), %xmm8
    vmovsd  (%r14), %xmm10
    vmulsd  %xmm8, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm0, %xmm0
    vmovsd  8(%r14), %xmm11
    vmulsd  %xmm8, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm1, %xmm1
    vmovsd  16(%r14), %xmm12
    vmulsd  %xmm8, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm2, %xmm2
    vmovsd  24(%r14), %xmm13
    vmulsd  %xmm8, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm3, %xmm3
    add     %rbx, %r13
    add     %r10, %r14
    dec     %r15
    jnz     .L1_k
.L1_sc:
    vmulsd  %xmm15, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm3, %xmm3
    vmovsd  %xmm0, (%rax)
    vmovsd  %xmm1, (%rax,%rbx,1)
    vmovsd  %xmm2, (%rax,%rbx,2)
    vmovsd  %xmm3, (%rax,%r12,1)
    add     $8, %rax
    dec     %rbp
    jnz     .Lc1loop

.Lblknext:
    add     $4, %r11
    jmp     .Lblk
.Lblkdone:

/* ------------------ leftover rows (m mod 4) --------------------------- */
.Lrem:
    cmp     %rdi, %r11
    jge     .Lremdone
    lea     (%rcx,%r8,8), %r13          /* panel base                     */
    mov     %r11, %rax
    imul    %rbx, %rax
    add     %r13, %rax
    mov     %rax, (%rsp)                /* &B[i][jb]                      */
    lea     1(%r11), %r15               /* k = i+1                        */
.Lrem_k:
    cmp     %rdi, %r15
    jge     .Lrem_kd
    mov     %r15, %rax
    imul    %r10, %rax
    add     %rdx, %rax
    vbroadcastsd (%rax,%r11,8), %ymm14  /* A[k*m+i]                       */
    mov     %r15, %r14
    imul    %rbx, %r14
    add     %r13, %r14                  /* &B[k][jb]                      */
    mov     (%rsp), %rax
    AXPYW
    inc     %r15
    jmp     .Lrem_k
.Lrem_kd:
    mov     (%rsp), %rax
    SCALEROW
    inc     %r11
    jmp     .Lrem

.Lremdone:
    add     $32, %r8
    cmp     %rsi, %r8
    jl      .Lpanel

.Lexit:
    vzeroupper
    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
