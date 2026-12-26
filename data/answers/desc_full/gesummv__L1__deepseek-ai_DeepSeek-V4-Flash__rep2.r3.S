    .text
    .globl gesummv
    .type gesummv, @function

# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
# System V AMD64: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y

gesummv:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save alpha and beta in callee-saved registers
    movsd   %xmm0, %xmm14
    movsd   %xmm1, %xmm15

    movq    %rdi, %r11            # n
    xorl    %r10d, %r10d          # row i = 0

.row_loop:
    # Compute row offset: i * n * 8
    movq    %r10, %rax
    imulq   %r11, %rax
    leaq    (%rsi,%rax,8), %r12   # &A[i][0]
    leaq    (%rdx,%rax,8), %r13   # &B[i][0]

    # Initialize accumulators:
    vxorpd  %ymm0, %ymm0, %ymm0   # sum_A
    vxorpd  %ymm1, %ymm1, %ymm1   # sum_B

    # Process main 4-element chunks
    movq    %r11, %r14
    andq    $-4, %r14             # n4 = n - (n%4)
    xorl    %ebx, %ebx            # j = 0

    cmpq    $4, %r11
    jl      .tail_loop

.chunk_loop:
    cmpq    %r14, %rbx
    jge     .end_chunks

    # Load 4 elements from A, B, and x
    vmovupd (%r12,%rbx,8), %ymm2  # A[i][j..j+3]
    vmovupd (%r13,%rbx,8), %ymm3  # B[i][j..j+3]
    vmovupd (%r8,%rbx,8), %ymm4   # x[j..j+3]

    vmulpd  %ymm2, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    addq    $4, %rbx
    jmp     .chunk_loop

.end_chunks:
    # Reduce sum_A (ymm0) to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vpermilpd $0x01, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0   # now xmm0 has scalar sum_A

    # Reduce sum_B (ymm1) to scalar in xmm1
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vpermilpd $0x01, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1   # now xmm1 has scalar sum_B

    # Handle tail elements (n % 4)
    movq    %r11, %r15
    andq    $3, %r15              # tail count = n % 4
    jz      .have_sums

.tail_loop:
    vmovsd  (%r12,%rbx,8), %xmm2  # A[i][j]
    vmovsd  (%r13,%rbx,8), %xmm3  # B[i][j]
    vmovsd  (%r8,%rbx,8), %xmm4   # x[j]

    vmulsd  %xmm2, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    incq    %rbx
    decq    %r15
    jnz     .tail_loop

.have_sums:
    vzeroupper

    # Now xmm0 = sum_A, xmm1 = sum_B
    # Store tmp[i] = sum_A
    movsd   %xmm0, (%rcx,%r10,8)

    # Compute y[i] = alpha * sum_A + beta * sum_B
    vmulsd  %xmm14, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0

    movsd   %xmm0, (%r9,%r10,8)

    incq    %r10
    cmpq    %r11, %r10
    jl      .row_loop

    # Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
