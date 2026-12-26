	.text
	.globl gemm
	.type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64:
#   %rdi = ni, %rsi = nj, %rdx = nk
#   %xmm0 = alpha, %xmm1 = beta
#   %rcx = C, %r8 = A, %r9 = B

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rax
    pushq   %rcx
    pushq   %r8
    pushq   %r9

    # Save arguments:
    #   %rbx = ni
    #   %r14 = nj
    #   %r12 = nk
    #   %xmm6 = alpha
    #   %xmm7 = beta
    #   %r15 = C
    #   %r8   = A (saved)
    #   %r9   = B (saved)

    movq    %rdi, %rbx      # ni
    movq    %rsi, %r14      # nj
    movq    %rdx, %r12      # nk

    movsd   %xmm0, %xmm6    # alpha
    movsd   %xmm1, %xmm7    # beta

    movq    %rcx, %r15      # C

    # Outer loop: i = 0 to ni-1
    # We'll use a counter in %rax, starting at 0

    xorl    %eax, %eax      # i = 0

.Louter_loop:
    cmpq    %rax, %rbx
    jge     .Lend

    # i = %rax

    # Compute pointer to row i of C: C + i * nj
    # r15 + rax * r14
    movq    %r14, %r11
    imulq   %rax, %r11
    leaq    (%r15, %r11), %r11   # r11 = &C[i*nj]

    # Step 1: Scale row i of C by beta
    # for j = 0 to nj-1: C[i*nj+j] *= beta
    xorl    %ecx, %ecx      # j = 0

.Lscale_inner:
    cmpq    %rcx, %r14
    jge     .Lstart_k

    # r11 + rcx*8
    leaq    (%r11, %rcx, 8), %r10
    mulsd   (%r10), %xmm7
    movsd   %xmm7, (%r10)

    incq    %rcx
    jmp     .Lscale_inner

.Lstart_k:
    # Middle loop: k = 0 to nk-1
    xorl    %edi, %edi      # k = 0

.Lk_loop:
    cmpq    %rdi, %r12
    jge     .Lnext_i

    # k = %rdi

    # Load A[i*nk + k]
    # &A[i*nk + k] = A + i*nk + k = r8 + rax*r12 + rdi
    movq    %r12, %r11
    imulq   %rax, %r11
    leaq    (%r8, %r11, 1), %r11
    leaq    (%r11, %rdi, 1), %r11
    movsd   (%r11), %xmm2   # xmm2 = A[i*nk + k]

    # Compute alpha * A[i*nk + k]
    mulsd   %xmm6, %xmm2    # xmm2 = alpha * A[i*nk + k]

    # Inner loop: j = 0 to nj-1
    xorl    %ecx, %ecx      # j = 0

.Lj_loop:
    cmpq    %rcx, %r14
    jge     .Lnext_k

    # j = %rcx

    # B[k*nj + j] = B + k*nj + j = r9 + rdi*r14 + rcx
    movq    %r14, %r11
    imulq   %rdi, %r11
    leaq    (%r9, %r11, 1), %r11
    leaq    (%r11, %rcx, 8), %r11

    # C[i*nj + j] = C + i*nj + j = r15 + rax*r14 + rcx
    # We already have r11_base for C row, but we recomputed. Let me use the stored pointer.
    # Actually, let me compute C addr separately.
    movq    %r14, %r10
    imulq   %rax, %r10
    leaq    (%r15, %r10, 1), %r10
    leaq    (%r10, %rcx, 8), %r10

    # C[i*nj+j] += xmm2 * B[k*nj+j]
    movsd   (%r11), %xmm3
    mulsd   %xmm3, %xmm2    # xmm2 = alpha*A[i*nk+k] * B[k*nj+j]
    addsd   %xmm2, (%r10)

    incq    %rcx
    jmp     .Lj_loop

.Lnext_k:
    incq    %rdi
    jmp     .Lk_loop

.Lnext_i:
    incq    %rax
    jmp     .Louter_loop

.Lend:
    popq    %r9
    popq    %r8
    popq    %rcx
    popq    %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leave
    ret

	.size gemm, .-gemm
