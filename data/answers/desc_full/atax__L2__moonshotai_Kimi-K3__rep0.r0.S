# atax: y = A^T (A x)
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
# A is m x n, row-major. x, y have n elements; tmp has m elements.
# Uses AVX (4 doubles/vector) with scalar tails; no calls, no AVX-512.

    .text
    .globl  atax
    .type   atax, @function
atax:
    pushq   %rbx                    # rbx is callee-saved; used as j counter

    # ---------------------------------------------------------------
    # Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]   for i = 0 .. m-1
    # ---------------------------------------------------------------
    xorq    %r10, %r10              # i = 0
1:
    cmpq    %rdi, %r10
    jge     2f
    movq    %r10, %rax
    imulq   %rsi, %rax
    leaq    (%rdx,%rax,8), %r11     # r11 = &A[i*n]
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator
    xorq    %rbx, %rbx              # j = 0
    movq    %rsi, %rax
    andq    $-4, %rax               # n rounded down to multiple of 4
3:                                  # vector loop over j
    cmpq    %rax, %rbx
    jge     4f
    vmovupd (%r11,%rbx,8), %ymm1
    vmulpd  (%rcx,%rbx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rbx
    jmp     3b
4:                                  # horizontal reduction of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 = partial sum (SSE2 only)
5:                                  # scalar tail over j
    cmpq    %rsi, %rbx
    jge     6f
    vmovsd  (%r11,%rbx,8), %xmm1
    vmulsd  (%rcx,%rbx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rbx
    jmp     5b
6:
    vmovsd  %xmm0, (%r9,%r10,8)     # tmp[i] = sum
    incq    %r10
    jmp     1b
2:

    # ---------------------------------------------------------------
    # Phase 2a: y[j] = 0 for j = 0 .. n-1
    # ---------------------------------------------------------------
    xorq    %rbx, %rbx              # j = 0
    movq    %rsi, %rax
    andq    $-4, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
7:
    cmpq    %rax, %rbx
    jge     8f
    vmovupd %ymm0, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     7b
8:
    cmpq    %rsi, %rbx
    jge     9f
    vmovsd  %xmm0, (%r8,%rbx,8)
    incq    %rbx
    jmp     8b
9:

    # ---------------------------------------------------------------
    # Phase 2b: y[j] += tmp[i] * A[i*n+j]  for i = 0..m-1, j = 0..n-1
    # ---------------------------------------------------------------
    xorq    %r10, %r10              # i = 0
10:
    cmpq    %rdi, %r10
    jge     11f
    movq    %r10, %rax
    imulq   %rsi, %rax
    leaq    (%rdx,%rax,8), %r11     # r11 = &A[i*n]
    vbroadcastsd (%r9,%r10,8), %ymm1  # ymm1 = tmp[i] in all lanes
    xorq    %rbx, %rbx              # j = 0
    movq    %rsi, %rax
    andq    $-4, %rax
12:                                 # vector loop over j
    cmpq    %rax, %rbx
    jge     13f
    vmovupd (%r11,%rbx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r8,%rbx,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     12b
13:                                 # scalar tail over j
    cmpq    %rsi, %rbx
    jge     14f
    vmovsd  (%r9,%r10,8), %xmm1     # tmp[i]
    vmovsd  (%r11,%rbx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r8,%rbx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rbx,8)
    incq    %rbx
    jmp     13b
14:
    incq    %r10
    jmp     10b
11:

    vzeroupper
    popq    %rbx
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
