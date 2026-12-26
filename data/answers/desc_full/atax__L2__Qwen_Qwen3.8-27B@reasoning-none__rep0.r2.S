    .text
    .globl atax
    .type atax, @function
    .p2align 4

# atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# Computes y = A^T * (A * x)
# System V ABI: 
#   %rdi = m
#   %rsi = n
#   %rdx = A
#   %rcx = x
#   %r8  = y
#   %r9  = tmp

atax:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    movq    %rdi, %r14    # m
    movq    %rsi, %r15    # n
    movq    %rdx, %rbx    # A
    movq    %rcx, %r12    # x
    movq    %r8,  %r13    # y
    movq    %r9,  %r11    # tmp

    # Phase 1: tmp = A * x
    # for i = 0 to m-1:
    #   tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]

    xorq    %rax, %rax    # i = 0
.Lrow_loop:
    cmpq    %r14, %rax
    jge     .Lend_row_loop

    # Row pointer: &A[i*n]
    imulq   %r15, %rax, %r10
    leaq    (%rbx, %r10, 8), %r10

    # Dot product
    xorq    %rcx, %rcx    # j = 0
    xorpd   %xmm0, %xmm0

.Ldot_row:
    cmpq    %r15, %rcx
    jge     .Ldot_row_done
    leaq    (%r10, %rcx, 8), %r11
    movsd   (%r11), %xmm1
    leaq    (%r12, %rcx, 8), %r11
    movsd   (%r11), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Ldot_row
.Ldot_row_done:

    # Store in tmp[i]
    leaq    (%r11, %rax, 8), %r11
    movsd   %xmm0, (%r11)

    incq    %rax
    jmp     .Lrow_loop
.Lend_row_loop:

    # Phase 2: y = A^T * tmp
    # for j = 0 to n-1:
    #   y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]

    # Move tmp pointer to rbp so we don't clobber r11 in inner loop
    movq    %r11, %rbp    # rbp = tmp

    xorq    %rax, %rax    # j = 0
.Lcol_loop:
    cmpq    %r15, %rax
    jge     .Lend_col_loop

    xorq    %rcx, %rcx    # i = 0
    xorpd   %xmm0, %xmm0

.Ldot_col:
    cmpq    %r14, %rcx
    jge     .Ldot_col_done

    # index = i*n + j
    imulq   %r15, %rcx, %r10
    addq    %rax, %r10

    # Load A[i*n + j]
    leaq    (%rbx, %r10, 8), %r11
    movsd   (%r11), %xmm1

    # Load tmp[i]
    leaq    (%rbp, %rcx, 8), %r11
    movsd   (%r11), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .Ldot_col
.Ldot_col_done:

    # Store in y[j]
    leaq    (%r13, %rax, 8), %r11
    movsd   %xmm0, (%r11)

    incq    %rax
    jmp     .Lcol_loop
.Lend_col_loop:

    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size atax, .-atax
