    .text
    .globl jacobi2d
    .type  jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B

# ---- register plan inside sweeps ----
#   r8  = src base
#   r9  = dst base
#   r10 = i (row index)
#   r11 = row limit (n-1)
#   rbx = n (elements)
#   rbp = n*8 (row stride in bytes)
#   r12 = pointer to src row i, column 0
#   r13 = pointer to dst row i, column 0
#   r14 = j
#   r15 = vector limit for j

# One sweep: dst[i][j] = 0.2*(src[i][j]+src[i][j-1]+src[i][j+1]+src[i-1][j]+src[i+1][j])
.macro SWEEP src, dst
    movq    \src, %r8
    movq    \dst, %r9

    movq    %rbx, %r11
    decq    %r11                    # n-1  (row bound, exclusive)
    movq    $1, %r10                # i = 1

    # vector limit: largest j0 such that j0+4 <= n-1  ->  j0 <= n-5
    # iterate while j+4 <= n-1
    movq    %rbx, %r15
    subq    $5, %r15                # n-5 ; if n<5 this is <1 so vector loop skipped
    incq    %r15                    # exclusive bound for j: j < n-4+... -> see below
    # r15 = n-4 : loop while j < r15 processes [j, j+3] with j+3 <= n-2. good.

9901:
    cmpq    %r11, %r10
    jge     9909f                   # i >= n-1 -> done

    # row pointers
    movq    %r10, %rax
    imulq   %rbp, %rax              # i * n * 8
    leaq    (%r8,%rax), %r12        # &src[i][0]
    leaq    (%r9,%rax), %r13        # &dst[i][0]

    movq    $1, %r14                # j = 1

    cmpq    %r15, %r14
    jge     9903f                   # no vector iterations

9902:
    # addresses
    leaq    (%r12,%r14,8), %rax     # &src[i][j]
    vmovupd (%rax), %ymm0           # src[i][j .. j+3]
    vmovupd -8(%rax), %ymm1         # src[i][j-1 .. j+2]
    vmovupd 8(%rax), %ymm2          # src[i][j+1 .. j+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    movq    %rax, %rdi
    subq    %rbp, %rdi              # &src[i-1][j]
    vmovupd (%rdi), %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    movq    %rax, %rdi
    addq    %rbp, %rdi              # &src[i+1][j]
    vmovupd (%rdi), %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmulpd  %ymm15, %ymm0, %ymm0    # * 0.2
    vmovupd %ymm0, (%r13,%r14,8)

    addq    $4, %r14
    cmpq    %r15, %r14
    jl      9902b

9903:
    # scalar tail: while j < n-1
    cmpq    %r11, %r14
    jge     9904f
9905:
    leaq    (%r12,%r14,8), %rax
    vmovsd  (%rax), %xmm0
    vaddsd  -8(%rax), %xmm0, %xmm0
    vaddsd  8(%rax), %xmm0, %xmm0

    movq    %rax, %rdi
    subq    %rbp, %rdi
    vaddsd  (%rdi), %xmm0, %xmm0

    movq    %rax, %rdi
    addq    %rbp, %rdi
    vaddsd  (%rdi), %xmm0, %xmm0

    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%r14,8)

    incq    %r14
    cmpq    %r11, %r14
    jl      9905b
9904:

    incq    %r10
    jmp     9901b

9909:
.endm

jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %rbx              # n
    cmpq    $3, %rbx
    jl      .Ldone

    movq    %rbx, %rbp
    shlq    $3, %rbp                # n*8

    # save args in callee-saved-ish slots we control
    movq    %rdx, %rsi              # A  (rsi now = A)
    movq    %rcx, %rdx              # B  (rdx now = B)
    movq    %rdi, %rcx              # tsteps counter

    # broadcast 0.2
    vmovsd  .Lc02(%rip), %xmm15
    vbroadcastsd .Lc02(%rip), %ymm15

.Ltloop:
    SWEEP %rsi, %rdx                # B <- f(A)
    SWEEP %rdx, %rsi                # A <- f(B)

    decq    %rcx
    jnz     .Ltloop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lc02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
