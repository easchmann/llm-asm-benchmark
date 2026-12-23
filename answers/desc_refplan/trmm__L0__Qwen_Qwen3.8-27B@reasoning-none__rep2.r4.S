# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI
# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha

.text
.globl trmm

trmm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r15         # r15 = m
    movq    %rsi, %r14         # r14 = n
    movq    %rdx, %r13         # r13 = A
    movq    %rcx, %rbx         # rbx = B

    # Broadcast alpha into ymm0
    vbroadcastsd %xmm0, %ymm0

    # r12 = n & -4 (number of doubles in vector portion)
    movq    %r14, %r12
    andq    $-4, %r12

    # i loop: i from 0 to m-1
    # r9 = i
    xorl    %r9d, %r9d

.Louter:
    cmpq    %r15, %r9          # i < m?
    jge     .Lfinish

    # r8 = pointer to B row i: B + 8*n*i
    movq    %r9, %rax
    imulq   %r14, %rax         # rax = i * n
    salq    $3, %rax           # rax = 8*i*n
    leaq    (%rbx, %rax), %r8  # r8 = B + 8*n*i

    # k loop: k from i+1 to m-1
    leaq    1(%r9), %r10       # r10 = k = i + 1
    cmpq    %r15, %r10
    jge     .Lscale              # skip k loop if i+1 >= m

.Lkloop:
    # Compute A[k][i] = A + 8*(k*m + i)
    movq    %r10, %rax
    imulq   %r15, %rax         # rax = k * m
    addq    %r9, %rax          # rax = k*m + i
    salq    $3, %rax           # rax = 8*(k*m+i)
    leaq    (%r13, %rax), %rax # rax = &A[k*m + i]

    # Broadcast A[k][i] into ymm2
    vmovsd  (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Compute B row k pointer: B + 8*n*k
    movq    %r10, %rax
    imulq   %r14, %rax         # rax = k * n
    salq    $3, %rax           # rax = 8*k*n
    leaq    (%rbx, %rax), %r11  # r11 = B + 8*n*k

    # Vector portion: j = 0, 4, 8, ... up to r12
    movq    %r12, %rcx
    shrq    $2, %rcx           # rcx = number of 4-double vectors
    leaq    (%r8), %rdx        # rdx = current B[i] ptr (vector part start)
    movq    %r11, %r11         # r11 = current B[k] ptr (vector part start)

.Lvec:
    testq   %rcx, %rcx
    jz      .Lscalar

    # Load, multiply, add, store
    vmovupd (%rdx), %ymm3
    vmovupd (%r11), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)
    addq    $32, %rdx
    addq    $32, %r11
    decq    %rcx
    jmp     .Lvec

.Lscalar:
    # Scalar portion: j from (n & -4) to n-1
    # rdx points to B[i][n&-4], r11 points to B[k][n&-4]
    movq    %r14, %rcx
    movq    %r14, %rax
    andq    $-4, %rax          # rax = n & -4
    subq    %rax, %rcx         # rcx = n - (n&-4) = scalar count

.Lscal:
    testq   %rcx, %rcx
    jz      .Lnextk

    vmovsd  (%rdx), %xmm3
    vmulsd  (%r11), %xmm3, %xmm3
    vaddsd  (%rdx), %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx)
    addq    $8, %rdx
    addq    $8, %r11
    decq    %rcx
    jmp     .Lscal

.Lnextk:
    # Increment k
    incq    %r10
    cmpq    %r15, %r10
    jge     .Lscale
    jmp     .Lkloop

.Lscale:
    # Scale row i by alpha: B[i][j] *= alpha for all j
    # Vector portion
    movq    %r14, %rax
    andq    $-4, %rax          # rax = n & -4
    shrq    $2, %rax           # rax = number of vector chunks
    leaq    (%r8), %rdx        # rdx = B + 8*n*i (row start)

.Lscalevec:
    testq   %rax, %rax
    jz      .Lscalescal
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)
    addq    $32, %rdx
    decq    %rax
    jmp     .Lscalevec

.Lscalescal:
    # rdx is at the start of the scalar portion
    movq    %r14, %rax
    movq    %r14, %rcx
    andq    $-4, %rcx
    subq    %rcx, %rax         # rax = scalar count

.Lscalescal2:
    testq   %rax, %rax
    jz      .Lnexti
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx)
    addq    $8, %rdx
    decq    %rax
    jmp     .Lscalescal2

.Lnexti:
    incq    %r9
    jmp     .Louter

.Lfinish:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
