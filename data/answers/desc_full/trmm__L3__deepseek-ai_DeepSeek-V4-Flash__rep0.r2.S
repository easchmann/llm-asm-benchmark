    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save parameters
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B
    vmovsd  %xmm0, -8(%rbp)     # save alpha

    # Broadcast alpha into all lanes
    vbroadcastsd -8(%rbp), %ymm14

    # Process each column j = 0 .. n-1
    xorq    %r10, %r10          # col = 0
.Lcol_loop:
    cmpq    %r13, %r10
    jge     .Ldone

    # Process rows from bottom to top: for i = m-1 down to 0
    movq    %r12, %r11
    decq    %r11                # i = m-1

.Lrow_loop:
    testq   %r11, %r11
    js      .Lnext_col

    # Compute pointer to B[i][col]
    movq    %r11, %rax
    imulq   %r13, %rax          # i*n
    addq    %r10, %rax
    shlq    $3, %rax
    leaq    (%r15,%rax), %rbx   # &B[i][col]

    vmovsd  (%rbx), %xmm0       # load B[i][col]

    # Inner loop: k = i+1 .. m-1
    leaq    1(%r11), %r9        # k = i+1
    cmpq    %r12, %r9
    jge     .Lno_inner

.Linner:
    # compute A[k][i] address = A + (k*m + i)*8
    movq    %r9, %rax
    imulq   %r12, %rax          # k*m
    addq    %r11, %rax          # +i
    shlq    $3, %rax
    leaq    (%r14,%rax), %rcx
    vmovsd  (%rcx), %xmm1       # A[k][i]

    # compute B[k][col] address = B + (k*n + col)*8
    movq    %r9, %rax
    imulq   %r13, %rax          # k*n
    addq    %r10, %rax          # +col
    shlq    $3, %rax
    leaq    (%r15,%rax), %rcx
    vmovsd  (%rcx), %xmm2       # B[k][col]

    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    incq    %r9
    cmpq    %r12, %r9
    jl      .Linner

.Lno_inner:
    # multiply by alpha and store
    vmulsd  -8(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx)

    decq    %r11
    jmp     .Lrow_loop

.Lnext_col:
    incq    %r10
    jmp     .Lcol_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size trmm, .-trmm
