        .text
        .globl  spmv
        .type   spmv,@function
spmv:
        # System V AMD64 ABI arguments:
        #   rdi = nrows
        #   rsi = ncols
        #   rdx = rowptr
        #   rcx = col
        #   r8  = val
        #   r9  = x
        #   8(%rsp) = y   (upon entry, before any pushes)

        # Save callee-saved registers we'll use: rbx, r12, r13, r14, r15, rbp
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # After 6 pushes (%rsp is 48 less than entry rsp), y is at
        # entry_rsp + 8 = (%rsp) + 48 + 8 = 56(%rsp).
        movq    56(%rsp), %r14          # r14 = y (output pointer)
        movq    %rdx, %r13              # r13 = rowptr (advancing)
        movq    %rcx, %r15              # r15 = col (base)
        movq    %r8,  %rbx              # rbx = val (base)
        movq    %r9,  %r12              # r12 = x (base)
        movq    %rdi, %rbp              # rbp = rows remaining

        vzeroupper

        # If nrows <= 0, finish
        testq   %rbp, %rbp
        jle     .Ldone

.Lrow_loop:
        movq    0(%r13), %rax           # start = rowptr[i]
        movq    8(%r13), %rdx           # end   = rowptr[i+1]
        addq    $16, %r13               # advance rowptr pointer to next row's
                                        # (we stored both rowptr[i] and rowptr[i+1])
        subq    %rax, %rdx              # n = end - start
        jle     .Lempty_row

        # Base pointers for this row
        leaq    (%rbx,%rax,8), %r8      # r8 = &val[start]
        leaq    (%r15,%rax,8), %rsi     # rsi = &col[start]

        # total = 0.0
        vpxor   %xmm1, %xmm1, %xmm1

        # Process 4 chunks at a time
        cmpq    $4, %rdx
        jl      .Ltail_only

        xorq    %rdi, %rdi             # j = 0 (we'll use rdi as j; nrows's already saved)
.Lunroll:
        vmovsd  (%r8,%rdi,8), %xmm2
        movq    (%rsi,%rdi,8), %rcx
        vfmadd231sd %xmm2, (%r12,%rcx,8), %xmm1

        vmovsd  8(%r8,%rdi,8), %xmm2
        movq    8(%rsi,%rdi,8), %rcx
        vfmadd231sd %xmm2, (%r12,%rcx,8), %xmm1

        vmovsd  16(%r8,%rdi,8), %xmm2
        movq    16(%rsi,%rdi,8), %rcx
        vfmadd231sd %xmm2, (%r12,%rcx,8), %xmm1

        vmovsd  24(%r8,%rdi,8), %xmm2
        movq    24(%rsi,%rdi,8), %rcx
        vfmadd231sd %xmm2, (%r12,%rcx,8), %xmm1

        addq    $4, %rdi
        leaq    3(%rdi), %rcx           # rcx = j + 3 (last index to process)
        cmpq    %rdx, %rcx
        jl      .Lunroll

        # Done with unroll iterations; handle tail
.Ltail:
        cmpq    %rdi, %rdx
        jle     .Lstore
.Ltail_loop:
        vmovsd  (%r8,%rdi,8), %xmm2
        movq    (%rsi,%rdi,8), %rcx
        vfmadd231sd %xmm2, (%r12,%rcx,8), %xmm1
        incq    %rdi
        cmpq    %rdi, %rdx
        jg      .Ltail_loop
        jmp     .Lstore

.Ltail_only:
        xorq    %rdi, %rdi
        jmp     .Ltail

.Lstore:
        vmovsd  %xmm1, (%r14)
        addq    $8, %r14
        decq    %rbp
        jnz     .Lrow_loop
        jmp     .Ldone

.Lempty_row:
        vpxor   %xmm1, %xmm1, %xmm1
        vmovsd  %xmm1, (%r14)
        addq    $8, %r14
        decq    %rbp
        jnz     .Lrow_loop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        retq

        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
