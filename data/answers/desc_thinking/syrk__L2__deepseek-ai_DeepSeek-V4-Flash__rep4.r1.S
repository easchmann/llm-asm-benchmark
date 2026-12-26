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

    # Save arguments
    movq    %rdi, %r10        # r10 = n
    movq    %rsi, %r11        # r11 = m
    movq    %rdx, %r12        # r12 = C
    movq    %rcx, %r13        # r13 = A
    movsd   %xmm1, %xmm14     # save beta

    # Loop over rows i = 0 to n-1
    xorq    %r14, %r14        # i = 0
.Lrow_loop:
    cmpq    %r10, %r14
    jge     .Ldone

    # C_row = C + i*n
    movq    %r14, %rax
    imulq   %r10, %rax
    leaq    (%r12,%rax,8), %rbx   # rbx = &C[i][0]

    # A_row = A + i*m
    movq    %r14, %rax
    imulq   %r11, %rax
    leaq    (%r13,%rax,8), %r15   # r15 = &A[i][0]

    # Loop over j = 0 to i (lower triangle)
    xorq    %r9, %r9         # j = 0
.Lcol_loop:
    cmpq    %r14, %r9
    jg      .Lnext_row

    # Compute dot product of A[i][:] and A[j][:]
    # sum = 0.0
    xorpd   %xmm2, %xmm2     # sum = 0

    # A_j = A + j*m
    movq    %r9, %rax
    imulq   %r11, %rax
    leaq    (%r13,%rax,8), %r8   # r8 = &A[j][0]

    # Dot product loop over k = 0 to m-1
    xorq    %rcx, %rcx       # k = 0
.Ldot_loop:
    cmpq    %r11, %rcx
    jge     .Ldot_done

    movsd   (%r15,%rcx,8), %xmm4   # A[i][k]
    movsd   (%r8,%rcx,8), %xmm5    # A[j][k]
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2

    incq    %rcx
    jmp     .Ldot_loop

.Ldot_done:
    # Compute C[i][j] = alpha * sum + beta * C[i][j]
    movsd   (%rbx,%r9,8), %xmm6     # C[i][j]
    mulsd   %xmm14, %xmm6           # beta * C[i][j]
    mulsd   %xmm0, %xmm2            # alpha * sum
    addsd   %xmm6, %xmm2            # alpha*sum + beta*C[i][j]
    movsd   %xmm2, (%rbx,%r9,8)     # store result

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
