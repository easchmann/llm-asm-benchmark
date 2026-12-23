/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64:
 *      rdi = n        (number of elements of data)
 *      rsi = data     (input array, values are in [0, nbins-1])
 *      rdx = nbins    (number of bins)
 *      rcx = hist     (output array, undefined on entry)
 *
 * Implementation:
 *   - The counters are accumulated in 8 independent "copies" whenever
 *     this is profitable.  This breaks the read-modify-write dependency
 *     chain that kills performance when the same bin is hit repeatedly
 *     (e.g. small nbins, so that the same counter is incremented again
 *     and again inside the same unrolled loop).
 *   - For big nbins the plain single-counter array is used; there the
 *     probability of touching the same bin twice within a small window
 *     of instructions is tiny.
 *   - Everything is done without calling any other function.
 *
 * GNU assembler, AT&T syntax, x86-64 Linux.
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
        movq    %rsp, %rbx              /* saved stack pointer */

        movq    %rdi, %r12              /* n        */
        movq    %rdx, %r13              /* nbins    */
        movq    %rcx, %r14              /* hist     */
        /* %rsi is the (running) data pointer */

        /* defensive: n is never allowed to be negative */
        testq   %r12, %r12
        jns     .Lnok
        xorl    %r12d, %r12d
.Lnok:

        /*
         * Choose the implementation.  The private copies are used when
         * nbins is small (so the buffer fits in the stack) and n is
         * large enough to amortize the zeroing/merging work.
         */
        cmpq    $4096, %r13
        ja      .Lplain
        movq    %r12, %rax
        shrq    $5, %rax                /* n / 32 */
        cmpq    %rax, %r13
        ja      .Lplain                 /* nbins > n/32 -> plain */

        /* ---------- 8 private copies of the counters -------------- */
        /* allocate 8 * nbins qwords = nbins * 64 bytes             */
        movq    %r13, %rax
        shlq    $6, %rax
        subq    %rax, %rsp
        movq    %rsp, %r15              /* counting buffer base */

        /* zero 8*nbins qwords */
        leaq    (,%r13,8), %rcx         /* qword count */
        movq    %r15, %rdi
        pxor    %xmm0, %xmm0
.Lz8a:
        cmpq    $4, %rcx
        jb      .Lz1a
        movdqu  %xmm0, (%rdi)
        movdqu  %xmm0, 16(%rdi)
        addq    $32, %rdi
        subq    $4, %rcx
        jmp     .Lz8a
.Lz1a:
        testq   %rcx, %rcx
        jz      .Lbases
.Lz1a_loop:
        movq    $0, (%rdi)
        addq    $8, %rdi
        subq    $1, %rcx
        jnz     .Lz1a_loop

        /*
         * The 8 block base pointers:
         *   block k starts at %r15 + k*(nbins*8) bytes
         */
.Lbases:
        leaq    (,%r13,8), %rbp         /* S = nbins*8 bytes */
        movq    %r15,      %r8          /* copy 0 */
        leaq    (%r15,%rbp),    %r9     /* copy 1 */
        leaq    (%r15,%rbp,2),  %r10    /* copy 2 */
        leaq    (%r9,%rbp,2),   %r11    /* copy 3 */
        leaq    (%r10,%rbp,2),  %rax    /* copy 4 */
        leaq    (%r11,%rbp,2),  %rdx    /* copy 5 */
        leaq    (%rax,%rbp,2),  %rcx    /* copy 6 */
        leaq    (%rdx,%rbp,2),  %rdi    /* copy 7 */
        jmp     .Lcount

        /* ---------- plain path: hist itself holds the counts ------ */
.Lplain:
        movq    %r14, %r15              /* counting buffer = hist */
        movq    %r13, %rcx
        movq    %r15, %rdi
        pxor    %xmm0, %xmm0
.Lz8b:
        cmpq    $4, %rcx
        jb      .Lz1b
        movdqu  %xmm0, (%rdi)
        movdqu  %xmm0, 16(%rdi)
        addq    $32, %rdi
        subq    $4, %rcx
        jmp     .Lz8b
.Lz1b:
        testq   %rcx, %rcx
        jz      .Lbasesp
.Lz1b_loop:
        movq    $0, (%rdi)
        addq    $8, %rdi
        subq    $1, %rcx
        jnz     .Lz1b_loop

.Lbasesp:
        movq    %r15, %r8
        movq    %r15, %r9
        movq    %r15, %r10
        movq    %r15, %r11
        movq    %r15, %rax
        movq    %r15, %rdx
        movq    %r15, %rcx
        movq    %r15, %rdi

        /* ------------------- counting loop ------------------------ */
.Lcount:
        cmpq    $8, %r12
        jl      .Ltail
        .p2align 4
.Lloop:
        movq    0(%rsi), %rbp
        addq    $1, (%r8,%rbp,8)
        movq    8(%rsi), %rbp
        addq    $1, (%r9,%rbp,8)
        movq    16(%rsi), %rbp
        addq    $1, (%r10,%rbp,8)
        movq    24(%rsi), %rbp
        addq    $1, (%r11,%rbp,8)
        movq    32(%rsi), %rbp
        addq    $1, (%rax,%rbp,8)
        movq    40(%rsi), %rbp
        addq    $1, (%rdx,%rbp,8)
        movq    48(%rsi), %rbp
        addq    $1, (%rcx,%rbp,8)
        movq    56(%rsi), %rbp
        addq    $1, (%rdi,%rbp,8)
        addq    $64, %rsi
        subq    $8, %r12
        cmpq    $8, %r12
        jge     .Lloop

        /* trailing elements: they go into copy 0 */
.Ltail:
        testq   %r12, %r12
        jz      .Lmerge
.Ltailloop:
        movq    (%rsi), %rbp
        addq    $1, (%r8,%rbp,8)
        addq    $8, %rsi
        subq    $1, %r12
        jnz     .Ltailloop

        /* --------------- merge the private copies ---------------- */
.Lmerge:
        cmpq    %r14, %r15
        je      .Ldone                  /* plain path: already done */
        testq   %r13, %r13
        jz      .Ldone

        /* copy block 0 into hist */
        movq    %r15, %rsi
        movq    %r14, %rdi
        movq    %r13, %rcx
.Lm0:
        movq    (%rsi), %rax
        movq    %rax, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        subq    $1, %rcx
        jnz     .Lm0

        /* add blocks 1..7 into hist (the blocks are contiguous,
           so %rsi keeps running through them) */
        movq    $7, %rbp
.Lmc:
        movq    %r14, %rdi
        movq    %r13, %rcx
.Lmci:
        movq    (%rsi), %rax
        addq    %rax, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        subq    $1, %rcx
        jnz     .Lmci
        subq    $1, %rbp
        jnz     .Lmc

.Ldone:
        movq    %rbx, %rsp              /* restore the stack */
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
