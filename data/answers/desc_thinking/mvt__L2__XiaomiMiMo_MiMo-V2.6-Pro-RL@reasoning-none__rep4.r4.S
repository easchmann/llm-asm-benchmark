    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movl    %edi, %ebx          # ebx = n
    movq    %rsi, %r12          # r12 = x1
    movq    %rdx, %r13          # r13 = x2
    movq    %rcx, %r14          # r14 = y_1
    movq    %r8,  %r15          # r15 = y_2
    movq    %r9,  %r10          # r10 = A

    # ==== Phase 1: x1 += A * y_1 ====
    # For each i: compute dot = sum_j A[i*n + j] * y_1[j]; x1[i] += dot
    xorl    %edi, %edi          # i = 0
.Lp1row:
    cmpl    %ebx, %edi
    jge     .Lp1done

    movl    %edi, %eax
    imull   %ebx, %eax
    leaq    (%r10,%rax,8), %rsi # rsi = &A[i*n]
    leaq    (%r12,%rdi,8), %rdx # rdx = &x1[i]

    # accumulate dot in xmm0
    pxor    %xmm0, %xmm0
    xorl    %ecx, %ecx          # j = 0

    movl    %ebx, %r8d
    andl    $-4, %r8d           # jlimit (multiple of 4)
    testl   %r8d, %r8d
    jz      .Lp1tail

.Lp1v:
    movupd  (%r14,%rcx,8), %xmm2
    movupd  (%rsi,%rcx,8), %xmm3
    mulpd   %xmm2, %xmm3
    addpd   %xmm3, %xmm0

    movupd  16(%r14,%rcx,8), %xmm4
    movupd  16(%rsi,%rcx,8), %xmm5
    mulpd   %xmm4, %xmm5
    addpd   %xmm5, %xmm0

    addl    $4, %ecx
    cmpl    %r8d, %ecx
    jl      .Lp1v

.Lp1tail:
    movsd   %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1
    addsd   %xmm1, %xmm0

    movl    %ecx, %eax
.Lp1s:
    cmpl    %ebx, %eax
    jge     .Lp1acc
    movsd   (%r14,%rax,8), %xmm1
    mulsd   (%rsi,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incl    %eax
    jmp     .Lp1s

.Lp1acc:
    movsd   (%rdx), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx)

    incl    %edi
    jmp     .Lp1row

.Lp1done:

    # ==== Phase 2: x2 += A^T * y_2 ====
    # (A^T y_2)[i] = sum_j A[j*n + i] * y_2[j]
    # Loop over i (column index), then j (row index).
    xorl    %edi, %edi          # i = 0
.Lp2col:
    cmpl    %ebx, %edi
    jge     .Lp2done

    leaq    (%r13,%rdi,8), %rdx # rdx = &x2[i]

    pxor    %xmm0, %xmm0
    xorl    %ecx, %ecx          # j = 0

    # vectorizable inner loop over j using A[j*n + i] stride n
    # we use a gather-free simple scalar loop; n could be large; will still vectorize row-wise via unroll 4 scalar
    # Actually: loop over rows j; each row base is &A[j*n], offset i.
    # We'll do 2 rows at a time with SSE2 (load single elements then combine), or keep scalar.
    # Scalar inner loop for correctness.

.Lp2s:
    cmpl    %ebx, %ecx
    jge     .Lp2acc
    # rsi = &A[ecx*n]
    movl    %ecx, %eax
    imull   %ebx, %eax
    movsd   (%r10,%rax,8), %xmm1
    mulsd   (%r15,%rcx,8), %xmm1
    addsd   %xmm1, %xmm0
    incl    %ecx
    jmp     .Lp2s

.Lp2acc:
    movsd   (%rdx), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx)

    incl    %edi
    jmp     .Lp2col

.Lp2done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mvt, .-mvt
