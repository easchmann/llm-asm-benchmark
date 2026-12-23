/*
 * void heat3d(long tsteps, long n, double *A, double *B)   (x86-64 SysV, GNU as)
 *
 * Repeated tsteps times:
 *   B[interior] = A + 0.125*(discrete 2nd difference in x,y,z of A)
 *   A[interior] = B + 0.125*(discrete 2nd difference in x,y,z of B)
 * Boundary elements of both arrays are never written.
 * Element (i,j,k) is at ((i*n + j)*n + k); k is the fastest axis.
 *
 * The stencil is evaluated as
 *     out = (A[k-1]+A[k+1] + A[j-1]+A[j+1] + A[i-1]+A[i+1] + 2*A[i][j][k]) * 0.125
 * which is the definition up to plain FP re-association.
 *
 * Technique: for fixed (i,j) the row is walked along k.  Four base pointers
 * (src rows j-1 and (i-1)/i+1 planes j-1, plus the dst row) march through the
 * row in lock step; %rsi = 8n lives in an index register, so every neighbour
 * is a small constant displacement.  AVX handles 4 k values per iteration,
 * scalar code handles the remainder.  All memory operands are unaligned.
 */

        .text
        .globl  heat3d
        .type   heat3d, @function

/* SWEEP src, dst :
 *      dst[i][j][k] = 0.125*(sum of 6 neighbours of src + 2*src[i][j][k])
 * for 1 <= i,j,k <= n-2, given %rbx = n.  \src and \dst are preserved.
 * Clobbers %rax %rcx %rdx %rsi %rbp %r8 %r9 %r10 %r11 %r15,
 *          %xmm0/1, %ymm0, and keeps the constant in %ymm15.       */
.macro  SWEEP   src, dst

        mov     %rbx, %rsi
        shl     $3, %rsi                /* %rsi = 8n : j-row stride            */
        mov     %rbx, %rax
        imul    %rsi, %rax              /* %rax = 8n*n : i-plane stride       */

        /* Anchors point at "row j-1" of each needed plane (row start, k=0).
           While a row is processed they drift by 8 bytes per k value;
           the row-exit fix-up (+16) turns drift into exactly one row.      */
        mov     \src, %r9               /* %r9 : src row (i-1, j-1)           */
        lea     (\src,%rax,1), %r8      /* %r8 : src row (i,   j-1)           */
        lea     (\src,%rax,2), %r10     /* %r10: src row (i+1, j-1)           */
        lea     (\dst,%rax,1), %r11     /* %r11: dst row (i,   j-1)           */
        mov     $1, %ebp                /* plane counter i = 1                */
        mov     %rbx, %r15
        dec     %r15                    /* %r15 = n-1                         */

        vbroadcastsd .LC125(%rip), %ymm15

.Li\@:                                  /* planes i = 1 .. n-2                */
        mov     $1, %edx                /* row counter j = 1                  */
.Lj\@:                                  /* rows j = 1 .. n-2                  */
        mov     %rbx, %rcx
        sub     $2, %rcx                /* %rcx = n-2 interior k values       */
        cmp     $4, %rcx
        jl      .Lks\@

.Lkv\@:                                 /* --- 4 k values per iteration ---   */
        vmovupd (%r8,%rsi,1), %ymm0            /* A[k-1]                      */
        vaddpd  16(%r8,%rsi,1), %ymm0, %ymm0   /* + A[k+1]                    */
        vaddpd  8(%r8,%rsi,1), %ymm0, %ymm0    /* + A (centre, twice)         */
        vaddpd  8(%r8,%rsi,1), %ymm0, %ymm0
        vaddpd  8(%r8), %ymm0, %ymm0           /* + row j-1                   */
        vaddpd  8(%r8,%rsi,2), %ymm0, %ymm0    /* + row j+1                   */
        vaddpd  8(%r9,%rsi,1), %ymm0, %ymm0    /* + plane i-1                 */
        vaddpd  8(%r10,%rsi,1), %ymm0, %ymm0   /* + plane i+1                 */
        vmulpd  %ymm15, %ymm0, %ymm0           /* * 0.125                     */
        vmovupd %ymm0, 8(%r11,%rsi,1)
        add     $32, %r8
        add     $32, %r9
        add     $32, %r10
        add     $32, %r11
        sub     $4, %rcx
        cmp     $4, %rcx
        jge     .Lkv\@

.Lks\@:                                 /* --- scalar remainder (<=3) ---     */
        test    %rcx, %rcx
        jz      .Lkd\@
.Lkt\@:
        vmovsd  (%r8,%rsi,1), %xmm1            /* A[k-1]                      */
        vaddsd  16(%r8,%rsi,1), %xmm1, %xmm1   /* + A[k+1]                    */
        vaddsd  8(%r8,%rsi,1), %xmm1, %xmm1    /* + A (centre, twice)         */
        vaddsd  8(%r8,%rsi,1), %xmm1, %xmm1
        vaddsd  8(%r8), %xmm1, %xmm1           /* + row j-1                   */
        vaddsd  8(%r8,%rsi,2), %xmm1, %xmm1    /* + row j+1                   */
        vaddsd  8(%r9,%rsi,1), %xmm1, %xmm1    /* + plane i-1                 */
        vaddsd  8(%r10,%rsi,1), %xmm1, %xmm1   /* + plane i+1                 */
        vmulsd  %xmm15, %xmm1, %xmm1
        vmovsd  %xmm1, 8(%r11,%rsi,1)
        add     $8, %r8
        add     $8, %r9
        add     $8, %r10
        add     $8, %r11
        dec     %rcx
        jnz     .Lkt\@
.Lkd\@:
        add     $16, %r8                /* anchors: row j -> row j+1          */
        add     $16, %r9
        add     $16, %r10
        add     $16, %r11
        inc     %rdx
        cmp     %r15, %rdx
        jl      .Lj\@

        lea     (%r8,%rsi,2), %r8       /* skip rows n-1 and 0: anchors now   */
        lea     (%r9,%rsi,2), %r9       /* describe plane i+1, row 0          */
        lea     (%r10,%rsi,2), %r10
        lea     (%r11,%rsi,2), %r11
        inc     %ebp
        cmp     %r15, %rbp
        jl      .Li\@                   /* planes i = 1 .. n-2                */
.endm

/* ------------------------------------------------------------------ */
heat3d:
        endbr64
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rsi, %rbx              /* %rbx = n                           */
        mov     %rdx, %r12              /* %r12 = A                           */
        mov     %rcx, %r13              /* %r13 = B                           */
        mov     %rdi, %r14              /* %r14 = tsteps                      */

        test    %r14, %r14
        jz      .Ldone
.Lstep:
        SWEEP   %r12, %r13              /* B <- stencil(A)                    */
        SWEEP   %r13, %r12              /* A <- stencil(B)                    */
        dec     %r14
        jnz     .Lstep
.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   heat3d, .-heat3d

        .section .rodata
        .align  16
.LC125:                                 /* 0.125 = 1/8                        */
        .double 0.125
