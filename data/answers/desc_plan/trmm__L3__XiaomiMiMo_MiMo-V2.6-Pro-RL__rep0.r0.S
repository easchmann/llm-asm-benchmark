/* ------------------------------------------------------------------
   trmm(m, n, alpha, A, B)
       B <- alpha * A^T * B

   A : m x m unit lower triangular (A(i,i) = 1 is implicit; only the
       strict lower part A(k,i), k > i, is read), row-major.
   B : m x n row-major, overwritten in place (no overlap with A).

   out(i,j) = alpha * ( B(i,j) + sum_{k=i+1..m-1} A(k,i) * B(k,j) )

   Rows are handled in increasing i.  Row i only reads rows k >= i,
   which are still untouched, so the update is safe in place.

   SysV AMD64:  edi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B.
   Leaf function, no stack, no callee-saved registers used.
   ------------------------------------------------------------------ */

        .text
        .p2align 6
        .globl  trmm
        .type   trmm, @function
trmm:
        /* ---- constants / base pointers ---------------------------- */
        shl     $3, %rsi              /* rsi = 8*n                     */
        mov     %rsi, %r10            /* r10 = Bstride (row bytes)     */
        mov     %rdi, %r11
        shl     $3, %r11              /* r11 = Astride = 8*m           */
        mov     %rdx, %r9             /* r9  = &A(i,i)   (i = 0)       */
        mov     %rcx, %rsi            /* rsi = S = &B(i,jb)            */
        vbroadcastsd %xmm0, %ymm15    /* ymm15 = alpha x 4             */
        test    %rdi, %rdi
        jle     .Lexit
        lea     (%rsi,%r10), %rdx     /* rdx = Erow = &B(i,n)          */

        .p2align 6
.Lrow:                                 /* rdi = rows_left = m - i      */
        /* ---------------- 8 doubles ----------------------------- */
        lea     64(%rsi), %rax
        cmp     %rdx, %rax
        ja      .L4test
        vmovupd (%rsi), %ymm2
        vmovupd 32(%rsi), %ymm3
        lea     -1(%rdi), %rcx         /* count = m - i - 1            */
        test    %rcx, %rcx
        jle     .L8scale
        lea     (%r9,%r11), %r8        /* &A(i+1,i)                    */
        lea     (%rsi,%r10), %rax      /* &B(i+1,jb)                   */
        .p2align 4
.L8k:
        vbroadcastsd (%r8), %ymm0
        vmulpd  (%rax), %ymm0, %ymm1
        vaddpd  %ymm1, %ymm2, %ymm2
        vmulpd  32(%rax), %ymm0, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3
        add     %r11, %r8
        add     %r10, %rax
        dec     %rcx
        jg      .L8k
.L8scale:
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm3, %ymm3
        vmovupd %ymm2, (%rsi)
        vmovupd %ymm3, 32(%rsi)
        add     $64, %rsi
        jmp     .Lrow

        /* ---------------- 4 doubles ----------------------------- */
.L4test:
        lea     32(%rsi), %rax
        cmp     %rdx, %rax
        ja      .L2test
        vmovupd (%rsi), %ymm2
        lea     -1(%rdi), %rcx
        test    %rcx, %rcx
        jle     .L4scale
        lea     (%r9,%r11), %r8        /* &A(i+1,i)                    */
        lea     (%rsi,%r10), %rax      /* &B(i+1,jb)                   */
        .p2align 4
.L4k:
        vbroadcastsd (%r8), %ymm0
        vmulpd  (%rax), %ymm0, %ymm1
        vaddpd  %ymm1, %ymm2, %ymm2
        add     %r11, %r8
        add     %r10, %rax
        dec     %rcx
        jg      .L4k
.L4scale:
        vmulpd  %ymm15, %ymm2, %ymm2
        vmovupd %ymm2, (%rsi)
        add     $32, %rsi
        jmp     .Lrow

        /* ---------------- 2 doubles ----------------------------- */
.L2test:
        lea     16(%rsi), %rax
        cmp     %rdx, %rax
        ja      .L1test
        vmovupd (%rsi), %xmm2
        lea     -1(%rdi), %rcx
        test    %rcx, %rcx
        jle     .L2scale
        lea     (%r9,%r11), %r8        /* &A(i+1,i)                    */
        lea     (%rsi,%r10), %rax      /* &B(i+1,jb)                   */
        .p2align 4
.L2k:
        vmovddup (%r8), %xmm0          /* [a,a]  (128-bit broadcast)   */
        vmulpd  (%rax), %xmm0, %xmm1
        vaddpd  %xmm1, %xmm2, %xmm2
        add     %r11, %r8
        add     %r10, %rax
        dec     %rcx
        jg      .L2k
.L2scale:
        vmulpd  %xmm15, %xmm2, %xmm2
        vmovupd %xmm2, (%rsi)
        add     $16, %rsi
        jmp     .Lrow

        /* ---------------- 1 double ------------------------------ */
.L1test:
        lea     8(%rsi), %rax
        cmp     %rdx, %rax
        ja      .Lrowdone
        vmovsd  (%rsi), %xmm2
        lea     -1(%rdi), %rcx
        test    %rcx, %rcx
        jle     .L1scale
        lea     (%r9,%r11), %r8        /* &A(i+1,i)                    */
        lea     (%rsi,%r10), %rax      /* &B(i+1,jb)                   */
        .p2align 4
.L1k:
        vmovsd  (%r8), %xmm0
        vmulsd  (%rax), %xmm0, %xmm1
        vaddsd  %xmm1, %xmm2, %xmm2
        add     %r11, %r8
        add     %r10, %rax
        dec     %rcx
        jg      .L1k
.L1scale:
        vmulsd  %xmm15, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)
        add     $8, %rsi
        jmp     .Lrow

        /* ---------------- next row ------------------------------ */
.Lrowdone:
        lea     (%rsi,%r10), %rdx      /* Erow of the next row         */
        lea     8(%r9,%r11), %r9       /* &A(i+1,i+1) = &A(i,i)+8m+8   */
        dec     %rdi
        jg      .Lrow

.Lexit:
        vzeroupper
        ret

        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
