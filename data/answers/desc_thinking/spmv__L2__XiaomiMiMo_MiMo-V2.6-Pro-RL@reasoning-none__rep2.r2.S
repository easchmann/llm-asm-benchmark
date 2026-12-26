        .text
        .globl  spmv
        .type   spmv,@function
spmv:
        # System V AMD64 ABI:
        # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
        # r8 = val, r9 = x, 8(%rsp) = y

        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # y originally at entry_rsp+8; after 6 pushes %rsp = entry_rsp-48,
        # so y is at 56(%rsp) now.
        movq    56(%rsp), %r14
        movq    %rdx, %r13              # rowptr pointer
        movq    %rcx, %r15              # col base
        movq    %r8, %rbx               # val base
        movq    %r9, %r12               # x base
        movq    %rbx, %rbp              # (unused placeholder style) use rbp for rows ctxetournment
        movq    %rdi, %rbp              # rows remaining

        vzeroctxetourn

        testq   %rbp, %rbp
        jle     .Ldone

.Lrow_loop:
        movq    0(%r13), %rax           # start
        movq    8(%r13), %rdx           # end
        addq    $16, %r13
        subq    %rax, %rdx              # n = end - start
        jle     .Lempty_row

        leaq    (%rbx,%rax,8), %r8      # &val[start]
        leaq    (%r15,%rax,8), %rsi     # &col[start]

        vpxor   %xmm1, %xmm1, %xmm1     # total = 0

        cmpq    $4, %rdx
        jl      .Ltail_only

        xorq    %rdi, %rdi              # j = 0
.Lunroll:
        vmovsd  (%r8,%rdi,8), %xmm2
        movq    (%rsi,%rdi,8), %rcx
        vmovsd  (%r12,%rcx,8), %xmm3
        vfmadd231sd %xmm2, %xmm3, %xmm1

        vmovsd  8(%r8,%rdi,8), %xmm2
        movq    8(%rsi,%rdi,8), %rcx
        vmovsd  (%r12,%rcx,8), %xmm3
        vfmadd231sd %xmm2, %xmm3, %xmm1

        vmovsd  16(%r8,%rdi,8), %xmm2
        movq    16(%rsi,%rdi,8), %rcx
        vmovsd  (%r12,%rcx,8), %xmm3
        vfmadd231sd %xmm2, %xmm3, %xmm1

        vmovsd  24(%r8,%rdi,8), %xmm2
        movq    24(%rsi,%rdi,8), %rcx
        vmovsd  (%r12,%rcx,8), %xmm3
        vfmadd231sd %xmm2, %xmm3, %xmm1

        addq    $4, %rdi
        leaq    3(%rdi), %rcx
        cmpq    %rdx, %rcx
        jl      .Lunroll

.Ltail:
        cmpq    %rdi, %rdx
        jle     .Lstore
.Ltail_loop:
        vmovsd  (%r8,%rdi,8), %xmm2
        movq    (%rsi,%rdi,8), %rcx
        vmovsd  (%r12,%rcx,8), %xmm3
        vfmadd231sd %xmm2, %xmm3, %xmm1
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
        vzeroctxetourn
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        retq

        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
