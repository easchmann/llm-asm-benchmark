    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V calling convention:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = x
#   r8  = y
#   r9  = tmp
#
# Computes: y = A^T * (A * x)
#   tmp = A * x       (length m)
#   y   = A^T * tmp   (length n)

atax:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    # Assign to convenient registers
    movq    %rdi, %r12      # r12 = m
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = x
    movq    %r8,  %r10      # r10 = y
    movq    %r9,  %r11      # r11 = tmp

    # ---- Step 1: tmp = A * x ----
    # for i in 0..m-1:
    #   tmp[i] = sum_{j=0..n-1} A[i*n + j] * x[j]

    movq    $0, %rax        # i = 0
    cmpq    %r12, %rax
    jge     .tmp_done
    .tmp_loop:
        # Compute dot product of row i of A with x
        # row_start = A + i*n (in elements)
        movq    %r13, %rdx
        imulq   %rax, %rdx          # rdx = i * n (number of doubles)

        # Inner loop: j from 0 to n-1
        xorpd   %xmm0, %xmm0        # acc = 0
        movq    $0, %rcx            # j = 0
        .inner_tmp_loop:
            cmpq    %r13, %rcx
            jge     .inner_tmp_done
            # acc += A[i*n + j] * x[j]
            # A[i*n + j] is at r14 + (rdx + rcx)*8
            leaq    (%rcx,%rdx), %rdx_tmp
            movsd   (%r14,%rdx_tmp,8), %xmm1   # xmm1 = A[i*n + j]
            movsd   (%r15,%rcx,8), %xmm2       # xmm2 = x[j]
            mulsd   %xmm2, %xmm1
            addsd   %xmm1, %xmm0
            incq    %rcx
            jmp     .inner_tmp_loop
        .inner_tmp_done:
        # Store tmp[i] = xmm0
        movsd   %xmm0, (%r11,%rax,8)
        # i++
        incq    %rax
        cmpq    %r12, %rax
        jl      .tmp_loop
    .tmp_done:

    # ---- Step 2: y = A^T * tmp ----
    # for j in 0..n-1:
    #   y[j] = sum_{i=0..m-1} A[i*n + j] * tmp[i]

    movq    $0, %rax          # j = 0
    cmpq    %r13, %rax
    jge     .y_done
    .y_loop:
        # y[j] = sum_{i=0..m-1} A[i*n + j] * tmp[i]
        xorpd   %xmm0, %xmm0  # acc = 0
        movq    $0, %rcx      # i = 0
        .inner_y_loop:
            cmpq    %r12, %rcx
            jge     .inner_y_done
            # A[rcx*n + rax] is at A + (rcx*n + rax)*8
            movq    %r13, %rdx
            imulq   %rcx, %rdx        # rdx = rcx * n
            addq    %rax, %rdx        # rdx = rcx*n + rax
            movsd   (%r14,%rdx,8), %xmm1   # xmm1 = A[i*n + j]
            movsd   (%r11,%rcx,8), %xmm2   # xmm2 = tmp[i]
            mulsd   %xmm2, %xmm1
            addsd   %xmm1, %xmm0
            incq    %rcx
            jmp     .inner_y_loop
        .inner_y_done:
        movsd   %xmm0, (%r10,%rax,8)
        incq    %rax
        cmpq    %r13, %rax
        jl      .y_loop
    .y_done:

    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    # Temporary register alias (just a label, not actually used as register)
    .set %rdx_tmp, %rdx

    .size atax, .-atax
