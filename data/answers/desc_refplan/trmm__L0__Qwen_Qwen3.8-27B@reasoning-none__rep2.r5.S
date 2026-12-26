# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI
# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Arguments:
#   rdi = m
#   rsi = n
#   rdx = A (const double*)
#   rcx = B (double*)
#   xmm0 = alpha (double)

.text
.globl trmm
.type trmm, @function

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

    # r12 = number of 4-double vectors (n & 15) / 4
    movq    %r14, %r12
    andq    $15, %r12
    shrq    $2, %r12

    # i loop: i from 0 to m-1
    xorl    %r9d, %r9d         # r9 = i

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

    # Vector portion: process (n & 15) / 4 vectors of 4 doubles
    # rdx = B[i] pointer, r11 = B[k] pointer
    leaq    (%r8), %rdx        # rdx = start of B row i
    movq    %r12, %rcx         # rcx = number of vector chunks

.Lvec:
    testq   %rcx, %rcx
    jz      .Lscalar

    # Load B[i], multiply B[k] by A[k][i], add to B[i]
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
    # Scalar portion: process (n - (n & -4)) elements
    # rdx is at B[i][n & -4], r11 is at B[k][n & -4]
    movq    %r14, %rcx
    andq    $3, %rcx           # rcx = n mod 4 = scalar count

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
    leaq    (%r8), %rdx        # rdx = start of B row i
    movq    %r12, %rax         # rax = number of vector chunks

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
    # Scalar portion
    movq    %r14, %rax
    andq    $3, %rax           # rax = n mod 4 = scalar count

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
