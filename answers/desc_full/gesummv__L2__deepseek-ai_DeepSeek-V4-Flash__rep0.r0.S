.globl gesummv
.text

gesummv:
    # System V AMD64 calling convention:
    # rdi = n, rsi = alpha, rdx = beta
    # rcx = A, r8 = B, r9 = tmp
    # stack: x (at 8(%rsp)), y (at 16(%rsp))

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Load x and y pointers from stack
    movq    16(%rbp), %r10        # r10 = x
    movq    24(%rbp), %r11        # r11 = y

    # n in rdi
    movq    %rdi, %r12            # r12 = n
    movsd   %xmm0, %xmm8          # save alpha
    movsd   %xmm1, %xmm9          # save beta

    # Compute tmp = A*x  (using AVX2 for 4 doubles at a time)
    xorq    %r13, %r13            # i = 0
outer_loop:
    cmpq    %r12, %r13
    jge     inner_done

    vxorpd  %ymm0, %ymm0, %ymm0   # sum = 0.0
    xorq    %r14, %r14            # j = 0

inner_loop:
    cmpq    %r12, %r14
    jge     finish_inner

    # Load A[i*n + j] and x[j]
    movq    %r13, %rax            # i
    imulq   %r12, %rax            # i*n
    addq    %r14, %rax            # i*n + j

    # Check if we can use AVX2 (j+4 <= n)
    leaq    4(%r14), %r15
    cmpq    %r12, %r15
    jg      scalar_inner

    vmovupd (%rcx,%rax,8), %ymm1   # A[i,j..j+3]
    vmovupd (%r10,%r14,8), %ymm2   # x[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %r14
    jmp     inner_loop

scalar_inner:
    movsd   (%rcx,%rax,8), %xmm1
    movsd   (%r10,%r14,8), %xmm2
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r14
    jmp     inner_loop

finish_inner:
    # Store sum to tmp[i]
    vmovupd %ymm0, (%r9,%r13,8)
    # Clear upper part of ymm0 to use xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%r13,8)

    incq    %r13
    jmp     outer_loop

inner_done:
    # Now compute y = alpha * tmp + beta * (B*x)
    # We'll compute B*x directly into y
    xorq    %r13, %r13            # i = 0

y_outer:
    cmpq    %r12, %r13
    jge     done

    vxorpd  %ymm0, %ymm0, %ymm0   # sum = 0.0
    xorq    %r14, %r14            # j = 0

y_inner:
    cmpq    %r12, %r14
    jge     y_finish_inner

    # Compute B[i*n + j]
    movq    %r13, %rax
    imulq   %r12, %rax
    addq    %r14, %rax

    leaq    4(%r14), %r15
    cmpq    %r12, %r15
    jg      y_scalar

    vmovupd (%r8,%rax,8), %ymm1   # B[i,j..j+3]
    vmovupd (%r10,%r14,8), %ymm2   # x[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %r14
    jmp     y_inner

y_scalar:
    movsd   (%r8,%rax,8), %xmm1
    movsd   (%r10,%r14,8), %xmm2
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r14
    jmp     y_inner

y_finish_inner:
    # Reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Multiply by beta
    vmulsd  %xmm9, %xmm0, %xmm0

    # Load tmp[i] and multiply by alpha
    movsd   (%r9,%r13,8), %xmm1
    vmulsd  %xmm8, %xmm1, %xmm1

    # Add to get final y[i]
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, (%r11,%r13,8)

    incq    %r13
    jmp     y_outer

done:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
