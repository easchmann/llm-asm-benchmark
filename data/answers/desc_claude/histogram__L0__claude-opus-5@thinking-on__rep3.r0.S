/* histogram: void histogram(long n, const long *data, long nbins, long *hist)
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Strategy:
 *   - small nbins (<= 1024): build 4 private histograms in a stack scratch
 *     buffer, updating a different copy for each of 4 unrolled elements.
 *     This breaks the store-to-load forwarding dependency chain that occurs
 *     when consecutive elements fall into the same bin, then the 4 copies
 *     are reduced into hist[] with SSE2 (paddq).
 *   - large nbins: zero hist[] and accumulate directly into it, 4-way
 *     unrolled so the loads of data[] can overlap with the RMW updates.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %rbx              /* rbx = nbins */
        cmpq    $1024, %rdx
        ja      .Lbig

/* ---------------------------------------------------------------- *
 *  Fast path: 4 private copies of the histogram on the stack        *
 * ---------------------------------------------------------------- */

        /* size (bytes per copy) = (nbins*8 + 31) & -32   (>= 32) */
        leaq    31(,%rdx,8), %r8
        andq    $-32, %r8

        /* allocate 4*size + 32 bytes, 32-byte align the base */
        leaq    32(,%r8,4), %rax
        subq    %rax, %rsp
        leaq    31(%rsp), %r9
        andq    $-32, %r9               /* base0 */
        leaq    (%r9,%r8), %r10         /* base1 */
        leaq    (%r10,%r8), %r11        /* base2 */
        leaq    (%r11,%r8), %r12        /* base3 */

        /* zero the whole scratch area (4*size bytes, multiple of 128) */
        pxor    %xmm0, %xmm0
        movq    %r8, %r13
        shlq    $2, %r13
        xorl    %eax, %eax
        .p2align 4
.Lf_zero:
        movdqa  %xmm0, (%r9,%rax)
        movdqa  %xmm0, 16(%r9,%rax)
        addq    $32, %rax
        cmpq    %r13, %rax
        jb      .Lf_zero

        /* main 4-way unrolled accumulation */
        movq    %rdi, %r13
        andq    $-4, %r13               /* n rounded down to multiple of 4 */
        xorl    %eax, %eax
        testq   %r13, %r13
        jz      .Lf_tail
        .p2align 4
.Lf_loop:
        movq    (%rsi,%rax,8), %rdx
        movq    8(%rsi,%rax,8), %r14
        movq    16(%rsi,%rax,8), %r15
        movq    24(%rsi,%rax,8), %rbp
        incq    (%r9,%rdx,8)
        incq    (%r10,%r14,8)
        incq    (%r11,%r15,8)
        incq    (%r12,%rbp,8)
        addq    $4, %rax
        cmpq    %r13, %rax
        jb      .Lf_loop

.Lf_tail:
        cmpq    %rdi, %rax
        jae     .Lf_reduce
        .p2align 4
.Lf_tail_loop:
        movq    (%rsi,%rax,8), %rdx
        incq    (%r9,%rdx,8)
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lf_tail_loop

/* reduce: hist[b] = c0[b] + c1[b] + c2[b] + c3[b] */
.Lf_reduce:
        xorl    %eax, %eax
        movq    %rbx, %r13
        andq    $-2, %r13
        testq   %r13, %r13
        jz      .Lf_red1
        .p2align 4
.Lf_red2:
        movdqa  (%r9,%rax,8), %xmm0
        movdqa  (%r10,%rax,8), %xmm1
        movdqa  (%r11,%rax,8), %xmm2
        movdqa  (%r12,%rax,8), %xmm3
        paddq   %xmm1, %xmm0
        paddq   %xmm3, %xmm2
        paddq   %xmm2, %xmm0
        movdqu  %xmm0, (%rcx,%rax,8)
        addq    $2, %rax
        cmpq    %r13, %rax
        jb      .Lf_red2
.Lf_red1:
        cmpq    %rbx, %rax
        jae     .Lf_done
        movq    (%r9,%rax,8), %rdx
        addq    (%r10,%rax,8), %rdx
        addq    (%r11,%rax,8), %rdx
        addq    (%r12,%rax,8), %rdx
        movq    %rdx, (%rcx,%rax,8)
.Lf_done:
        leaq    32(,%r8,4), %rax
        addq    %rax, %rsp
        jmp     .Lret

/* ---------------------------------------------------------------- *
 *  General path: accumulate directly into hist[]                    *
 * ---------------------------------------------------------------- */
        .p2align 4
.Lbig:
        /* hist[0..nbins-1] = 0 */
        pxor    %xmm0, %xmm0
        xorl    %eax, %eax
        movq    %rbx, %r8
        andq    $-4, %r8
        testq   %r8, %r8
        jz      .Lb_zero1
        .p2align 4
.Lb_zero4:
        movdqu  %xmm0, (%rcx,%rax,8)
        movdqu  %xmm0, 16(%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %r8, %rax
        jb      .Lb_zero4
.Lb_zero1:
        cmpq    %rbx, %rax
        jae     .Lb_main
        .p2align 4
.Lb_zero1_loop:
        movq    $0, (%rcx,%rax,8)
        incq    %rax
        cmpq    %rbx, %rax
        jb      .Lb_zero1_loop

.Lb_main:
        movq    %rdi, %r8
        andq    $-4, %r8
        xorl    %eax, %eax
        testq   %r8, %r8
        jz      .Lb_tail
        .p2align 4
.Lb_loop:
        movq    (%rsi,%rax,8), %rdx
        movq    8(%rsi,%rax,8), %r9
        movq    16(%rsi,%rax,8), %r10
        movq    24(%rsi,%rax,8), %r11
        incq    (%rcx,%rdx,8)
        incq    (%rcx,%r9,8)
        incq    (%rcx,%r10,8)
        incq    (%rcx,%r11,8)
        addq    $4, %rax
        cmpq    %r8, %rax
        jb      .Lb_loop

.Lb_tail:
        cmpq    %rdi, %rax
        jae     .Lret
        .p2align 4
.Lb_tail_loop:
        movq    (%rsi,%rax,8), %rdx
        incq    (%rcx,%rdx,8)
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lb_tail_loop

.Lret:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
