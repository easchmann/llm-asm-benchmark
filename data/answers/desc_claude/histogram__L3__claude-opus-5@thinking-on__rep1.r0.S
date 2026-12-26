/* call-id: 036547 */
/* void histogram(long n, const long *data, long nbins, long *hist)
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Strategy:
 *   - If nbins is small and n is large enough, build 4 private sub-histograms
 *     on the stack so that four independent increment streams can be in flight
 *     at once (avoids the store-to-load forwarding dependency chain that kills
 *     throughput when consecutive input values collide), then fold them with
 *     AVX2 vpaddq.
 *   - Otherwise accumulate directly into hist with a 4x unrolled loop.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* choose path */
        cmp     $1024, %rdx
        ja      .Lsimple                /* too many bins for stack copies */
        cmp     $32, %rdi
        jb      .Lsimple                /* too little work */
        lea     (%rdx,%rdx), %rax       /* 2*nbins */
        cmp     %rax, %rdi
        jb      .Lsimple                /* n < 2*nbins: clearing dominates */

/* ---------------- path A: 4 private sub-histograms on the stack ---------- */

        sub     $64, %rsp               /* local slots (rbp-relative) */
        mov     %rcx, -48(%rbp)         /* save hist   */
        mov     %rdx, -56(%rbp)         /* save nbins  */
        lea     (%rsi,%rdi,8), %rax
        mov     %rax, -64(%rbp)         /* save end of data */

        mov     %rdx, %r15
        shl     $3, %r15                /* bytes per copy = nbins*8 */
        lea     0(,%r15,4), %rax        /* total = 32*nbins (mult. of 32) */
        sub     %rax, %rsp
        and     $-32, %rsp
        mov     %rsp, %r11              /* c0 */

        /* zero all four copies: exactly nbins 32-byte blocks */
        vpxor   %xmm0, %xmm0, %xmm0
        mov     %r11, %rax
        mov     %rdx, %r10
.Lzcopy:
        vmovdqa %ymm0, (%rax)
        add     $32, %rax
        dec     %r10
        jnz     .Lzcopy

        lea     (%r11,%r15), %rbx       /* c1 */
        lea     (%rbx,%r15), %r12       /* c2 */
        lea     (%r12,%r15), %r13       /* c3 */

        mov     %rdi, %r14
        and     $-4, %r14               /* n & ~3  (>= 32) */
        lea     (%rsi,%r14,8), %rdi     /* end of unrolled part */

        .p2align 4
.Lmain4:
        mov     0(%rsi), %r8
        mov     8(%rsi), %r9
        mov     16(%rsi), %r10
        mov     24(%rsi), %r14
        incq    (%r11,%r8,8)
        incq    (%rbx,%r9,8)
        incq    (%r12,%r10,8)
        incq    (%r13,%r14,8)
        add     $32, %rsi
        cmp     %rdi, %rsi
        jb      .Lmain4

        mov     -64(%rbp), %rdi         /* true end of data */
.Lmaintail:
        cmp     %rdi, %rsi
        jae     .Lreduce
        mov     (%rsi), %r8
        incq    (%r11,%r8,8)
        add     $8, %rsi
        jmp     .Lmaintail

/* fold c0+c1+c2+c3 into hist */
.Lreduce:
        mov     -48(%rbp), %rcx         /* hist  */
        mov     -56(%rbp), %rdx         /* nbins */
        xor     %rax, %rax
        mov     %rdx, %r9
        and     $-4, %r9
        .p2align 4
.Lredv:
        cmp     %r9, %rax
        jae     .Lredt
        vmovdqu (%r11,%rax,8), %ymm0
        vmovdqu (%r12,%rax,8), %ymm1
        vpaddq  (%rbx,%rax,8), %ymm0, %ymm0
        vpaddq  (%r13,%rax,8), %ymm1, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vmovdqu %ymm0, (%rcx,%rax,8)
        add     $4, %rax
        jmp     .Lredv
.Lredt:
        cmp     %rdx, %rax
        jae     .Ldone
        mov     (%r11,%rax,8), %r8
        add     (%rbx,%rax,8), %r8
        add     (%r12,%rax,8), %r8
        add     (%r13,%rax,8), %r8
        mov     %r8, (%rcx,%rax,8)
        inc     %rax
        jmp     .Lredt

/* ---------------- path B: accumulate straight into hist ----------------- */
.Lsimple:
        /* zero hist[0..nbins-1] */
        vpxor   %xmm0, %xmm0, %xmm0
        mov     %rcx, %r8
        mov     %rdx, %rax
        shr     $2, %rax
        test    %rax, %rax
        jz      .Lzs2
.Lzs1:
        vmovdqu %ymm0, (%r8)
        add     $32, %r8
        dec     %rax
        jnz     .Lzs1
.Lzs2:
        mov     %rdx, %rax
        and     $3, %rax
        jz      .Lsmain
.Lzs3:
        movq    $0, (%r8)
        add     $8, %r8
        dec     %rax
        jnz     .Lzs3

.Lsmain:
        lea     (%rsi,%rdi,8), %r9      /* end of data */
        mov     %rdi, %r10
        and     $-4, %r10
        lea     (%rsi,%r10,8), %r10     /* end of unrolled part */
        cmp     %r10, %rsi
        jae     .Lsmtail
        .p2align 4
.Lsm4:
        mov     0(%rsi), %rax
        mov     8(%rsi), %r11
        mov     16(%rsi), %rdx
        mov     24(%rsi), %rdi
        incq    (%rcx,%rax,8)
        incq    (%rcx,%r11,8)
        incq    (%rcx,%rdx,8)
        incq    (%rcx,%rdi,8)
        add     $32, %rsi
        cmp     %r10, %rsi
        jb      .Lsm4
.Lsmtail:
        cmp     %r9, %rsi
        jae     .Ldone
        mov     (%rsi), %rax
        incq    (%rcx,%rax,8)
        add     $8, %rsi
        jmp     .Lsmtail

.Ldone:
        vzeroupper
        lea     -40(%rbp), %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
