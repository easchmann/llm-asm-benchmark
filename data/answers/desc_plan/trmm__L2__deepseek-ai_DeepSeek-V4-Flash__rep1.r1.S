    .text
    .globl trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# System V AMD64: 
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                # align stack

    movq    %rdi, %rbx              # rbx = m
    movq    %rsi, %r12              # r12 = n
    movq    %rdx, %r13              # r13 = A
    movq    %rcx, %r14              # r14 = B

    # --- Loop over columns (scalar, one at a time for simplicity and correctness) ---
    xorq    %r8, %r8                # j = 0
.Lcol_loop:
    cmpq    %r12, %r8
    jge     .Ldone

    # for i = m-1 down to 0
    leaq    -1(%rbx), %r9           # i = m-1
.Lrow_loop:
    # compute B[i][j] address: B + (i*n + j)*8
    movq    %r9, %rax               # i
    imulq   %r12, %rax              # i*n
    addq    %r8, %rax               # + j
    shlq    $3, %rax                # *8
    leaq    (%r14,%rax), %rcx       # rcx = &B[i][j]
    movsd   (%rcx), %xmm1           # acc = B[i][j] (diagonal contribution, A[i][i]=1)

    # inner loop k = i+1 .. m-1
    leaq    1(%r9), %r10            # k = i+1
    cmpq    %rbx, %r10
    jge     .Linner_done

.Linner_loop:
    # A[k*m + i]
    movq    %r10, %rax              # k
    imulq   %rbx, %rax              # k*m
    addq    %r9, %rax               # + i
    shlq    $3, %rax                # *8
    movsd   (%r13,%rax), %xmm2      # a = A[k][i]

    # B[k*n + j]
    movq    %r10, %rax              # k
    imulq   %r12, %rax              # k*n
    addq    %r8, %rax               # + j
    shlq    $3, %rax                # *8
    movsd   (%r14,%rax), %xmm3      # b = B[k][j]

    vmulsd  %xmm3, %xmm2, %xmm2     # a * b
    vaddsd  %xmm2, %xmm1, %xmm1     # acc += a*b

    incq    %r10
    cmpq    %rbx, %r10
    jl      .Linner_loop

.Linner_done:
    # acc = alpha * acc
    vmulsd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%rcx)           # store to B[i][j]

    decq    %r9
    jns     .Lrow_loop

    incq    %r8                     # next column
    jmp     .Lcol_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
