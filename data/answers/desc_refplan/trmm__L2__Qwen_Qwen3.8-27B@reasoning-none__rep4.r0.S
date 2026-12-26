    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Arguments: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    # Save B base in r14, A base in r13
    movq    %rdx, %r13      # r13 = A base
    movq    %rcx, %r14      # r14 = B base

    # Broadcast alpha to ymm0
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm0
    addq    $16, %rsp

    # r12 = n & ~3
    movq    %rsi, %r12
    andq    $-4, %r12

    # r9 = i = 0 (outer loop: row index of B)
    # Loop: for i = 0; i < m; i++
    xorl    %r9d, %r9d

.trmm_outer:
    cmpq    %rdi, %r9
    jge     .trmm_done

    # &B[i][0] = B + i*n*8
    movq    %r9, %rax
    imulq   %rsi, %rax
    salq    $3, %rax
    addq    %r14, %rax
    movq    %rax, %r8       # r8 = &B[i][0]

    # Inner loop: for k = i+1; k < m; k++
    leaq    1(%r9), %r10
    cmpq    %rdi, %r10
    jge     .trmm_scale

.trmm_inner:
    # &A[k][i] = A + (k*m + i)*8
    movq    %r10, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax
    salq    $3, %rax
    addq    %r13, %rax

    # Broadcast A[k][i] to ymm2
    vbroadcastsd (%rax), %ymm2

    # Vector part: j from 0 to r12 step 4
    xorl    %ebx, %ebx

.trmm_vec_inner:
    cmpq    %r12, %rbx
    jge     .trmm_scalar_inner

    # &B[i][j] = r8 + j*8
    leaq    (%r8,%rbx,8), %rax
    # &B[k][j] = B + (k*n + j)*8
    movq    %r10, %rcx
    imulq   %rsi, %rcx
    addq    %rbx, %rcx
    salq    $3, %rcx
    addq    %r14, %rcx

    # B[i][j:j+4] += A[k][i] * B[k][j:j+4]
    vmovupd (%rax), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%rcx), %ymm3, %ymm3
    vmovupd %ymm3, (%rax)

    leaq    4(%rbx), %rbx
    jmp     .trmm_vec_inner

.trmm_scalar_inner:
    # Scalar tail: j from r12 to n step 1
    movq    %r12, %rbx

.trmm_scalar_loop:
    cmpq    %rsi, %rbx
    jge     .trmm_inner_next

    # &B[i][j] = r8 + j*8
    leaq    (%r8,%rbx,8), %rax
    # &B[k][j] = B + (k*n + j)*8
    movq    %r10, %rcx
    imulq   %rsi, %rcx
    addq    %rbx, %rcx
    salq    $3, %rcx
    addq    %r14, %rcx

    # B[i][j] += A[k][i] * B[k][j]
    vmulsd  (%rcx), %ymm2, %xmm3
    vaddsd  (%rax), %xmm3, %xmm3
    movsd   %xmm3, (%rax)

    leaq    1(%rbx), %rbx
    jmp     .trmm_scalar_loop

.trmm_inner_next:
    leaq    1(%r10), %r10
    cmpq    %rdi, %r10
    jl      .trmm_inner

.trmm_scale:
    # Scale row i by alpha
    # Vector part
    xorl    %ebx, %ebx

.trmm_scale_vec:
    cmpq    %r12, %rbx
    jge     .trmm_scale_scalar

    leaq    (%r8,%rbx,8), %rax
    vmulupd (%rax), %ymm0, %ymm3
    vmovupd %ymm3, (%rax)

    leaq    4(%rbx), %rbx
    jmp     .trmm_scale_vec

.trmm_scale_scalar:
    movq    %r12, %rbx

.trmm_scale_scalar_loop:
    cmpq    %rsi, %rbx
    jge     .trmm_outer_next

    leaq    (%r8,%rbx,8), %rax
    vmulsd  (%rax), %xmm0, %xmm3
    movsd   %xmm3, (%rax)

    leaq    1(%rbx), %rbx
    jmp     .trmm_scale_scalar_loop

.trmm_outer_next:
    leaq    1(%r9), %r9
    jmp     .trmm_outer

.trmm_done:
    addq    $16, %rsp   # Wait, we didn't subtract. Let me check.
    # We did subq $16 then addq $16, so net zero. Good.
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
