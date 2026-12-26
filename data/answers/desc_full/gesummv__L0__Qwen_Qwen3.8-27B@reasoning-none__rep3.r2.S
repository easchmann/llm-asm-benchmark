    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    # void gesummv(long n, double alpha, double beta,
    #              const double *A, const double *B,
    #              double *tmp, const double *x, double *y)
    #
    # System V x86-64 calling convention:
    # %rdi = n
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rsi = A
    # %rdx = B
    # %rcx = tmp
    # %r8  = x
    # %r9  = y

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    # Save n, alpha, beta to stack
    movq    %rdi, -8(%rbp)           # n
    movsd   %xmm0, -16(%rbp)         # alpha
    movsd   %xmm1, -24(%rbp)         # beta

    # Save pointers in registers
    movq    %rsi, %r12               # A
    movq    %rdx, %r13               # B
    movq    %rcx, %r14               # tmp
    movq    %r8,  %r15               # x
    movq    %r9,  %rbx               # y

    # rax = n (for comparison and index computation)
    movq    %rdi, %rax

    # rcx = i (outer loop index)
    movq    $0, %rcx

.Louter_loop:
    # if (i >= n) goto .Ldone
    cmpq    %rax, %rcx
    jge     .Ldone

    # Pointers to tmp[i] and y[i]
    leaq    (%r14, %rcx, 8), %rdi    # rdi = &tmp[i]
    leaq    (%rbx, %rcx, 8), %rdx    # rdx = &y[i]

    # Zero initializers
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rdi)            # tmp[i] = 0.0
    movsd   %xmm0, (%rdx)            # y[i] = 0.0

    # Accumulators
    xorpd   %xmm2, %xmm2             # xmm2 = tmp_acc
    xorpd   %xmm3, %xmm3             # xmm3 = y_acc

    # rsi = j (inner loop index)
    movq    $0, %rsi

    # Base pointer for A and B row: row_ptr_A = A + i*n*8
    # We'll compute the offset for each j as (i*n + j) * 8
    # Let's precompute i*n to avoid repeated multiplication
    # Actually, since n is runtime, we compute i*n once per outer iteration
    movq    %rcx, %r8                # r8 = i
    imulq   %rax, %r8                # r8 = i * n
    # Now row_offset = i*n
    # For A: base_A = A + (i*n)*8 = A + r8*8
    # For B: base_B = B + (i*n)*8 = B + r8*8
    leaq    (%r12, %r8, 8), %r8      # r8 = &A[i*n] (start of row i in A)
    leaq    (%r13, %rax, 8), %r9     # Wait, that's wrong. Let me redo.

    # Let me use a different approach. Precompute row start addresses.
    # row_A = A + (i * n) * 8
    # row_B = B + (i * n) * 8
    # Since i*n is in r8 (before the lea), let's save it.

    # Redo:
    movq    %rcx, %r8                # r8 = i
    imulq   %rax, %r8                # r8 = i * n
    leaq    (%r12, %r8, 8), %r8      # r8 = &A[i*n]
    leaq    (%r13, %rax, 8), %r9     # This is wrong, rax is n, not i*n

    # Let me just use r10 and r11 for row pointers
    # Actually, let me be more careful with register allocation.
    # Available general registers after setup: rax, rcx, rdi, rsi, rdx, r8, r9, r10, r11, rbp (not for local), rbx (y)
    # r12=A, r13=B, r14=tmp, r15=x, rbx=y, rax=n, rcx=i

    # Let me restructure to be clearer:

.Louter_loop:
    cmpq    %rax, %rcx
    jge     .Ldone

    # Compute i*n
    movq    %rcx, %r10
    imulq   %rax, %r10               # r10 = i * n

    # Row start pointers
    leaq    (%r12, %r10, 8), %r10    # r10 = &A[i*n]
    leaq    (%r13, %r10, 8), %r11    # r11 = &B[i*n]

    # Pointers to tmp[i] and y[i]
    leaq    (%r14, %rcx, 8), %rdi    # rdi = &tmp[i]
    leaq    (%rbx, %rcx, 8), %rdx    # rdx = &y[i]

    # Zero initializers
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rdi)            # tmp[i] = 0.0
    movsd   %xmm0, (%rdx)            # y[i] = 0.0

    # Accumulators
    xorpd   %xmm2, %xmm2             # xmm2 = tmp_acc
    xorpd   %xmm3, %xmm3             # xmm3 = y_acc

    # Inner loop: j from 0 to n-1
    movq    $0, %rsi                 # rsi = j

.Linner_loop:
    cmpq    %rax, %rsi
    jge     .Linner_done

    # A[i*n + j] is at r10 + j*8
    # B[i*n + j] is at r11 + j*8
    # x[j] is at r15 + j*8

    # Load A[i*n+j]
    leaq    (%r10, %rsi, 8), %r8     # r8 = &A[i*n+j]
    movsd   (%r8), %xmm4

    # Load x[j]
    leaq    (%r15, %rsi, 8), %r9     # r9 = &x[j]
    movsd   (%r9), %xmm5

    # tmp_acc += A[i*n+j] * x[j]
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2

    # Load B[i*n+j]
    leaq    (%r11, %rsi, 8), %r8     # r8 = &B[i*n+j]
    movsd   (%r8), %xmm4

    # y_acc += B[i*n+j] * x[j]
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3

    # j++
    incq    %rsi
    jmp     .Linner_loop

.Linner_done:
    # Store tmp[i] = tmp_acc
    leaq    (%r14, %rcx, 8), %rdi
    movsd   %xmm2, (%rdi)

    # Load alpha and beta
    movsd   -16(%rbp), %xmm4         # alpha
    movsd   -24(%rbp), %xmm5         # beta

    # y[i] = alpha * tmp_acc + beta * y_acc
    mulsd   %xmm2, %xmm4             # alpha * tmp_acc
    mulsd   %xmm3, %xmm5             # beta * y_acc
    addsd   %xmm5, %xmm4             # sum

    leaq    (%rbx, %rcx, 8), %rdi
    movsd   %xmm4, (%rdi)

    # i++
    incq    %rcx
    jmp     .Louter_loop

.Ldone:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
