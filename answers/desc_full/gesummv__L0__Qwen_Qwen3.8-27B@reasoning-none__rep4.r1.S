# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# Function:
#   void gesummv(long n, double alpha, double beta,
#                const double *A, const double *B,
#                double *tmp, const double *x, double *y)

    .globl gesummv
    .type  gesummv, @function

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $16, %rsp            # local space, keep 16-byte alignment

    # System V x86-64 calling convention:
    #   %rdi = n
    #   %xmm0 = alpha
    #   %xmm1 = beta
    #   %rcx = A
    #   %r8  = B
    #   %r9  = tmp
    #   [orig_rsp+8]  = x (6th arg)
    #   [orig_rsp+16] = y (7th arg)
    #
    # After pushq %rbp; movq %rsp, %rbp:
    #   rbp = orig_rsp - 8
    #   [rbp+16] = x
    #   [rbp+24] = y

    # Save callee-saved registers we will use:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    subq    $0, %rsp             # keep alignment (we pushed 6 regs = 48 bytes)

    # Load arguments into convenient registers:
    movq    %rdi, %r15           # r15 = n
    movq    %rcx, %r14           # r14 = A base
    movq    %r8,  %r13           # r13 = B base
    movq    %r9,  %r12           # r12 = tmp base
    movq    16(%rbp), %rbx       # rbx = x base
    movq    24(%rbp), %r11       # r11 = y base
    # xmm0 = alpha, xmm1 = beta (unchanged)

    # Check if n == 0 (though problem says n >= 1)
    cmpq    $0, %r15
    je      .L_done

    # Zero out xmm2 and xmm3 for accumulation
    pxor    %xmm2, %xmm2         # xmm2 = 0.0 (tmp accumulator)
    pxor    %xmm3, %xmm3         # xmm3 = 0.0 (y accumulator)

    # Outer loop: i from 0 to n-1
    movq    $0, %r10             # r10 = i

.L_outer:
    cmpq    %r15, %r10
    jge     .L_done

    # Compute row offset: i * n
    movq    %r10, %r8
    imulq   %r15, %r8            # r8 = i * n

    # Pointers to current row in A and B
    leaq    (%r14, %r8, 8), %rcx  # rcx = &A[i*n]
    leaq    (%r13, %r8, 8), %rdx  # rdx = &B[i*n]

    # Reset accumulators for this i
    pxor    %xmm2, %xmm2         # xmm2 = 0.0
    pxor    %xmm3, %xmm3         # xmm3 = 0.0

    # Inner loop: j from 0 to n-1
    movq    $0, %r9              # r9 = j

.L_inner:
    cmpq    %r15, %r9
    jge     .L_inner_done

    # Load A[i*n+j], B[i*n+j], x[j]
    movsd   (%rcx, %r9, 8), %xmm4  # xmm4 = A[i*n+j]
    movsd   (%rdx, %r9, 8), %xmm5  # xmm5 = B[i*n+j]
    movsd   (%rbx, %r9, 8), %xmm6  # xmm6 = x[j]

    # xmm2 += A[i*n+j] * x[j]
    mulsd   %xmm6, %xmm4
    addsd   %xmm4, %xmm2

    # xmm3 += B[i*n+j] * x[j]
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm3

    incq    %r9
    jmp     .L_inner

.L_inner_done:
    # y[i] = alpha * tmp[i] + beta * y[i]
    # xmm0 = alpha, xmm1 = beta
    # xmm2 = tmp[i] accumulator, xmm3 = y[i] accumulator

    movsd   %xmm2, %xmm4
    mulsd   %xmm0, %xmm4           # xmm4 = alpha * tmp[i]
    movsd   %xmm3, %xmm5
    mulsd   %xmm1, %xmm5           # xmm5 = beta * y[i]
    addsd   %xmm5, %xmm4           # xmm4 = alpha*tmp[i] + beta*y[i]

    # Store tmp[i] and y[i]
    leaq    (%r12, %r10, 8), %rcx  # &tmp[i]
    leaq    (%r11, %r10, 8), %rdx  # &y[i]
    movsd   %xmm2, (%rcx)          # tmp[i] = tmp accumulator
    movsd   %xmm4, (%rdx)          # y[i] = result

    incq    %r10
    jmp     .L_outer

.L_done:
    # Epilogue
    addq    $48, %rsp              # undo 6 pushes
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    addq    $16, %rsp
    popq    %rbp
    ret

    .size gesummv, .-gesummv
