    .text
    .globl  trmm
    .type   trmm, @function
    .p2align 4
trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r14
    pushq   %r15

    # r12 = m, rbx = 8*m (A row stride)
    movq    %rdi, %r12
    movq    %rdi, %rbx
    shlq    $3, %rbx

    # rbp = 8*n (B row stride), r11 = vectorized row prefix in bytes
    movq    %rsi, %rbp
    shlq    $3, %rbp
    movq    %rbp, %r11
    andq    $-32, %r11

    # Keep alpha broadcast in ymm0; xmm0's low lane also remains alpha.
    vbroadcastsd %xmm0, %ymm0

    # r14 = &A[1,0] for row zero (never dereferenced when m == 1).
    leaq    (%rdx,%rbx), %r14
    movq    %rcx, %r15             # r15 = address of B row i
    xorl    %edi, %edi             # rdi = i = 0

.Lrow_begin:
    xorl    %r10d, %r10d           # r10 = current column byte offset

.Lvector_columns:
    cmpq    %r11, %r10
    jae     .Lscalar_columns

    # Accumulator starts with the original four values of B[i,j..j+3].
    vmovupd (%r15,%r10), %ymm2

    # Scan A[k,i] and B[k,j..j+3], beginning with k = i+1.
    movq    %r14, %r8
    leaq    (%r15,%rbp), %r9
    addq    %r10, %r9
    leaq    1(%rdi), %rsi
    cmpq    %r12, %rsi
    jae     .Lvector_scale

.Lvector_sum:
    vbroadcastsd (%r8), %ymm1
    vmovupd (%r9), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    %rbx, %r8
    addq    %rbp, %r9
    incq    %rsi
    cmpq    %r12, %rsi
    jb      .Lvector_sum

.Lvector_scale:
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r15,%r10)
    addq    $32, %r10
    jmp     .Lvector_columns

.Lscalar_columns:
    cmpq    %rbp, %r10
    jae     .Lrow_finished

    vmovsd  (%r15,%r10), %xmm2

    movq    %r14, %r8
    leaq    (%r15,%rbp), %r9
    addq    %r10, %r9
    leaq    1(%rdi), %rsi
    cmpq    %r12, %rsi
    jae     .Lscalar_scale

.Lscalar_sum:
    vmovsd  (%r8), %xmm1
    vmovsd  (%r9), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    addq    %rbx, %r8
    addq    %rbp, %r9
    incq    %rsi
    cmpq    %r12, %rsi
    jb      .Lscalar_sum

.Lscalar_scale:
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r15,%r10)
    addq    $8, %r10
    jmp     .Lscalar_columns

.Lrow_finished:
    incq    %rdi
    cmpq    %r12, %rdi
    jae     .Ldone

    # Advance to B row i+1 and to the first needed A coefficient for it.
    addq    %rbp, %r15
    addq    %rbx, %r14
    addq    $8, %r14
    jmp     .Lrow_begin

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
