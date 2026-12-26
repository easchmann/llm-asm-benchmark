        .text
        .p2align 4
        .globl tri_left_apply
        .type tri_left_apply, @function

tri_left_apply:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # Save arguments in callee-saved registers.
        # rdi = X, rsi = cols, rdx = L, xmm0 = factor, rcx = dim.
        movq    %rdi, %r12              # X base
        movq    %rdx, %r13              # L base
        movq    %rcx, %r14              # dim
        movq    %rsi, %r15              # cols
        leaq    (,%rcx,8), %rbp         # X column stride in bytes

        # Compute output rows in increasing order.  Output row i depends only
        # on old rows i..dim-1, so overwriting row i cannot damage later work.
        xorl    %ebx, %ebx              # i = 0

.Lrow_loop:
        # L column i, starting at its first strictly lower entry:
        # L + (i*dim + i + 1) * sizeof(double).
        movq    %rbx, %rax
        imulq   %r14, %rax
        leaq    1(%rax,%rbx), %rax
        leaq    (%r13,%rax,8), %r10     # row-constant L pointer

        movq    %r14, %rsi
        subq    %rbx, %rsi
        decq    %rsi                    # number of strictly lower entries

        leaq    (%r12,%rbx,8), %r11     # &X[0*dim + i]
        movq    %r15, %r9               # columns remaining

.Lcolumn_loop:
        # Unit diagonal: initialize the dot product with X(i,j).
        vmovsd  (%r11), %xmm1

        movq    %rsi, %rax              # strict-dot length
        movq    %r10, %r8               # current L pointer
        leaq    8(%r11), %rdi           # &X[i+1] in this column

        cmpq    $4, %rax
        jae     .Lvector_begin

        # Scalar path for lengths zero through three.
        testq   %rax, %rax
        jz      .Ldot_finished

.Lshort_loop:
        vmovsd  (%r8), %xmm3
        vmulsd  (%rdi), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        addq    $8, %r8
        addq    $8, %rdi
        decq    %rax
        jnz     .Lshort_loop
        jmp     .Ldot_finished

.Lvector_begin:
        vxorpd  %ymm2, %ymm2, %ymm2      # four partial sums

.Lvector_loop:
        vmovupd (%r8), %ymm3
        vmovupd (%rdi), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2

        addq    $32, %r8
        addq    $32, %rdi
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lvector_loop

        # Up to three remaining scalar products.
        testq   %rax, %rax
        jz      .Lreduce_vector

.Lvector_tail:
        vmovsd  (%r8), %xmm3
        vmulsd  (%rdi), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        addq    $8, %r8
        addq    $8, %rdi
        decq    %rax
        jnz     .Lvector_tail

.Lreduce_vector:
        # Horizontally sum the four vector accumulators.
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1

.Ldot_finished:
        vmulsd  %xmm0, %xmm1, %xmm1     # apply factor
        vmovsd  %xmm1, (%r11)

        addq    %rbp, %r11              # next X column, same row
        decq    %r9
        jnz     .Lcolumn_loop

        incq    %rbx
        cmpq    %r14, %rbx
        jb      .Lrow_loop

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size tri_left_apply, .-tri_left_apply
        .section .note.GNU-stack,"",@progbits
