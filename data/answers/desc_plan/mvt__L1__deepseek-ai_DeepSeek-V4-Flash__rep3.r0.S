    .globl mvt
    .text

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# System V: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A

mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r14          # r14 = x1 base
    movq    %rdx, %r15          # r15 = x2 base
    movq    %rcx, %rbx          # rbx = y_1
    movq    %r8,  %r13          # r13 = y_2 (we'll keep it for later)
    movq    %r9,  %rcx          # use rcx as A base now (free r9)

    # ---------------- First loop: x1[i] += sum_j A[i*n+j] * y_1[j] ----------------
    movq    %r12, %r9           # r9 = n (copy for row stride)
    shlq    $3, %r9             # r9 = n*8 (byte stride per row)
    xorq    %r8, %r8            # i = 0

.L_row_loop:
    cmpq    %r12, %r8
    jge     .L_first_done

    # Current row base = A + i*n*8  (rcx = A, r9 = n*8)
    movq    %rcx, %rax          # rax = A
    imulq   %r8, %r9, %r10      # r10 = i*n*8 (temporary)
    addq    %r10, %rax          # rax = &A[i][0]

    # Scalar accumulation of dot product, fully unrolled for correctness
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0.0
    xorq    %rdi, %rdi          # j = 0

.L_inner_scalar:
    cmpq    %r12, %rdi
    jge     .L_inner_done
    vmovsd  (%rax,%rdi,8), %xmm1   # A[i][j]
    vmovsd  (%rbx,%rdi,8), %xmm2   # y_1[j]
    vfmadd231sd %xmm2, %xmm1, %xmm0 # acc += a*b
    incq    %rdi
    jmp     .L_inner_scalar

.L_inner_done:
    # add acc to x1[i]
    vmovsd  (%r14,%r8,8), %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14,%r8,8)

    incq    %r8
    jmp     .L_row_loop

.L_first_done:

    # ---------------- Second loop: x2[i] += sum_j A[j*n+i] * y_2[j] ----------------
    xorq    %r8, %r8            # i = 0 (column index)

.L_col_loop:
    cmpq    %r12, %r8
    jge     .L_second_done

    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0.0
    xorq    %rdi, %rdi          # j = 0 (row index)

.L_col_inner:
    cmpq    %r12, %rdi
    jge     .L_col_inner_done

    # address = A + (j*n + i)*8 = A + j*n*8 + i*8
    movq    %rcx, %rax          # base A
    imulq   %rdi, %r9, %r10     # r10 = j*n*8
    addq    %r10, %rax
    leaq    (%rax,%r8,8), %rax  # &A[j][i]

    vmovsd  (%rax), %xmm1       # A[j][i]
    vmovsd  (%r13,%rdi,8), %xmm2 # y_2[j]
    vfmadd231sd %xmm2, %xmm1, %xmm0 # acc += a*b

    incq    %rdi
    jmp     .L_col_inner

.L_col_inner_done:
    # add acc to x2[i]
    vmovsd  (%r15,%r8,8), %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r15,%r8,8)

    incq    %r8
    jmp     .L_col_loop

.L_second_done:

    # restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
