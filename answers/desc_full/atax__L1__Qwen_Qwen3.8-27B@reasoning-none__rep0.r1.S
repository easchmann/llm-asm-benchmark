    .text
    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V AMD64 ABI:
#   %rdi = m
#   %rsi = n
#   %rdx = A
#   %rcx = x
#   %r8  = y
#   %r9  = tmp

atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rcx
    pushq   %rdx
    pushq   %rsi
    pushq   %rdi

    # Reload arguments from stack
    # 14 pushes: rbp(1) + rbx, r12, r13, r14, r15, r11, r10, r9, r8, rcx, rdx, rsi, rdi (13) = 14
    # Offsets from rbp:
    # 8(%rbp)  = rdi (m)
    # 16(%rbp) = rsi (n)
    # 24(%rbp) = rdx (A)
    # 32(%rbp) = rcx (x)
    # 40(%rbp) = r8 (y)
    # 48(%rbp) = r9 (tmp)
    # 56(%rbp) = r10
    # 64(%rbp) = r11
    # 72(%rbp) = r15
    # 80(%rbp) = r14
    # 88(%rbp) = r13
    # 96(%rbp) = r12
    # 104(%rbp) = rbx

    movq    8(%rbp), %rdi       # m
    movq    16(%rbp), %rsi      # n
    movq    24(%rbp), %rdx      # A
    movq    32(%rbp), %rcx      # x
    movq    40(%rbp), %r8       # y
    movq    48(%rbp), %r9       # tmp

    # Zero out y[0..n-1]
    xorq    %r10, %r10          # j = 0
    xorpd   %xmm0, %xmm0        # zero vector
    movq    %rsi, %r11          # n for comparison
.Lzero_loop:
    cmpq    %r11, %r10
    jge     .Lzero_done
    movsd   %xmm0, 0(%r8, %r10, 8)
    incq    %r10
    jmp     .Lzero_loop
.Lzero_done:

    # Main loop: for i = 0 to m-1
    xorq    %r10, %r10          # i = 0
.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Lall_done

    # i = r10
    # Compute dot = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    # row_base = A + i*n
    imulq   %rsi, %r10, %r12    # r12 = i * n

    # Dot product
    xorpd   %xmm0, %xmm0        # accumulator
    xorq    %r13, %r13          # j = 0
    movq    %rsi, %r14          # n for comparison
.Ldot_loop:
    cmpq    %r14, %r13
    jge     .Ldot_done
    # A[i*n+j] at rdx + r12*8 + r13*8 = (rdx + (r12+r13)*8)
    # x[j] at rcx + r13*8
    leaq    0(%rdx), %r15
    leaq    0(%r12, %r13, 1), %r15  # r15 = r12 + r13 (index)
    movsd   8*0(%rdx, %r15, 8), %xmm1
    movsd   0(%rcx, %r13, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %r13
    jmp     .Ldot_loop
.Ldot_done:

    # Store dot in tmp[i]
    # tmp[i] at r9 + r10*8
    movsd   %xmm0, 0(%r9, %r10, 8)

    # Update y: for j = 0 to n-1: y[j] += A[i*n+j] * dot
    # dot is in xmm0 (low 64 bits)
    xorq    %r13, %r13          # j = 0
.Lupdate_loop:
    cmpq    %r14, %r13
    jge     .Lupdate_done
    # A[i*n+j] at (rdx + (r12+r13)*8)
    leaq    0(%r12, %r13, 1), %r15  # r15 = r12 + r13
    movsd   0(%rdx, %r15, 8), %xmm1
    # Multiply by dot
    mulsd   %xmm0, %xmm1
    # y[j] += xmm1
    addsd   0(%r8, %r13, 8), %xmm1
    movsd   %xmm1, 0(%r8, %r13, 8)
    incq    %r13
    jmp     .Lupdate_loop
.Lupdate_done:

    # Next row
    incq    %r10
    jmp     .Lrow_loop

.Lall_done:
    # Epilogue
    popq    %rdi
    popq    %rsi
    popq    %rdx
    popq    %rcx
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
