.globl gesummv
.type gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# System V AMD64 calling convention
#   rdi = n, xmm0 = alpha, xmm1 = beta,
#   rdx = A, rcx = B, r8 = tmp, r9 = x, y on stack

.text
gesummv:
    # Prologue
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq  %rdi, %r12          # r12 = n
    movq  %rdx, %r13          # r13 = A
    movq  %rcx, %r14          # r14 = B
    movq  %r9,  %r15          # r15 = x
    movq  16(%rbp), %rbx      # rbx = y

    # Preserve alpha and beta
    movsd %xmm0, %xmm12
    movsd %xmm1, %xmm13

    xorq  %r8, %r8            # i = 0

.Louter:
    cmpq  %r12, %r8
    jge   .Ldone

    # A_row = A + i*n, B_row = B + i*n
    movq  %r8, %rax
    imulq %r12, %rax
    leaq  (%r13,%rax,8), %r9  # r9  = A_row
    leaq  (%r14,%rax,8), %r10 # r10 = B_row

    # Initialize accumulators
    xorpd %xmm0, %xmm0        # tmp_vec = 0
    xorpd %xmm1, %xmm1        # y_vec = 0

    xorq  %r11, %r11          # j = 0

    # If n < 2, go directly to scalar tail
    cmpq  $2, %r12
    jl    .Lscalar_tail

.Lvector:
    # while j <= n-2
    leaq  -2(%r12), %rax
    cmpq  %rax, %r11
    jg    .Lscalar_tail

    # Load x[j], x[j+1]
    movupd (%r15,%r11,8), %xmm2
    # tmp += A[i][j..j+1] * x[j..j+1]
    movupd (%r9,%r11,8), %xmm3
    mulpd  %xmm2, %xmm3
    addpd  %xmm3, %xmm0
    # y += B[i][j..j+1] * x[j..j+1]
    movupd (%r10,%r11,8), %xmm4
    mulpd  %xmm2, %xmm4
    addpd  %xmm4, %xmm1

    addq   $2, %r11
    jmp    .Lvector

.Lscalar_tail:
    # If j == n, skip tail
    cmpq   %r12, %r11
    jge    .Lreduce

    # Handle one remaining element
    movsd  (%r15,%r11,8), %xmm2
    movsd  (%r9,%r11,8), %xmm3
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm0
    movsd  (%r10,%r11,8), %xmm4
    mulsd  %xmm2, %xmm4
    addsd  %xmm4, %xmm1

.Lreduce:
    # Horizontal sum of tmp_vec (xmm0)
    movhlps %xmm0, %xmm2
    addsd   %xmm2, %xmm0      # tmp_i = low + high
    # Horizontal sum of y_vec (xmm1)
    movhlps %xmm1, %xmm3
    addsd   %xmm3, %xmm1      # y_i = low + high

    # y[i] = alpha * tmp_i + beta * y_i
    mulsd  %xmm12, %xmm0
    mulsd  %xmm13, %xmm1
    addsd  %xmm1, %xmm0
    movsd  %xmm0, (%rbx,%r8,8)

    incq   %r8
    jmp    .Louter

.Ldone:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gesummv, .-gesummv
