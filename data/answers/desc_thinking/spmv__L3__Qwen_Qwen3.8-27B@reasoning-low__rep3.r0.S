    .text
    .globl spmv
    .type spmv, @function
spmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    48(%rsp), %r10         # y pointer (7th arg on stack)

    xorl    %r11d, %r11d           # row = 0

.row_loop:
    cmpq    %r11, %rdi
    jge     .done

    # Load row boundaries
    movq    (%rdx, %r11, 8), %rbx     # start = rowptr[row]
    movq    8(%rdx, %r11, 8), %r12    # end = rowptr[row+1]
    subq    %rbx, %r12                # nnz = end - start

    # Setup pointers
    leaq    (%rcx, %rbx, 8), %r13     # &col[start]
    leaq    (%r8, %rbx, 8), %r14      # &val[start]

    # Zero full YMM accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # r15 = nnz / 4, r12 = nnz % 4
    movq    %r12, %r15
    shrq    $2, %r15
    andq    $3, %r12

    # AVX2 main loop: process 4 nonzeros at a time
    testq   %r15, %r15
    je      .scalar_tail

.avx_loop:
    vmovdqu    (%r13), %ymm3            # load 4 column indices
    vggatherqpd (%r9), %ymm3, %ymm1    # gather x[col[j..j+3]]
    vmovdqu    (%r14), %ymm2            # load 4 values
    vmulpd     %ymm2, %ymm1, %ymm1     # element-wise product
    vaddpd     %ymm1, %ymm0, %ymm0     # accumulate (256-bit)
    addq       $32, %r13
    addq       $32, %r14
    decq       %r15
    jnz        .avx_loop

.scalar_tail:
    # Handle remaining 0-3 elements (scalar, adds to lane 0)
    testq   %r12, %r12
    je      .store_y

.tail_loop:
    movq    (%r13), %r15              # col[j]
    movsd   8(%r9, %r15), %xmm1       # x[col[j]]
    mulsd   (%r14), %xmm1             # x[col[j]] * val[j]
    addsd   %xmm1, %xmm0              # acc lane 0 +=
    addq    $8, %r13
    addq    $8, %r14
    decq    %r12
    jnz     .tail_loop

.store_y:
    # Horizontal sum: reduce ymm0 = [s0, s1, s2, s3] to scalar
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = [s2, s3]
    vaddpd %xmm1, %xmm0, %xmm0       # xmm0 = [s0+s2, s1+s3]
    movhlps %xmm0, %xmm1              # xmm1[63:0] = s1+s3
    addsd   %xmm1, %xmm0              # xmm0[63:0] = s0+s1+s2+s3

    # Store y[row]
    movsd   %xmm0, 8(%r10, %r11)

    incq    %r11
    jmp     .row_loop

.done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size spmv, .-spmv
