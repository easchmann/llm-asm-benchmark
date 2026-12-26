# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI
# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha

.text
.globl trmm
type trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    # Save arguments
    movq    %rdi, %r15         # r15 = m
    movq    %rsi, %r14         # r14 = n
    movq    %rdx, %r13         # r13 = A
    movq    %rcx, %rbx         # rbx = B
    vmovsd  %xmm0, %ymm0       # ymm0 = alpha (broadcast via vmovsd? No, vmovsd only fills low)
    # Need to broadcast alpha to all lanes
    vmovsd  %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0  # ymm0 = [alpha, alpha, alpha, alpha]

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
    leaq    (%rbx, %rax, 1), %r8  # r8 = B + 8*n*i

    # k loop: k from i+1 to m-1
    leaq    (%r9, $1), %r10     # r10 = k = i + 1
    cmpq    %r15, %r10
    jge     .Lscale              # skip k loop if i+1 >= m

.Lkloop:
    # Compute A[k][i] = A + 8*(k*m + i)
    movq    %r10, %rax
    imulq   %r15, %rax         # rax = k * m
    addq    %r9, %rax          # rax = k*m + i
    salq    $3, %rax           # rax = 8*(k*m+i)
    addq    %r13, %rax         # rax = &A[k*m + i]

    # Broadcast A[k][i] into ymm2
    vmovsd  (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Compute B row k pointer: B + 8*n*k
    movq    %r10, %rax
    imulq   %r14, %rax         # rax = k * n
    salq    $3, %rax           # rax = 8*k*n
    leaq    (%rbx, %rax, 1), %r11  # r11 = B + 8*n*k

    # Vector portion: j = 0, 4, 8, ... up to r12
    movq    %r12, %rcx
    shrq    $2, %rcx           # rcx = number of 4-double vectors
    leaq    (%r8), %r12        # r12 = current B[i] ptr
    leaq    (%r11), %rax       # rax = current B[k] ptr

.Lvec:
    testq   %rcx, %rcx
    jz      .Lscalar

    # Load, multiply, add, store
    vmovupd (%r12), %ymm3
    vmovupd (%rax), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r12)
    addq    $32, %r12
    addq    $32, %rax
    decq    %rcx
    jmp     .Lvec

.Lscalar:
    # Scalar portion: j from (r12_original) to n-1
    # r12_original = n & -4, so start scalar at j = (n & -4)
    # Number of scalar elements = n - (n & -4)
    movq    %r14, %rcx
    movq    %r14, %rdx
    andq    $-4, %rdx          # rdx = n & -4
    subq    %rdx, %rcx         # rcx = n - (n&-4) = scalar count
    # r12 points to B[i][n&-4], rax points to B[k][n&-4]
.Lscal:
    testq   %rcx, %rcx
    jz      .Lnextk

    vmovsd  (%r12), %xmm3
    vmulsd  (%rax), %xmm3, %xmm3
    vaddsd  (%r12), %xmm3, %xmm3
    vmovsd  %xmm3, (%r12)
    addq    $8, %r12
    addq    $8, %rax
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
    movq    %r12, %rax         # rax = n & -4 (recompute)
    # Wait, r12 was modified. Let me recompute.
    movq    %r14, %rax
    andq    $-4, %rax          # rax = n & -4
    shrq    $2, %rax           # rax = number of vector chunks
    leaq    (%r8), %r12        # r12 = B + 8*n*i (row start)

.Lscalevec:
    testq   %rax, %rax
    jz      .Lscalescal
    vmulpd  %ymm0, (%r12), %ymm3
    vmovupd %ymm3, (%r12)
    addq    $32, %r12
    decq    %rax
    jmp     .Lscalevec

.Lscalescal:
    movq    %r14, %rax
    movq    %r14, %rcx
    andq    $-4, %rcx
    subq    %rcx, %rax         # rax = scalar count
.Lscalescal2:
    testq   %rax, %rax
    jz      .Lnexti
    vmulpd  (%r12), %ymm0, %xmm3
    vmovsd  %xmm3, (%r12)
    addq    $8, %r12
    decq    %rax
    jmp     .Lscalescal2

.Lnexti:
    incq    %r9
    jmp     .Louter

.Lfinish:
    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
