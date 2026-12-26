    .text
    .globl heat3d
    .type heat3d, @function
    .size heat3d, .-heat3d

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10

    movq    %rdi, %r8       # r8  = tsteps
    movq    %rsi, %r12      # r12 = n
    movq    %rdx, %r15      # r15 = A
    movq    %rcx, %rbx      # rbx = B

    # r13 = 8*n
    movq    %r12, %r13
    shlq    $3, %r13

    # r14 = 8*n*n
    movq    %r12, %r14
    imulq   %r12, %r14
    shlq    $3, %r14

    # r9 = n-2 (upper bound for interior loops)
    movq    %r12, %r9
    subq    $2, %r9

.Lt_loop:
    # ============ B = f(A) ============
    movq    $1, %rdx        # i = 1
.Li_b:
    movq    $1, %rsi        # j = 1
.Lj_b:
    # byte offset for (i, j, 1) = i*(8*n*n) + j*(8*n) + 8
    movq    %rdx, %rax
    imulq   %r14, %rax
    movq    %rsi, %rcx
    imulq   %r13, %rcx
    addq    %rax, %rcx
    addq    $8, %rcx

    leaq    (%r15, %rcx), %rax   # &A[i][j][1]
    leaq    (%rbx, %rcx), %rcx   # &B[i][j][1]

    movq    %r9, %rdi
.Lk_b:
    movsd   0(%rax), %xmm0       # center: A[i][j][k]

    # accumulate 6-neighbor sum in xmm1
    movsd   8(%rax), %xmm1       # A[i][j][k+1]

    movsd   -8(%rax), %xmm2      # A[i][j][k-1]
    addsd   %xmm2, %xmm1

    movq    %rax, %r10
    addq    %r14, %r10           # &A[i+1][j][k]
    movsd   0(%r10), %xmm2
    addsd   %xmm2, %xmm1

    movq    %rax, %r10
    subq    %r14, %r10           # &A[i-1][j][k]
    movsd   0(%r10), %xmm2
    addsd   %xmm2, %xmm1

    movq    %rax, %r10
    addq    %r13, %r10           # &A[i][j+1][k]
    movsd   0(%r10), %xmm2
    addsd   %xmm2, %xmm1

    movq    %rax, %r10
    subq    %r13, %r10           # &A[i][j-1][k]
    movsd   0(%r10), %xmm2
    addsd   %xmm2, %xmm1

    # result = 0.25 * center + 0.125 * sum
    movsd   .Lc0125(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   .Lc025(%rip), %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm1, %xmm0

    movsd   %xmm0, 0(%rcx)      # B[i][j][k] = result

    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdi
    jnz     .Lk_b

    addq    $1, %rsi
    cmpq    %r9, %rsi
    jle     .Lj_b

    addq    $1, %rdx
    cmpq    %r9, %rdx
    jle     .Li_b

    # ============ A = f(B) ============
    movq    $1, %rdx
.Li_a:
    movq    $1, %rsi
.Lj_a:
    movq    %rdx, %rax
    imulq   %r14, %rax
    movq    %rsi, %rcx
    imulq   %r13, %rcx
    addq    %rax, %rcx
    addq    $8, %rcx

    leaq    (%rbx, %rcx), %rax   # &B[i][j][1]
    leaq    (%r15, %rcx), %rcx   # &A[i][j][1]

    movq    %r9, %rdi
.Lk_a:
    movsd   0(%rax), %xmm0

    movsd   8(%rax), %xmm1

    movsd   -8(%rax), %xmm2
    addsd   %xmm2, %xmm1

    movq    %rax, %r10
    addq    %r14, %r10
    movsd   0(%r10), %xmm2
    addsd   %xmm2, %xmm1

    movq    %rax, %r10
    subq    %r14, %r10
    movsd   0(%r10), %xmm2
    addsd   %xmm2, %xmm1

    movq    %rax, %r10
    addq    %r13, %r10
    movsd   0(%r10), %xmm2
    addsd   %xmm2, %xmm1

    movq    %rax, %r10
    subq    %r13, %r10
    movsd   0(%r10), %xmm2
    addsd   %xmm2, %xmm1

    movsd   .Lc0125(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   .Lc025(%rip), %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm1, %xmm0

    movsd   %xmm0, 0(%rcx)

    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdi
    jnz     .Lk_a

    addq    $1, %rsi
    cmpq    %r9, %rsi
    jle     .Lj_a

    addq    $1, %rdx
    cmpq    %r9, %rdx
    jle     .Li_a

    decq    %r8
    jnz     .Lt_loop

    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.Lc0125:
    .double 0.125
.Lc025:
    .double 0.25
