# ------------------------------------------------------------------
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
# ------------------------------------------------------------------
    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Load arguments
    movq    %rdi, %r12          # n
    movsd   %xmm0, %xmm8        # alpha
    movsd   %xmm1, %xmm9        # beta
    movq    %rdx, %r13          # A
    movq    %rcx, %r14          # B
    movq    %r8,  %r15          # tmp
    movq    %r9,  %rbx          # x

    # The 8th argument (y) is at 8(%rsp) after the prologue pushes.
    # Since we pushed 6 regs (48 bytes) + subq 8 = 56 bytes = 7*8,
    # so y is at (%rsp + 64) at this point.
    movq    64(%rsp), %rbp      # y pointer

    # Loop over i
    xorq    %rsi, %rsi          # i = 0 (use rsi as i)

.Lloop_i:
    cmpq    %r12, %rsi
    jge     .Lend_i

    # Initialize sums
    xorpd   %xmm10, %xmm10      # tmp_i
    xorpd   %xmm11, %xmm11      # y_i

    # j loop
    xorq    %rcx, %rcx          # j = 0

    # Preload bases
    movq    %rbx, %rax          # x base
    movq    %r13, %rdx          # A base
    movq    %r14, %rdi          # B base (free rdi)

.Lloop_j:
    cmpq    %r12, %rcx
    jge     .Lend_j

    # index = i*n + j
    movq    %rsi, %r8
    imulq   %r12, %r8
    addq    %rcx, %r8

    # Load A[i*n+j], x[j]
    movsd   (%rdx,%r8,8), %xmm0
    movsd   (%rax,%rcx,8), %xmm1

    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm10

    # Load B[i*n+j]
    movsd   (%rdi,%r8,8), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm11

    incq    %rcx
    jmp     .Lloop_j

.Lend_j:
    # y[i] = alpha * tmp[i] + beta * y[i]
    movsd   %xmm10, %xmm0
    mulsd   %xmm8, %xmm0
    movsd   %xmm11, %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0

    # Store tmp[i] (optional)
    movsd   %xmm10, (%r15,%rsi,8)

    # Store y[i]
    movsd   %xmm0, (%rbp,%rsi,8)

    incq    %rsi
    jmp     .Lloop_i

.Lend_i:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
