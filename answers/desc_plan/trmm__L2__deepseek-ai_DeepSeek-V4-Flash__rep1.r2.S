    .text
    .globl trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B

trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    subq    $8, %rsp                 # align to 16

    movq    %rdi, %rbx               # rbx = m
    movq    %rsi, %r12               # r12 = n
    movq    %rdx, %r13               # r13 = A
    movq    %rcx, %r14               # r14 = B

    # Allocate temp array of m doubles on stack
    leaq    0(,%rbx,8), %rax         # m*8
    subq    %rax, %rsp               # allocate temp
    movq    %rsp, %r15               # r15 = temp pointer

    # Loop over columns j = 0 .. n-1
    xorq    %rbp, %rbp               # j = 0
.Lcol_loop:
    cmpq    %r12, %rbp
    jge     .Ldone

    # Process column j
    # for i = m-1 down to 0
    leaq    -1(%rbx), %r8            # i = m-1
.Lrow_loop:
    # Compute B[i][j] address
    movq    %r8, %rax                # i
    imulq   %r12, %rax               # i*n
    addq    %rbp, %rax               # + j
    shlq    $3, %rax                 # *8
    movq    %r14, %rcx
    addq    %rax, %rcx               # rcx = &B[i][j]
    movsd   (%rcx), %xmm1            # acc = B[i][j] (diagonal, A[i][i]=1)

    # inner loop k = i+1 .. m-1
    leaq    1(%r8), %r9              # k = i+1
    cmpq    %rbx, %r9
    jge     .Linner_done

.Linner_loop:
    # A[k*m + i]
    movq    %r9, %rax                # k
    imulq   %rbx, %rax               # k*m
    addq    %r8, %rax                # + i
    shlq    $3, %rax                 # *8
    movsd   (%r13,%rax), %xmm2       # a = A[k][i]

    # B[k*n + j]
    movq    %r9, %rax                # k
    imulq   %r12, %rax               # k*n
    addq    %rbp, %rax               # + j
    shlq    $3, %rax                 # *8
    movsd   (%r14,%rax), %xmm3       # b = B[k][j]

    vmulsd  %xmm3, %xmm2, %xmm2      # a*b
    vaddsd  %xmm2, %xmm1, %xmm1      # acc += a*b

    incq    %r9
    cmpq    %rbx, %r9
    jl      .Linner_loop

.Linner_done:
    # temp[i] = alpha * acc
    vmulsd  %xmm0, %xmm1, %xmm1
    movq    %r8, %rax                # i
    shlq    $3, %rax                 # *8
    movsd   %xmm1, (%r15,%rax)       # temp[i]

    decq    %r8
    jns     .Lrow_loop

    # Copy temp back to B column j
    xorq    %r8, %r8                 # i = 0
.Lcopy_loop:
    cmpq    %rbx, %r8
    jge     .Lcopy_done
    movq    %r8, %rax
    shlq    $3, %rax
    movsd   (%r15,%rax), %xmm1
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %rbp, %rax
    shlq    $3, %rax
    movsd   %xmm1, (%r14,%rax)
    incq    %r8
    jmp     .Lcopy_loop

.Lcopy_done:
    incq    %rbp
    jmp     .Lcol_loop

.Ldone:
    # Free temp (add size back)
    leaq    0(,%rbx,8), %rax
    addq    %rax, %rsp
    addq    $8, %rsp                 # undo previous push alignment
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
