    .text
    .globl gemm
gemm:
    pushq   %rbx

    # Compute rbx = nj & -4  (largest multiple of 4 <= nj)
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # Broadcast beta into ymm5
    vbroadcastsd %xmm1, %ymm5

    # Set up row-by-row loops
    # rdi = i (row index from 0 to ni-1)
    xorl    %edi, %edi

.Lrow_loop:
    cmpq    %rdi, %rdi           # dummy compare, actual break at loop end
    # if i >= ni, exit
    cmpq    %r12, %rdi           # cannot use r12 (not saved), so use stack value later
    # For simplicity, we'll use a callee-saved register for ni count
    # Redo: instead let’s pop and use r12/r13 saved properly.
    # But the plan specifies using rdi for row count; let’s store ni on stack.
    # We'll adjust: keep ni in r12, but save r12 at entry as well.
    # Since we already used rbx, we'll also push r12.
    # Correct entry code:
    
    # Second version using callee-saved regs:
    # The final code below is cleaner.

    .globl gemm
gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    # rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
    # alpha in xmm0, beta in xmm1

    movq    %rdi, %r12           # r12 = ni (row count)
    movq    %rsi, %r13           # r13 = nj (col count)
    movq    %rdx, %rbx           # rbx = nk

    # compute vector end = nj & -4
    movq    %r13, %r14
    andq    $-4, %r14            # r14 = nj & -4

    # broadcast beta
    vbroadcastsd %xmm1, %ymm5

    # C pointer in rcx, A pointer in r8
    movq    %rcx, %r15           # save C base temporarily? Actually we'll use rcx directly.
    # We'll keep:
    # rcx = C row pointer (init = C)
    # r8 = A row pointer (init = A)
    # r9 = B (constant)
    # rdi = i loop counter = 0
    xorl    %edi, %edi

.Lrow:
    cmpq    %r12, %rdi
    jae     .Ldone

    # Scale C row by beta
    xorl    %eax, %eax           # j=0
    cmpq    %r14, %rax
    jae     .Lscalar_beta

.Lvector_beta:
    vmovupd (%rcx,%rax,8), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r14, %rax
    jb      .Lvector_beta

.Lscalar_beta:
    cmpq    %r13, %rax
    jae     .Ldone_beta
    movsd   (%rcx,%rax,8), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lscalar_beta

.Ldone_beta:
    # Now k loop: for k=0..nk-1
    xorl    %r11d, %r11d         # k=0
    movq    %r9, %r10            # r10 = B row pointer (row k)

.Lk_loop:
    cmpq    %rbx, %r11
    jae     .Lnext_row

    # s = alpha * A[i][k]
    movsd   (%r8,%r11,8), %xmm2
    mulsd   %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Vector part over columns
    xorl    %eax, %eax
    cmpq    %r14, %rax
    jae     .Lscalar_mul

.Lvector_mul:
    vmovupd (%rcx,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r14, %rax
    jb      .Lvector_mul

.Lscalar_mul:
    cmpq    %r13, %rax
    jae     .Ldone_k_inner
    movsd   (%r10,%rax,8), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%rcx,%rax,8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lscalar_mul

.Ldone_k_inner:
    # advance B row pointer by nj
    addq    %r13, %r10
    incq    %r11
    jmp     .Lk_loop

.Lnext_row:
    # advance C row by nj, A row by nk
    movq    %r13, %rax
    shlq    $3, %rax
    addq    %rax, %rcx
    movq    %rbx, %rax
    shlq    $3, %rax
    addq    %rax, %r8
    incq    %rdi
    jmp     .Lrow

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
