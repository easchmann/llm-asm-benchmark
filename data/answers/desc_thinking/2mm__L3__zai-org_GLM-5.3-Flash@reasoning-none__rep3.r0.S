/* call-id: 172914 */
/*
 * mm2 - fused two-stage matrix product (2mm style)
 *
 *   void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *            double *tmp, const double *A, const double *B,
 *            const double *C, double *D)
 *
 *   tmp = alpha * (A * B)          A: ni x nk, B: nk x nj
 *   D   = beta * D + tmp * C       C: nj x nl, D: ni x nl (in place)
 *
 * All matrices are row-major.  tmp is scratch (ni x nj).
 *
 * System V x86-64 ABI: rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha,
 * xmm1=beta, r8=tmp, r9=A, stack: B, C, D.
 *
 * Instructions used: AVX / AVX2 only (no FMA, no AVX-512), no calls.
 */

        .text
        .globl  mm2
        .type   mm2, @function
        .p2align 4
mm2:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $16, %rsp        /* spill area: 0(%rsp)=tmp base, 8(%rsp)=ni */

        mov     %r8, (%rsp)      /* save tmp base                           */
        mov     %rdi, 8(%rsp)    /* save ni                                 */

        vmovapd %xmm0, %xmm15    /* alpha                                   */
        vmovapd %xmm1, %xmm14    /* beta                                    */

        mov     %rsi, %r12       /* nj                                      */
        mov     %rdx, %r13       /* nk                                      */
        mov     %rcx, %r14       /* nl                                      */

        mov     %r12, %r15
        shl     $3, %r15         /* r15 = nj*8  (tmp/B row stride)          */
        mov     %r12, %r8
        and     $-4, %r8
        shl     $3, %r8          /* r8  = (nj & ~3)*8  vector part bytes    */

        mov     72(%rsp), %r11   /* B                                       */
        mov     80(%rsp), %r10   /* C                                       */
        mov     88(%rsp), %rbp   /* D                                       */

        mov     (%rsp), %rsi     /* rsi -> current tmp row                  */
        mov     %rdi, %rbx       /* rbx = row countdown                     */
        /* r9 already points at the current A row (starts at A)             */

        vbroadcastsd %xmm15, %ymm10 /* alpha in all lanes                   */

/*
 * Phase 1:  tmp = alpha * (A*B)
 *
 * Columns are processed in blocks of 4 (one ymm accumulator per block,
 * kept in registers across the k loop).  Column sums accumulate in
 * ascending k, then get scaled by alpha once per block, exactly like the
 * scalar reference.  The last (nj & 3) columns use scalar loops.
 */
.Lp1row:
        xor     %rdi, %rdi       /* rdi = byte offset of first column       */
.Lp1block:
        cmp     %r8, %rdi
        jae     .Lp1tailstart
        vpxor   %ymm4, %ymm4, %ymm4   /* acc = 0                            */
        lea     (%r11,%rdi), %rax     /* rax -> B[0][chunk]                 */
        mov     %r9, %rcx             /* rcx -> A[i][0]                     */
        mov     %r13, %rdx            /* k countdown                        */
.Lp1k:
        vbroadcastsd (%rcx), %ymm9     /* A[i][k] in all lanes               */
        vmovupd (%rax), %ymm5          /* B[k][chunk..chunk+3]               */
        vmulpd  %ymm9, %ymm5, %ymm5    /* A[i][k] * B[k][chunk..]            */
        vaddpd  %ymm5, %ymm4, %ymm4
        add     %r15, %rax             /* next B row                        */
        add     $8, %rcx
        dec     %rdx
        jnz     .Lp1k
        vmulpd  %ymm10, %ymm4, %ymm4   /* scale chunk by alpha               */
        vmovupd %ymm4, (%rsi,%rdi)
        add     $32, %rdi
        cmp     %r8, %rdi
        jb      .Lp1block

.Lp1tailstart:
        cmp     %r15, %rdi             /* tail columns?                     */
        jae     .Lp1rowdone
.Lp1tail:
        vpxor   %xmm6, %xmm6, %xmm6    /* s = 0                             */
        lea     (%r11,%rdi), %rax      /* rax -> B[0][col]                  */
        mov     %r9, %rcx              /* rcx -> A[i][0]                    */
        mov     %r13, %rdx
.Lp1tk:
        vmovsd  (%rcx), %xmm0          /* A[i][k]                           */
        vmovsd  (%rax), %xmm7          /* B[k][col]                         */
        vmulsd  %xmm7, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm6, %xmm6
        add     %r15, %rax             /* next B row                        */
        add     $8, %rcx
        dec     %rdx
        jnz     .Lp1tk
        vmulsd  %xmm15, %xmm6, %xmm6   /* alpha * s                         */
        vmovsd  %xmm6, (%rsi,%rdi)
        add     $8, %rdi
        cmp     %r15, %rdi
        jb      .Lp1tail
.Lp1rowdone:
        add     %r15, %rsi             /* next tmp row                      */
        mov     %r13, %rax
        shl     $3, %rax
        add     %rax, %r9              /* next A row                        */
        dec     %rbx
        jnz     .Lp1row

/*
 * Phase 2:  D = beta*D + tmp*C
 *
 * D/C columns processed in blocks of 4: the accumulator (beta*D plus the
 * running sum over j) lives in %ymm0 across the j loop, so each D chunk
 * is only read once and written once per row.  The last (nl & 3) columns
 * use scalar loops.
 */
        mov     %r14, %r13
        shl     $3, %r13        /* r13 = nl*8  (D/C row stride)             */
        mov     %r14, %r15
        and     $-4, %r15
        shl     $3, %r15        /* r15 = (nl & ~3)*8 vector part bytes      */

        mov     8(%rsp), %rbx   /* row countdown                            */
        mov     (%rsp), %rsi    /* rsi -> current tmp row                   */
        mov     %rbp, %rdi      /* rdi -> current D row                     */
        vbroadcastsd %xmm14, %ymm13 /* beta in all lanes                    */

.Lp2row:
        xor     %r11, %r11      /* r11 = byte offset of first column        */
.Lp2block:
        cmp     %r15, %r11
        jae     .Lp2tailstart
        vmovupd (%rdi,%r11), %ymm0
        vmulpd  %ymm13, %ymm0, %ymm0  /* acc = beta * D[chunk..]            */
        mov     %rsi, %rdx            /* rdx -> tmp[i][0]                   */
        lea     (%r10,%r11), %rax     /* rax -> C[0][chunk..]               */
        mov     %r12, %rcx            /* j countdown                        */
.Lp2j:
        vbroadcastsd (%rdx), %ymm2     /* tmp[i][j] in all lanes            */
        add     $8, %rdx
        vmovupd (%rax), %ymm1
        vmulpd  %ymm2, %ymm1, %ymm1    /* tmp[i][j] * C[j][chunk..]         */
        vaddpd  %ymm1, %ymm0, %ymm0
        add     %r13, %rax             /* next C row                        */
        dec     %rcx
        jnz     .Lp2j
        vmovupd %ymm0, (%rdi,%r11)
        add     $32, %r11
        cmp     %r15, %r11
        jb      .Lp2block

.Lp2tailstart:
        cmp     %r13, %r11             /* tail columns?                     */
        jae     .Lp2rowdone
.Lp2tail:
        vmovsd  (%rdi,%r11), %xmm0     /* D[i][col]                         */
        vmulsd  %xmm14, %xmm0, %xmm0   /* beta * D                          */
        mov     %rsi, %rdx
        lea     (%r10,%r11), %rax      /* rax -> C[0][col]                  */
        mov     %r12, %rcx
.Lp2tj:
        vmovsd  (%rdx), %xmm2          /* tmp[i][j]                         */
        vmovsd  (%rax), %xmm1          /* C[j][col]                         */
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        add     %r13, %rax             /* next C row                        */
        add     $8, %rdx
        dec     %rcx
        jnz     .Lp2tj
        vmovsd  %xmm0, (%rdi,%r11)
        add     $8, %r11
        cmp     %r13, %r11
        jb      .Lp2tail
.Lp2rowdone:
        add     %r13, %rdi             /* next D row                        */
        mov     %r12, %rax
        shl     $3, %rax
        add     %rax, %rsi             /* next tmp row                      */
        dec     %rbx
        jnz     .Lp2row

        vzeroupper
        add     $16, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
