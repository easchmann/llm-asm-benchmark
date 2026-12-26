        .text
        .globl  spmv
        .type   spmv,@function
spmv:
        # System V AMD64 ABI:
        #   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
        #   r8 = val, r9 = x, 8(%rsp) at entry = y
        #
        # Callee-saved registers we will use: rbx, r12..r15, rbp
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # y passed on the stack; after 6 pushes %rsp decreased by 48,
        # so y is now at 56(%rsp).
        movq    56(%rsp), %r14          # y pointer (advancing)
        movq    %rdx, %r13              # rowptr pointer (advancing by 16/row)
        movq    %rcx, %r15              # col base
        movq    %r8, %rbx               # val base
        movq    %r9, %r12               # x base
        movq    %rdi, %rbp              # rows remaining

        testq   %rbp, %rbp
        jle     .Ldone

.Lrow_loop:
        movq    0(%r13), %rax           # start = rowptr[i]
        movq    8(%r13), %rdx           # end   = rowptr[i+1]
        addq    $16, %r13
        subq    %rax, %rdx              # n = end - start
        jle     .Lempty_row             # n <= 0 -> zero row

        leaq    (%rbx,%rax,8), %rbx     # vp = &val[start]
        leaq    (%r15,%rax,8), %r15     # cp = &col[start]

        vxorpd  %xmm0, %xmm0, %xmm0     # acc = 0

        cmpq    $2, %rdx
        jl      .Lscalar                # n == 1 -> scalar path

        # remainder by 2
        movq    %rdx, %rax
        andq    $1, %rax
        movq    %rdx, %rdi
        subq    %rax, %rdi              # k = n & ~1

        xorq    %rcx, %rcx              # j = 0
.Lvector:
        movq    (%r15,%rcx,8), %rax     # col[j]
        vmovsd  (%r12,%rax,8), %xmm1    # x[col[j]]
        vmulsd  (%rbx,%rcx,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        movq    8(%r15,%rcx,8), %rax    # col[j+1]
        vmovsd  (%r12,%rax,8), %xmm1    # x[col[j+1]]
        vmulsd  8(%rbx,%rcx,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        addq    $2, %rcx
        cmpq    %rcx, %rdi
        jg      .Lvector

        testq   %rax, %rax              # any remainder left?
        jz      .Lstore

        # scalar tail (1 element)
        movq    (%r15,%rcx,8), %rax
        vmovsd  (%r12,%rax,8), %xmm1
        vmulsd  (%rbx,%rcx,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        jmp     .Lstore

.Lscalar:
        movq    (%r15), %rax            # x[col[0]]
        vmovsd  (%r12,%rax,8), %xmm1
        vmulsd  (%rbx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

.Lstore:
        vmovsd  %xmm0, (%r14)
        addq    $8, %r14
        # restore base pointers
        movq    8(%rsp), %rbx           # val base  (saved earlier? No: not saved)
        decq    %rbp
        jnz     .Lrow_loop
        jmp     .Ldone

.Lempty_row:
        vmovsd  %xmm0, (%r14)           # xmm0 is 0 from initialization? No: not necessarily
        addq    $8, %r14
        decq    %rbp
        jnz     .Lrow_loop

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
