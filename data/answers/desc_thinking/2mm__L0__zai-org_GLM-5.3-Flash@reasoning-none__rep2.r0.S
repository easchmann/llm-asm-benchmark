/*
 * mm2(long ni, long nj, long nk, long nl,
 *     double alpha, double beta,
 *     double *tmp, const double *A, const double *B,
 *     const double *C, double *D)
 *
 *     tmp[i][j] = sum_k (alpha * A[i][k]) * B[k][j]
 *     D[i][j]   = D[i][j] * beta + sum_k tmp[i][k] * C[k][j]
 *
 * Row-major: A(ni x nk), B(nk x nj), C(nj x nl), D(ni x nl, in/out),
 * tmp(ni x nj, scratch).
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * Leaf function (no calls).  Uses SSE2/AVX only (VEX encodings, no AVX-512,
 * no FMA => the FP operations per element happen in exactly the same order
 * as in the reference C loops).
 *
 * Strategy (bit-identical to the C reference, vectorized 4 doubles/lane):
 *   Phase 1: for each i: zero tmp row, then for each k add
 *            (alpha*A[i][k]) * B[k][:] into the tmp row (vector over j).
 *   Phase 2: for each i: scale D row by beta, then for each k add
 *            tmp[i][k] * C[k][:] into the D row (vector over j).
 */
        .text
        .globl  mm2
        .type   mm2,@function
        .p2align 4
mm2:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* At entry      : 0=ret, 8=B, 16=C, 24=D (stack args)
         * After 6 pushes: 48=ret, 56=B, 64=C, 72=D
         * GP args: %rdi=ni %rsi=nj %rdx=nk %rcx=nl %r8=tmp %r9=A
         * FP args: %xmm0=alpha %xmm1=beta
         */
        mov     %rdi, %r15              /* ni */
        mov     %rsi, %rbx              /* nj */
        mov     %rdx, %rbp              /* nk */
        mov     %rcx, %r10              /* nl (needed in phase 2) */
        mov     %r8,  %r14              /* tmp base */
        mov     56(%rsp), %r13          /* B base */

        /* ymm0 = alpha in all 4 lanes, ymm5 = +0.0 */
        vmovddup   %xmm0, %xmm0
        vperm2f128 $0, %ymm0, %ymm0, %ymm0
        vxorpd     %ymm5, %ymm5, %ymm5

/* ==================== Phase 1: tmp = alpha * A * B ==================== */
/*  r8=i counter  r9=A row  rsi=tmp row  rdi=k counter  rax=&A[i][k]
 *  r11=B row     r11 freed as scratch inside k loop, rcx=j index,
 *  rdx=scratch   rbx=nj   rbp=nk                                        */
        mov     %r15, %r8
        test    %r8, %r8
        jz      .Lphase2
        mov     %r14, %rsi              /* tmp row 0 (r9 already = A row 0) */
.Li1:
        /* zero the tmp row */
        xor     %ecx, %ecx
.Lz1v:
        lea     4(%rcx), %rdx
        cmp     %rbx, %rdx
        ja      .Lz1s
        vmovupd %ymm5, (%rsi,%rcx,8)
        add     $4, %rcx
        jmp     .Lz1v
.Lz1s:
        cmp     %rbx, %rcx
        jae     .Lk1a
        vmovsd  %xmm5, (%rsi,%rcx,8)
        inc     %rcx
        jmp     .Lz1s

.Lk1a:
        mov     %rbp, %rdi              /* k = nk */
        test    %rdi, %rdi
        jz      .Li1b
        mov     %r9,  %rax              /* rax = &A[i][0] */
        mov     %r13, %r11              /* r11 = B row 0 */
.Lk1:
        /* ymm2 = t = alpha * A[i][k], broadcast to all lanes */
        vmovddup    (%rax), %xmm2
        vperm2f128  $0, %ymm2, %ymm2, %ymm2
        vmulpd      %ymm0, %ymm2, %ymm2
        xor     %ecx, %ecx
.La1v:
        lea     4(%rcx), %rdx
        cmp     %rbx, %rdx
        ja      .La1s
        vmovupd (%r11,%rcx,8), %ymm3        /* B[k][j..j+3] */
        vmulpd  %ymm2, %ymm3, %ymm3         /* t * B */
        vmovupd (%rsi,%rcx,8), %ymm4        /* tmp[i][j..j+3] */
        vaddpd  %ymm3, %ymm4, %ymm4         /* tmp += t * B */
        vmovupd %ymm4, (%rsi,%rcx,8)
        add     $4, %rcx
        jmp     .La1v
.La1s:
        cmp     %rbx, %rcx
        jae     .Lk1b
        vmovsd  (%r11,%rcx,8), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3         /* t * B[k][j] */
        vmovsd  (%rsi,%rcx,8), %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4         /* tmp += t * B */
        vmovsd  %xmm4, (%rsi,%rcx,8)
        inc     %rcx
        jmp     .La1s
.Lk1b:
        add     $8, %rax                    /* next A element */
        lea     (%r11,%rbx,8), %r11         /* next B row */
        dec     %rdi
        jnz     .Lk1
.Li1b:
        lea     (%r9,%rbp,8), %r9           /* next A row */
        lea     (%rsi,%rbx,8), %rsi         /* next tmp row */
        dec     %r8
        jnz     .Li1

/* ============ Phase 2: D = D*beta + tmp * C  (D in place) ============ */
/*  r8=i counter  r13=D row  r14=tmp row  rdi=k counter  rax=&tmp[i][k]
 *  rsi=C row     r11=C row copy   rcx=j index   rdx=scratch
 *  rbx=nj        rbp=nl           r12=C                          */
.Lphase2:
        mov     %r10, %rbp              /* nl */
        mov     64(%rsp), %r12          /* C */
        mov     72(%rsp), %r13          /* D (row 0) */
        /* ymm0 = beta in all 4 lanes */
        vmovddup   %xmm1, %xmm1
        vperm2f128 $0, %ymm1, %ymm1, %ymm0

        mov     %r15, %r8
        test    %r8, %r8
        jz      .Ldone
.Li2:
        /* D[i][:] *= beta */
        xor     %ecx, %ecx
.Lb2v:
        lea     4(%rcx), %rdx
        cmp     %rbp, %rdx
        ja      .Lb2s
        vmovupd (%r13,%rcx,8), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2         /* D * beta */
        vmovupd %ymm2, (%r13,%rcx,8)
        add     $4, %rcx
        jmp     .Lb2v
.Lb2s:
        cmp     %rbp, %rcx
        jae     .Lk2a
        vmovsd  (%r13,%rcx,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2         /* D * beta (scalar) */
        vmovsd  %xmm2, (%r13,%rcx,8)
        inc     %rcx
        jmp     .Lb2s

.Lk2a:
        mov     %rbx, %rdi              /* k = nj */
        test    %rdi, %rdi
        jz      .Li2b
        mov     %r14, %rax              /* rax = &tmp[i][0] */
        mov     %r12, %rsi              /* rsi = C row 0 */
.Lk2:
        /* ymm2 = t = tmp[i][k], broadcast to all lanes */
        vmovddup    (%rax), %xmm2
        vperm2f128  $0, %ymm2, %ymm2, %ymm2
        mov     %rsi, %r11              /* r11 = current C row */
        xor     %ecx, %ecx
.La2v:
        lea     4(%rcx), %rdx
        cmp     %rbp, %rdx
        ja      .La2s
        vmovupd (%r13,%rcx,8), %ymm3        /* D[i][j..j+3] */
        vmovupd (%r11,%rcx,8), %ymm4        /* C[k][j..j+3] */
        vmulpd  %ymm2, %ymm4, %ymm4         /* t * C */
        vaddpd  %ymm4, %ymm3, %ymm3         /* D += t * C */
        vmovupd %ymm3, (%r13,%rcx,8)
        add     $4, %rcx
        jmp     .La2v
.La2s:
        cmp     %rbp, %rcx
        jae     .Lk2b
        vmovsd  (%r13,%rcx,8), %xmm3
        vmovsd  (%r11,%rcx,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4         /* t * C[k][j] */
        vaddsd  %xmm4, %xmm3, %xmm3         /* D += t * C */
        vmovsd  %xmm3, (%r13,%rcx,8)
        inc     %rcx
        jmp     .La2s
.Lk2b:
        add     $8, %rax                /* next tmp element */
        lea     (%rsi,%rbp,8), %rsi     /* next C row */
        dec     %rdi
        jnz     .Lk2
.Li2b:
        lea     (%r13,%rbp,8), %r13     /* next D row */
        lea     (%r14,%rbx,8), %r14     /* next tmp row */
        dec     %r8
        jnz     .Li2

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
