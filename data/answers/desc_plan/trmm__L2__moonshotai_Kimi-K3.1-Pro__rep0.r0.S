    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments and preserve alpha before xmm0 is reused.
    movq    %rdi, %r12              # r12 = m
    movq    %rsi, %r13              # r13 = n
    movq    %rdx, %r14              # r14 = A
    movq    %rcx, %r15              # r15 = B
    vmovapd %xmm0, %xmm14           # scalar alpha
    vbroadcastsd %xmm0, %ymm15      # four copies of alpha

    leaq    0(,%r12,8), %rbp        # A row stride: 8*m
    leaq    0(,%r13,8), %rdi        # B row stride: 8*n

    # Byte length of the four-column vectorized portion of a B row.
    movq    %r13, %rax
    andq    $-4, %rax
    salq    $3, %rax
    movq    %rax, %rsi              # rsi = 8*(n & ~3)

    xorl    %ebx, %ebx              # i = 0
    movq    %r15, %rcx              # current output row: B + i*n

.Louter_row:
    leaq    1(%rbx), %r8            # k = i + 1
    cmpq    %r12, %r8
    je      .Lscale_row             # no source rows for the final row

    # rdx = &A[i+1,i], and r9 = &B[i+1,0].
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    leaq    (%r14,%rax,8), %rdx
    leaq    (%rcx,%rdi), %r9

.Lk_loop:
    vbroadcastsd (%rdx), %ymm0      # A[k,i]
    xorl    %r10d, %r10d            # byte offset within the row

.Lupdate_vector_loop:
    cmpq    %rsi, %r10
    jae     .Lupdate_scalar_loop

    vmovupd (%rcx,%r10), %ymm1
    vmovupd (%r9,%r10), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%r10)

    addq    $32, %r10
    jmp     .Lupdate_vector_loop

.Lupdate_scalar_loop:
    cmpq    %rdi, %r10
    jae     .Lfinish_k

    vmovsd  (%rcx,%r10), %xmm1
    vmovsd  (%r9,%r10), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%r10)

    addq    $8, %r10
    jmp     .Lupdate_scalar_loop

.Lfinish_k:
    addq    %rbp, %rdx              # advance to A[k+1,i]
    addq    %rdi, %r9               # advance to B row k+1
    incq    %r8
    cmpq    %r12, %r8
    jb      .Lk_loop

.Lscale_row:
    xorl    %r10d, %r10d

.Lscale_vector_loop:
    cmpq    %rsi, %r10
    jae     .Lscale_scalar_loop

    vmovupd (%rcx,%r10), %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%r10)

    addq    $32, %r10
    jmp     .Lscale_vector_loop

.Lscale_scalar_loop:
    cmpq    %rdi, %r10
    jae     .Lrow_done

    vmovsd  (%rcx,%r10), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%r10)

    addq    $8, %r10
    jmp     .Lscale_scalar_loop

.Lrow_done:
    addq    %rdi, %rcx              # next output row
    incq    %rbx
    cmpq    %r12, %rbx
    jb      .Louter_row

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
