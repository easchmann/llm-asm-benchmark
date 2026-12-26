/* trmm: long m (rdi), long n (rsi), double alpha (xmm0), const double *A (rdx), double *B (rcx)
   Computes B = alpha * A^T * B, where A is m x m unit lower triangular.
   A is stored row-major, lower triangular part only (diagonal assumed 1).
   B is m x n row-major, overwritten with result.
*/

    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

    # Broadcast alpha to all 4 doubles in ymm5 (for vector path)
    vbroadcastsd %xmm0, %ymm5

    xorq    %r10, %r10          # i = 0
.Lrow_loop:
    cmpq    %r12, %r10
    jge     .Ldone

    # Row i of B: r8 = B + i*n*8
    movq    %r10, %rbx
    imulq   %r13, %rbx          # i*n
    leaq    (%r15,%rbx,8), %r8  # r8 = B[i]

    # Process columns in blocks of 4 (AVX2)
    xorq    %r9, %r9            # j = 0
.Lcol_vec:
    leaq    4(%r9), %r11
    cmpq    %r13, %r11
    jg      .Lcol_scalar

    # Load B[i, j..j+3]
    vmovupd (%r8,%r9,8), %ymm6  # acc = B[i, j..j+3]
    # Loop over k = i+1 .. m-1
    leaq    1(%r10), %rcx       # k = i+1
.Lk_vec:
    cmpq    %r12, %rcx
    jge     .Lk_vec_done

    # a = A[k*m + i]
    movq    %rcx, %rax
    imulq   %r12, %rax          # k*m
    addq    %r10, %rax          # + i
    movsd   (%r14,%rax,8), %xmm7
    vbroadcastsd %xmm7, %ymm7   # broadcast a

    # load B[k, j..j+3]
    movq    %rcx, %rbx
    imulq   %r13, %rbx          # k*n
    leaq    (%r15,%rbx,8), %rdx # B[k]
    vmovupd (%rdx,%r9,8), %ymm8

    # acc += a * B[k, j..j+3]
    vfmadd231pd %ymm8, %ymm7, %ymm6

    incl    %ecx
    jmp     .Lk_vec
.Lk_vec_done:
    # acc = alpha * acc
    vmulpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r8,%r9,8)  # store back to B[i, j..j+3]

    addq    $4, %r9
    jmp     .Lcol_vec

.Lcol_scalar:
    cmpq    %r13, %r9
    jge     .Lrow_next
.Lcol_scalar_loop:
    # scalar computation for column j
    movsd   (%r8,%r9,8), %xmm1   # acc = B[i,j]
    # loop k = i+1 .. m-1
    leaq    1(%r10), %rcx        # k = i+1
.Lk_scalar:
    cmpq    %r12, %rcx
    jge     .Lk_scalar_done

    # a = A[k*m + i]
    movq    %rcx, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    movsd   (%r14,%rax,8), %xmm2 # a
    # B[k,j]
    movq    %rcx, %rbx
    imulq   %r13, %rbx
    leaq    (%r15,%rbx,8), %rdx
    movsd   (%rdx,%r9,8), %xmm3  # B[k,j]
    # acc += a * B[k,j]
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1

    incl    %ecx
    jmp     .Lk_scalar
.Lk_scalar_done:
    # acc = alpha * acc
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r8,%r9,8)   # store back

    incq    %r9
    cmpq    %r13, %r9
    jl      .Lcol_scalar_loop

.Lrow_next:
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size trmm, .-trmm
