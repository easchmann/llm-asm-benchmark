.file "gemm.s"
.text
.globl gemm
.type gemm, @function

gemm:
    # According to System V AMD64 calling convention:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save parameters that will be needed later
    movq    %rdi, %r10        # ni
    movq    %rsi, %r11        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # C
    movq    %r8, %r14         # A
    movq    %r9, %r15         # B

    # Local constants for strides
    # We'll compute strides on the fly.

    # Preliminary zeroing and setup:
    # We'll loop i from 0 to ni-1, j from 0 to nj-1, k from 0 to nk-1
    # Since matrices are row-major:
    # A(i,k) at offset i*nk + k
    # B(k,j) at offset k*nj + j
    # C(i,j) at offset i*nj + j

    xorq    %rbx, %rbx        # i = 0
.Li_loop:
    cmpq    %r10, %rbx        # i < ni?
    jge     .Lend_i

    xorq    %rdx, %rdx        # j = 0 (we'll reuse rdx as j index)
.Lj_loop:
    cmpq    %r11, %rdx        # j < nj?
    jge     .Lend_j

    # We'll compute C[i*j] = alpha * sum_k(A(i,k)*B(k,j)) + beta*C[i,j]
    # Initialize sum in xmm2 = alpha * sum
    pxor    %xmm2, %xmm2      # sum = 0

    xorq    %rax, %rax        # k = 0
.Lk_loop:
    cmpq    %r12, %rax        # k < nk?
    jge     .Lend_k

    # Calculate addresses:
    # A(i,k) = A + i*nk + k
    movq    %rbx, %rcx        # i
    imulq   %r12, %rcx        # i*nk
    addq    %rax, %rcx        # +k
    leaq    (%r14,%rcx,8), %rcx   # address of A(i,k)
    movsd   (%rcx), %xmm3     # load A(i,k)

    # B(k,j) = B + k*nj + j
    movq    %rax, %rcx        # k
    imulq   %r11, %rcx        # k*nj
    addq    %rdx, %rcx        # +j
    leaq    (%r15,%rcx,8), %rcx   # address of B(k,j)
    movsd   (%rcx), %xmm4     # load B(k,j)

    mulsd   %xmm4, %xmm3      # A(i,k)*B(k,j)
    addsd   %xmm3, %xmm2      # sum += product

    incq    %rax
    jmp     .Lk_loop
.Lend_k:

    # Now apply alpha and beta:
    mulsd   %xmm0, %xmm2      # alpha*sum

    # Load C(i,j)
    movq    %rbx, %rcx        # i
    imulq   %r11, %rcx        # i*nj
    addq    %rdx, %rcx        # +j
    leaq    (%r13,%rcx,8), %rcx
    movsd   (%rcx), %xmm3     # load C(i,j)

    # compute beta*C(i,j)
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2      # alpha*sum + beta*C

    # store back to C(i,j)
    movsd   %xmm2, (%rcx)

    incq    %rdx               # j++
    jmp     .Lj_loop
.Lend_j:

    incq    %rbx               # i++
    jmp     .Li_loop
.Lend_i:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size gemm, .-gemm
