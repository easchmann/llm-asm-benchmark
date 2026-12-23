    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

syrk:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp

    movq    %rdi, %r10        # r10 = n
    movq    %rsi, %r11        # r11 = m
    movq    %rdx, %r12        # r12 = C
    movq    %rcx, %r13        # r13 = A

    # Keep beta in xmm3 (we'll need to multiply later)
    movsd   %xmm1, %xmm3

    # Loop over rows i = 0 to n-1
    xorq    %r14, %r14        # i = 0
.Lrow_loop:
    cmpq    %r10, %r14
    jge     .Ldone

    # Compute row pointers
    # C_row = C + i*n (row-major, n columns)
    imulq   %r10, %r14
    leaq    (%r12,%r14,8), %rbx   # rbx = &C[i][0]
    movq    %r14, %rax
    xorq    %r14, %r14
    movq    %rax, %r14       # restore i

    # A_row = A + i*m
    imulq   %r11, %r14
    leaq    (%r13,%r14,8), %r15   # r15 = &A[i][0]
    movq    %rax, %r14       # restore i

    # Loop over j = 0 to i (lower triangle)
    xorq    %r9, %r9         # j = 0
.Lcol_loop:
    cmpq    %r14, %r9
    jg      .Lnext_row

    # Compute dot product of A[i][:] and A[j][:]
    # sum = 0.0
    xorpd   %xmm2, %xmm2     # sum = 0

    # A_row is at r15, A[j] = A + j*m
    imulq   %r11, %r9
    leaq    (%r13,%r9,8), %r8    # r8 = &A[j][0]
    movq    %r9, %rax
    xorq    %r9, %r9
    movq    %rax, %r9        # restore j

    # Dot product loop over k = 0 to m-1
    xorq    %rcx, %rcx       # k = 0
.Ldot_loop:
    cmpq    %r11, %rcx
    jge     .Ldot_done

    movsd   (%r15,%rcx,8), %xmm4
    movsd   (%r8,%rcx,8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2

    incq    %rcx
    jmp     .Ldot_loop

.Ldot_done:
    # Compute C[i][j] = alpha * sum + beta * C[i][j]
    # Current C[i][j] is at (%rbx, %r9*8)
    movsd   (%rbx,%r9,8), %xmm6     # C_ij
    mulsd   %xmm3, %xmm6            # beta * C_ij
    mulsd   %xmm0, %xmm2            # alpha * sum
    addsd   %xmm6, %xmm2            # alpha*sum + beta*C_ij
    movsd   %xmm2, (%rbx,%r9,8)     # store result

    # restore r9 from previous value (since we clobbered it)
    movq    %rax, %r9

    incq    %r9
    jmp     .Lcol_loop

.Lnext_row:
    incq    %r14
    jmp     .Lrow_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size syrk, .-syrk
