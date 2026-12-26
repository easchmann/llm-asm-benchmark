/* syrk: C = alpha*A*A^T + beta*C on the lower triangle (j <= i) of C.
 *
 * System V AMD64:
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * Register use inside:
 *   rbx = m & -4 (length of the 4-wide vector part of each dot product)
 *   r9  = pointer to row i of C (advances by 8*n)
 *   rdx = i (row index; the C argument is copied to r9 first)
 *   r8  = pointer to row i of A (advances by 8*m)
 *   r10 = pointer to row j of A (reset to A each row, advances by 8*m)
 *   r11 = j
 *   rax = k
 *   ymm2 = dot-product accumulator, ymm3 = temporary
 *   xmm0 = alpha, xmm1 = beta (unchanged throughout)
 */
    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    pushq   %rbx
    movq    %rsi, %rbx
    andq    $-4, %rbx               # rbx = m & -4

    movq    %rdx, %r9               # r9 = C row pointer
    xorl    %edx, %edx              # i = 0
    movq    %rcx, %r8               # r8 = &A[0][0] (row i of A)

.Louter:
    movq    %rcx, %r10              # row j of A starts at A
    xorl    %r11d, %r11d            # j = 0

.Linner:                            # dot product d = sum_k A[i][k]*A[j][k]
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax              # k = 0
    testq   %rbx, %rbx
    jz      .Lreduce
.Lvec:                              # 4 doubles per iteration, unaligned loads
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lvec
.Lreduce:                           # sum the 4 lanes of ymm2 into xmm2[0]
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
.Lscalar:                           # scalar tail while k < m
    cmpq    %rsi, %rax
    jge     .Lstore
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .Lscalar
.Lstore:                            # C[i][j] = alpha*d + beta*C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r9,%r11,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r11,8)

    leaq    (%r10,%rsi,8), %r10     # next row j of A
    incq    %r11
    cmpq    %rdx, %r11
    jle     .Linner                 # while j <= i

    leaq    (%r9,%rdi,8), %r9       # next row i of C
    leaq    (%r8,%rsi,8), %r8       # next row i of A
    incq    %rdx
    cmpq    %rdi, %rdx
    jl      .Louter                 # while i < n

    popq    %rbx
    vzeroupper
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
