/* call-id: 325185 */
/*
 * mm3 -- chained matrix products:  G = (A*B) * (C*D)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 *   E = A(ni x nk) * B(nk x nj)      -> E is ni x nj
 *   F = C(nj x nm) * D(nm x nl)      -> F is nj x nl
 *   G = E(ni x nj) * F(nj x nl)      -> G is ni x nl
 *
 * All matrices row-major.  GNU assembler, AT&T syntax, System V ABI.
 * Uses SSE2/AVX/AVX2 only (no FMA3, no AVX-512), no function calls.
 */

    .text
    .p2align 4

/* ----------------------------------------------------------------- *
 * MATMUL id :  C(M x N) = A(M x K) * B(K x N),  row-major.
 *
 * Entry state:   %rbp = M,  %r15 = N,  %r14 = K,
 *                %r12 = A,  %r13 = B,  %rbx = C (fully overwritten).
 *
 * For each row of C the columns are processed as:
 *   - full blocks of 16 columns  (4 ymm accumulators),
 *   - full blocks of 4 columns   (1 ymm accumulator),
 *   - the remaining N mod 4 (1..3) columns with a masked VMASKMOVPD
 *     block; masked lanes load as zero / are not stored, so no memory
 *     outside a matrix row is ever read or written.
 * ----------------------------------------------------------------- */
.macro MATMUL id
    mov     %r12, %rdi              /* current row of A                */
    mov     %r14, %r8
    shl     $3, %r8                 /* %r8  = K*8, A row stride        */
    mov     %r15, %r11
    shl     $3, %r11                /* %r11 = N*8, B/C row stride      */
    test    %rbp, %rbp
    jz      .Lmdone_\id
.Lrowtop_\id:
    xor     %ecx, %ecx              /* %rcx = j (column index)         */
    mov     %r15, %rax
    and     $-16, %rax              /* %rax = 16*(N/16)                */

.Lblk16_\id:                        /* ---- blocks of 16 columns ----- */
    cmp     %rax, %rcx
    jae     .Ldone16_\id
    vxorps  %ymm0, %ymm0, %ymm0
    vxorps  %ymm1, %ymm1, %ymm1
    vxorps  %ymm2, %ymm2, %ymm2
    vxorps  %ymm3, %ymm3, %ymm3
    mov     %rdi, %rsi              /* rsi -> A[i][k],        k = 0    */
    lea     (%r13,%rcx,8), %r9      /* r9  -> B[k][j..j+3],   k = 0    */
    mov     %r14, %r10              /* k-loop counter                  */
    test    %r10, %r10
    jz      .Lst16_\id
.Lk16_\id:
    vbroadcastsd (%rsi), %ymm4
    vmulpd  (%r9), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  32(%r9), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  64(%r9), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  96(%r9), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    add     $8, %rsi
    add     %r11, %r9
    dec     %r10
    jnz     .Lk16_\id
.Lst16_\id:
    vmovupd %ymm0, (%rbx,%rcx,8)
    vmovupd %ymm1, 32(%rbx,%rcx,8)
    vmovupd %ymm2, 64(%rbx,%rcx,8)
    vmovupd %ymm3, 96(%rbx,%rcx,8)
    add     $16, %rcx
    jmp     .Lblk16_\id

.Ldone16_\id:                       /* ---- blocks of 4 columns ------ */
    mov     %r15, %rax
    and     $-4, %rax
.Lblk4_\id:
    cmp     %rax, %rcx
    jae     .Ldone4_\id
    vxorps  %ymm0, %ymm0, %ymm0
    mov     %rdi, %rsi
    lea     (%r13,%rcx,8), %r9
    mov     %r14, %r10
    test    %r10, %r10
    jz      .Lst4_\id
.Lk4_\id:
    vbroadcastsd (%rsi), %ymm4
    vmulpd  (%r9), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    add     $8, %rsi
    add     %r11, %r9
    dec     %r10
    jnz     .Lk4_\id
.Lst4_\id:
    vmovupd %ymm0, (%rbx,%rcx,8)
    add     $4, %rcx
    jmp     .Lblk4_\id

.Ldone4_\id:                        /* ---- remaining N mod 4 -------- */
    mov     %r15, %rax
    and     $3, %rax                /* tail column count (0..3)        */
    jz      .Lrowend_\id
    lea     .Lmasks(%rip), %rsi
    shl     $5, %rax                /* 32 bytes per mask entry         */
    vmovdqu -32(%rsi,%rax), %ymm4   /* nb all-ones qwords, rest zero   */
    mov     %rdi, %rsi
    lea     (%r13,%rcx,8), %r9
    mov     %r14, %r10
    vxorps  %ymm0, %ymm0, %ymm0
    test    %r10, %r10
    jz      .Lstt_\id
.Lktail_\id:
    vbroadcastsd (%rsi), %ymm5
    vmaskmovpd (%r9), %ymm4, %ymm6  /* masked lanes read as zero       */
    vmulpd  %ymm6, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    add     $8, %rsi
    add     %r11, %r9
    dec     %r10
    jnz     .Lktail_\id
.Lstt_\id:
    vmaskmovpd %ymm0, %ymm4, (%rbx,%rcx,8)

.Lrowend_\id:
    add     %r8, %rdi               /* advance to next A row           */
    add     %r11, %rbx              /* advance to next C row           */
    dec     %rbp
    jnz     .Lrowtop_\id
.Lmdone_\id:
.endm

/* ----------------------------------------------------------------- *
 * Lane masks for the 1..3 trailing columns of a row.  The entry at
 * offset (nb-1)*32 from .Lmasks holds nb quadwords of all ones,
 * the remaining quadwords zero.
 * ----------------------------------------------------------------- */
    .section .rodata
    .p2align 5
.Lmasks:
    .quad -1,  0,  0,  0            /* N mod 4 == 1                    */
    .quad -1, -1,  0,  0            /* N mod 4 == 2                    */
    .quad -1, -1, -1,  0            /* N mod 4 == 3                    */

    .text
    .p2align 4
    .globl  mm3
    .type   mm3, @function

/*
 * Argument passing: %rdi=ni %rsi=nj %rdx=nk %rcx=nl %r8=nm %r9=E,
 * stack args in order: A, B, F, C, D, G.
 * After 11 pushes (88 bytes below the return address):
 *     (%rsp)   = E      8(%rsp)  = nm    16(%rsp) = nl    24(%rsp) = nj
 *     32(%rsp) = ni
 *     96(%rsp) = A    104(%rsp) = B   112(%rsp) = F    120(%rsp) = C
 *    128(%rsp) = D    136(%rsp) = G
 */
mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rdi                    /* keep ni                         */
    push    %rsi                    /* keep nj                         */
    push    %rcx                    /* keep nl                         */
    push    %r8                     /* keep nm                         */
    push    %r9                     /* keep E                          */

    /* ---- E = A * B   (M = ni, N = nj, K = nk) --------------------- */
    mov     32(%rsp), %rbp          /* M = ni                          */
    mov     24(%rsp), %r15          /* N = nj                          */
    mov     %rdx, %r14              /* K = nk                          */
    mov     96(%rsp), %r12          /* A                               */
    mov     104(%rsp), %r13         /* B                               */
    mov     (%rsp), %rbx            /* C = E                           */
    MATMUL  1

    /* ---- F = C * D   (M = nj, N = nl, K = nm) --------------------- */
    mov     24(%rsp), %rbp          /* M = nj                          */
    mov     16(%rsp), %r15          /* N = nl                          */
    mov     8(%rsp), %r14           /* K = nm                          */
    mov     120(%rsp), %r12         /* A = C                           */
    mov     128(%rsp), %r13         /* B = D                           */
    mov     112(%rsp), %rbx         /* C = F                           */
    MATMUL  2

    /* ---- G = E * F   (M = ni, N = nl, K = nj) --------------------- */
    mov     32(%rsp), %rbp          /* M = ni                          */
    mov     16(%rsp), %r15          /* N = nl                          */
    mov     24(%rsp), %r14          /* K = nj                          */
    mov     (%rsp), %r12            /* A = E                           */
    mov     112(%rsp), %r13         /* B = F                           */
    mov     136(%rsp), %rbx         /* C = G                           */
    MATMUL  3

    pop     %r9
    pop     %r8
    pop     %rcx
    pop     %rsi
    pop     %rdi
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   mm3, .-mm3
