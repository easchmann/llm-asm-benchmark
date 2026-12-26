# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 ABI:  %rdi = n, %rsi = data, %rdx = nbins, %rcx = hist
#
# System V AMD64 ABI:  %rdi = n, %rsi = data, %rdx = nbins, %rcx = hist
# Every register used is caller-saved; no stack frame is created.

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:

        # Save n in an unusual way: tail count = n & 7, batches = n >> 3.
        movq    %rdi, %r11
        andq    $7, %r11              # r11 = n & 7   (tail elements)
        movq    %rcx, %r8             # r8  = hist (base for the indexed increments)

        /* --------------------------------------------------------------
           1) hist[0 .. nbins-1] = 0   (contents are undefined on entry)
           -------------------------------------------------------------- */
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %rdx, %rax            # rax = bins still to zero
        movq    %rcx, %r10            # r10 = store pointer
        .p2align 4
.Lzero8:
        cmpq    $8, %rax
        jb      .Lzero4
        vmovdqu %ymm0, (%r10)         # 4 longs
        vmovdqu %ymm0, 32(%r10)       # 4 longs
        addq    $64, %r10
        subq    $8, %rax
        jmp     .Lzero8
.Lzero4:
        cmpq    $4, %rax
        jb      .Lzero_tail
        vmovdqu %ymm0, (%r10)         # exactly 4 longs
        addq    $32, %r10
        subq    $4, %rax
.Lzero_tail:
        testq   %rax, %rax
        jz      .Lcount
.Lzero_tail_loop:
        movq    $0, (%r10)            # last 1..3 longs
        addq    $8, %r10
        decq    %rax
        jnz     .Lzero_tail_loop

        /* --------------------------------------------------------------
           2) count the data, 8 elements per iteration
           -------------------------------------------------------------- */
.Lcount:
        movq    %rdi, %r9
        shrq    $3, %r9               # r9 = n >> 3 (number of 8-element batches)
        testq   %r9, %r9
        jz      .Ltail
        .p2align 4
.Lloop:
        movq    (%rsi), %rax          # load the values first ...
        movq    8(%rsi), %rcx
        movq    16(%rsi), %rdx
        movq    24(%rsi), %rdi
        incq    (%r8,%rax,8)          # ... then fire independent increments
        incq    (%r8,%rcx,8)
        incq    (%r8,%rdx,8)
        incq    (%r8,%rdi,8)

        movq    32(%rsi), %rax
        movq    40(%rsi), %rcx
        movq    48(%rsi), %rdx
        movq    56(%rsi), %rdi
        incq    (%r8,%rax,8)
        incq    (%r8,%rcx,8)
        incq    (%r8,%rdx,8)
        incq    (%r8,%rdi,8)

        addq    $64, %rsi
        decq    %r9
        jnz     .Lloop

        /* --------------------------------------------------------------
           3) remaining n & 7 elements
           -------------------------------------------------------------- */
.Ltail:
        testq   %r11, %r11
        jz      .Ldone
.Ltail_loop:
        movq    (%rsi), %rax
        incq    (%r8,%rax,8)
        addq    $8, %rsi
        decq    %r11
        jnz     .Ltail_loop

.Ldone:
        vzeroupper                    # clean upper YMM state for the caller
        ret
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
