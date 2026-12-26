/*  mm3.S — G = (A*B) * (C*D) using E and F as intermediate/scratch matrices.

    E (ni x nj) = A (ni x nk) * B (nk x nj)
    F (nj x nl) = C (nj x nm) * D (nm x nl)
    G (ni x nl) = E (ni x nj) * F (nj x nl)

    GNU assembler, AT&T syntax, System V x86-64 Linux.
    Instruction set: SSE2/AVX only (no AVX-512, no FMA needed).

    The matrix multiplication is implemented once as a macro (MATMUL)
    operating on fixed registers:

      r10 = M (rows of A / O), r12 = N (cols of B / O), r15 = K
      r8  = A base pointer  (advanced by the macro)
      r9  = B base pointer  (kept constant)
      rdi = O base pointer  (advanced by the macro)

    It processes blocks of 4 output rows; for each row block it walks
    the output row in chunks of 8 doubles, keeping 8 ymm accumulators
    live across the whole k dimension, so every element of B is read
    once per 4-row block.  Remaining 1..3 rows are handled one row at
    a time (2 ymm accumulators).  Column tails are done scalarly.
*/

    .text
    .globl mm3
    .type  mm3, @function

/*  TROW — scalar inner loop for one output row's tail columns.
    Expects: r11 = A row pointer, rdi = O row pointer, rax = first
    tail column, r9 = B, rdx = N*8, rcx = K*8, r12 = N, r15 = K.
    Clobbers rax, rbx, r13, xmm0..xmm3; advances r11 and rdi by one row. */
.macro TROW
.Ltr_j\@:
    cmp    %r12, %rax
    jae    .Ltr_d\@
    vpxor  %xmm0, %xmm0, %xmm0        /* acc = 0 */
    mov    %r9, %rbx                  /* B row 0 */
    xor    %r13, %r13                 /* k = 0 */
.Ltr_k\@:
    vmovsd (%r11,%r13,8), %xmm1       /* A[i][k] */
    vmovsd (%rbx,%rax,8), %xmm2       /* B[k][j] */
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    add    %rdx, %rbx                 /* next B row */
    add    $1, %r13
    cmp    %r15, %r13
    jb     .Ltr_k\@
    vmovsd %xmm0, (%rdi,%rax,8)
    add    $1, %rax
    jmp    .Ltr_j\@
.Ltr_d\@:
    add    %rcx, %r11                 /* next A row */
    add    %rdx, %rdi                 /* next O row */
.endm

/*  MATMUL — O = A * B, all row-major.
    Entry: r10 = M, r12 = N, r15 = K, r8 = A, r9 = B, rdi = O.
    Exit : r10 = 0, r8/rdi advanced past the matrices.
           r9, r12, r15 preserved. rsi untouched (caller keeps nj there). */
.macro MATMUL
    mov    %r15, %rcx
    shl    $3, %rcx                   /* rcx = K*8  (A row stride)   */
    mov    %r12, %rdx
    shl    $3, %rdx                   /* rdx = N*8  (B/O row stride) */

.Lmm_row\@:
    cmp    $4, %r10
    jb     .Lmm_rest\@                /* fewer than 4 rows left */

    /* ---------------- full block of 4 rows ---------------- */
    xor    %r14, %r14                 /* r14 = first column of chunk */
.Lmm_jb4\@:
    lea    8(%r14), %rax
    cmp    %r12, %rax
    ja     .Lmm_vend4\@               /* chunk of 8 doesn't fit */
    xor    %r13, %r13                 /* k = 0 */
    mov    %r9, %rbx                  /* B row 0 */
    vpxor  %ymm0, %ymm0, %ymm0        /* 8 accumulators (4 rows x 2 chunks) */
    vpxor  %ymm1, %ymm1, %ymm1
    vpxor  %ymm2, %ymm2, %ymm2
    vpxor  %ymm3, %ymm3, %ymm3
    vpxor  %ymm4, %ymm4, %ymm4
    vpxor  %ymm5, %ymm5, %ymm5
    vpxor  %ymm6, %ymm6, %ymm6
    vpxor  %ymm7, %ymm7, %ymm7
.Lmm_k4\@:
    lea    (%r8,%r13,8), %r11         /* &A[i0+0][k] */
    vmovddup (%r11), %ymm8
    lea    (%r11,%rcx), %rbp
    vmovddup (%rbp), %ymm9
    lea    (%rbp,%rcx), %rbp
    vmovddup (%rbp), %ymm10
    lea    (%rbp,%rcx), %rbp
    vmovddup (%rbp), %ymm11
    vmovupd (%rbx,%r14,8), %ymm12    /* B[k][jb .. jb+3] */
    vmovupd 32(%rbx,%r14,8), %ymm13  /* B[k][jb+4 .. jb+7] */
    vmulpd %ymm8,  %ymm12, %ymm14
    vaddpd %ymm14, %ymm0,  %ymm0
    vmulpd %ymm9,  %ymm12, %ymm14
    vaddpd %ymm14, %ymm2,  %ymm2
    vmulpd %ymm10, %ymm12, %ymm14
    vaddpd %ymm14, %ymm4,  %ymm4
    vmulpd %ymm11, %ymm12, %ymm14
    vaddpd %ymm14, %ymm6,  %ymm6
    vmulpd %ymm8,  %ymm13, %ymm15
    vaddpd %ymm15, %ymm1,  %ymm1
    vmulpd %ymm9,  %ymm13, %ymm15
    vaddpd %ymm15, %ymm3,  %ymm3
    vmulpd %ymm10, %ymm13, %ymm15
    vaddpd %ymm15, %ymm5,  %ymm5
    vmulpd %ymm11, %ymm13, %ymm15
    vaddpd %ymm15, %ymm7,  %ymm7
    add    %rdx, %rbx                 /* next B row */
    add    $1, %r13
    cmp    %r15, %r13
    jb     .Lmm_k4\@
    vmovupd %ymm0, (%rdi,%r14,8)
    vmovupd %ymm1, 32(%rdi,%r14,8)
    lea    (%rdi,%rdx), %rbp
    vmovupd %ymm2, (%rbp,%r14,8)
    vmovupd %ymm3, 32(%rbp,%r14,8)
    lea    (%rbp,%rdx), %rbp
    vmovupd %ymm4, (%rbp,%r14,8)
    vmovupd %ymm5, 32(%rbp,%r14,8)
    lea    (%rbp,%rdx), %rbp
    vmovupd %ymm6, (%rbp,%r14,8)
    vmovupd %ymm7, 32(%rbp,%r14,8)
    add    $8, %r14
    jmp    .Lmm_jb4\@

.Lmm_vend4\@:
    cmp    %r12, %r14
    jae    .Lmm_adv4\@                /* no tail columns */
    mov    %r8, %r11                  /* A row 0 of this block */
    mov    %r14, %rax
    TROW                              /* scalar tail, rows 0..3 */
    mov    %r14, %rax
    TROW
    mov    %r14, %rax
    TROW
    mov    %r14, %rax
    TROW
    jmp    .Lmm_advA\@
.Lmm_adv4\@:
    lea    (%rdi,%rdx,4), %rdi        /* skip 4 O rows (no tail ran)  */
.Lmm_advA\@:
    lea    (%r8,%rcx,4), %r8          /* skip 4 A rows */
    sub    $4, %r10
    jmp    .Lmm_row\@

    /* ---------------- remaining rows, one at a time ---------------- */
.Lmm_rest\@:
    test   %r10, %r10
    jz     .Lmm_done\@
    xor    %r14, %r14
.Lmm_jb1\@:
    lea    8(%r14), %rax
    cmp    %r12, %rax
    ja     .Lmm_vend1\@
    xor    %r13, %r13
    mov    %r9, %rbx
    vpxor  %ymm0, %ymm0, %ymm0        /* 2 accumulators */
    vpxor  %ymm1, %ymm1, %ymm1
.Lmm_k1\@:
    lea    (%r8,%r13,8), %r11
    vmovddup (%r11), %ymm2            /* A[i][k] */
    vmovupd (%rbx,%r14,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    vmovupd 32(%rbx,%r14,8), %ymm5
    vmulpd %ymm2, %ymm5, %ymm6
    vaddpd %ymm6, %ymm1, %ymm1
    add    %rdx, %rbx
    add    $1, %r13
    cmp    %r15, %r13
    jb     .Lmm_k1\@
    vmovupd %ymm0, (%rdi,%r14,8)
    vmovupd %ymm1, 32(%rdi,%r14,8)
    add    $8, %r14
    jmp    .Lmm_jb1\@
.Lmm_vend1\@:
    cmp    %r12, %r14
    jae    .Lmm_adv1\@
    mov    %r8, %r11
    mov    %r14, %rax
    TROW                              /* scalar tail columns */
.Lmm_adv1\@:
    add    %rcx, %r8                  /* next A row */
    add    %rdx, %rdi                 /* next O row */
    dec    %r10
    jnz    .Lmm_rest\@
.Lmm_done\@:
.endm

/*  void mm3(long ni, long nj, long nk, long nl, long nm,
             double *E, const double *A, const double *B,
             double *F, const double *C, const double *D, double *G)
    args: ni=rdi nj=rsi nk=rdx nl=rcx nm=r8 E=r9
          A=[+8] B=[+16] F=[+24] C=[+32] D=[+40] G=[+48] (at entry)   */
mm3:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %rdi                       /* save ni */
    push   %r8                        /* save nm */
    push   %r9                        /* save E  */
    push   %rcx                       /* save nl */

    /* stack layout now:  0(%rsp)=nl  8(%rsp)=E  16(%rsp)=nm  24(%rsp)=ni
       callee saves 32..72, return addr 80, A=88 B=96 F=104 C=112 D=120 G=128 */

    /* --- E = A * B : (ni x nk) * (nk x nj) --- */
    mov    %rdi, %r10                 /* M = ni */
    mov    %rsi, %r12                 /* N = nj */
    mov    %rdx, %r15                 /* K = nk */
    mov    88(%rsp), %r8              /* A */
    mov    96(%rsp), %r9              /* B */
    mov    8(%rsp), %rdi              /* E */
    MATMUL

    /* --- F = C * D : (nj x nm) * (nm x nl) --- */
    mov    %rsi, %r10                 /* M = nj (rsi still holds nj) */
    mov    (%rsp), %r12               /* N = nl */
    mov    16(%rsp), %r15             /* K = nm */
    mov    112(%rsp), %r8             /* C */
    mov    120(%rsp), %r9             /* D */
    mov    104(%rsp), %rdi            /* F */
    MATMUL

    /* --- G = E * F : (ni x nj) * (nj x nl) --- */
    mov    24(%rsp), %r10             /* M = ni */
    mov    (%rsp), %r12               /* N = nl */
    mov    %rsi, %r15                 /* K = nj */
    mov    8(%rsp), %r8               /* E */
    mov    104(%rsp), %r9             /* F */
    mov    128(%rsp), %rdi            /* G */
    MATMUL

    add    $80, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size  mm3, .-mm3
