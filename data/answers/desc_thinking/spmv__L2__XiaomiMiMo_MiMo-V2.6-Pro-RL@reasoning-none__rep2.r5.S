        .text
        .globl  spmv
        .type   spmv,@function
spmv:
        # System V AMD64 ABI:
        #   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
        #   r8 = val, r9 = x,  8(%rsp) at entry = y
        #
        # Callee-saved registers used: rbx, r12..r15, rbp
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %r13              # rowptr base (fixed)
        movq    %rcx, %r15              # col base
        movq    %r8, %rbx               # val base
        movq    %r9, %r12               # x base
        movq    %rdi, %rbp              # nrows

        movq    %rbp, %rax
        decq    %rax                    # rax = nrows - 1
        testq   %rax, %rax
        js      .Ldone                  # nrows == 0 (shouldn't happen)
        cmovg   %rdx, %rdx              # no-op
        # end index of last row = rowptr[nrows-1] is what we need later,
        # but we will just compute per-row end from rowptr[i+1].

        movq    %rbp, %rcx
        testq   %rcx, %rcx
        jle     .Ldone

        movq    %rsp, %rax
        addq    $56, %rax               # location of y (after 6 pushes)
        movq    (%rax), %r14            # y pointer

        xorq    %rdi, %rdi              # i = 0

.Lrow_loop:
        movq    0(%r13,%rdi,8), %rax    # rax = rowptr[i]   (start)
        movq    8(%r13,%rdi,8), %rdx    # rdx = rowptr[i+1] (end)
        subq    %rax, %rdx              # rdx = n = end - start

        vxorpd  %xmm0, %xmm0, %xmm0     # acc = 0.0

        testq   %rdx, %rdx
        jle     .Lstore                 # empty row -> write 0

        # pointers for this row
        leaq    (%r15,%rax,8), %rsi     # cp = &col[start]
        leaq    (%rbx,%rax,8), %r8      # vp = &val[start]

        movq    %rdx, %rax
        cmpq    $2, %rdx
        jb      .Lsingle                # n == 1

        # main loop: process 2 elements per iteration
        movq    %rdx, %r9
        andq    $1, %r9
        subq    %r9, %rdx               # rdx = n & ~1  (multiple of 2)
        xorq    %r10, %r10              # j = 0

.Lvec:
        movq    (%rsi,%r10,8), %rax     # col[j]
        vmovsd  (%r12,%rax,8), %xmm1    # x[col[j]]
        vmulsd  (%r8,%r10,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        movq    8(%rsi,%r10,8), %rax    # col[j+1]
        vmovsd  (%r12,%rax,8), %xmm1    # x[col[j+1]]
        vmulsd  8(%r8,%r10,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        addq    $2, %r10
        cmpq    %r10, %rdx
        jg      .Lvec

        testq   %r9, %r9
        jz      .Lstore                 # no remainder

        # scalar tail
        movq    (%rsi,%r10,8), %rax
        vmovsd  (%r12,%rax,8), %xmm1
        vmulsd  (%r8,%r10,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        jmp     .Lstore

.Lsingle:
        movq    (%rsi), %rax
        vmovsd  (%r12,%rax,8), %xmm1
        vmulsd  (%r8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

.Lstore:
        vmovsd  %xmm0, (%r14)           # y[i] = acc
        addq    $8, %r14
        incq    %rdi
        cmpq    %rdi, %rcx              # rcx = nrows
        jg      .Lrow_loop

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        retq

        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
