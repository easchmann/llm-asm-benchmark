# mm2: D = beta*D + (alpha*A*B)*C
#
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# System V AMD64 arguments:
#   rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
#   r8=tmp, r9=A, stack: B, C, D
#
# Stack frame (after pushing r12-r15 and subtracting 80):
#   0(%rsp)  ni     8(%rsp)  nj     16(%rsp) nk     24(%rsp) nl
#   32(%rsp) tmp    40(%rsp) A      48(%rsp) B      56(%rsp) C
#   64(%rsp) D
#
# Register roles in both loop nests:
#   r12 = i, r13 = outer column index (j in step 1, l in step 2),
#   r14 = inner index, r15 = row pointer, r10 = column pointer,
#   xmm2 = accumulator, xmm3 = temporary product.

    .text
    .globl mm2
    .type  mm2, @function

mm2:
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $80, %rsp

    # Save arguments into local frame
    mov %rdi, 0(%rsp)          # ni
    mov %rsi, 8(%rsp)          # nj
    mov %rdx, 16(%rsp)         # nk
    mov %rcx, 24(%rsp)         # nl
    mov %r8,  32(%rsp)         # tmp
    mov %r9,  40(%rsp)         # A
    mov 120(%rsp), %rax        # B  (stack arg 1)
    mov %rax, 48(%rsp)
    mov 128(%rsp), %rax        # C  (stack arg 2)
    mov %rax, 56(%rsp)
    mov 136(%rsp), %rax        # D  (stack arg 3)
    mov %rax, 64(%rsp)

    # ------------------------------------------------------------
    # Step 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # ------------------------------------------------------------
    xor %r12, %r12                 # i = 0
.Li1:
    cmp 0(%rsp), %r12              # i < ni ?
    jge .Ldone1

    mov 16(%rsp), %rax             # nk
    imul %r12, %rax                # i*nk
    mov 40(%rsp), %r15             # A
    lea (%r15,%rax,8), %r15        # r15 = &A[i][0]

    xor %r13, %r13                 # j = 0
.Lj1:
    cmp 8(%rsp), %r13              # j < nj ?
    jge .Lnexti1

    mov 48(%rsp), %r10             # B
    lea (%r10,%r13,8), %r10        # r10 = &B[0][j]
    xorpd %xmm2, %xmm2             # acc = 0

    xor %r14, %r14                 # k = 0
.Lk1:
    cmp 16(%rsp), %r14             # k < nk ?
    jge .Lkend1

    movsd (%r15,%r14,8), %xmm3     # A[i][k]
    mulsd (%r10), %xmm3            # * B[k][j]
    addsd %xmm3, %xmm2             # acc += product

    mov 8(%rsp), %rax              # nj
    lea (%r10,%rax,8), %r10        # advance to B[k+1][j]
    inc %r14
    jmp .Lk1

.Lkend1:
    mulsd %xmm0, %xmm2             # acc *= alpha

    mov %r12, %rax
    imul 8(%rsp), %rax             # i*nj
    add %r13, %rax                 # i*nj + j
    mov 32(%rsp), %rdx             # tmp
    movsd %xmm2, (%rdx,%rax,8)    # tmp[i][j] = acc

    inc %r13
    jmp .Lj1

.Lnexti1:
    inc %r12
    jmp .Li1

.Ldone1:

    # ------------------------------------------------------------
    # Step 2: D[i][l] = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]
    # ------------------------------------------------------------
    xor %r12, %r12                 # i = 0
.Li2:
    cmp 0(%rsp), %r12              # i < ni ?
    jge .Ldone2

    mov 8(%rsp), %rax              # nj
    imul %r12, %rax                # i*nj
    mov 32(%rsp), %r15             # tmp
    lea (%r15,%rax,8), %r15        # r15 = &tmp[i][0]

    xor %r13, %r13                 # l = 0
.Ll2:
    cmp 24(%rsp), %r13             # l < nl ?
    jge .Lnexti2

    # acc = beta * D[i][l]
    mov %r12, %rax
    imul 24(%rsp), %rax            # i*nl
    add %r13, %rax                 # i*nl + l
    mov 64(%rsp), %rdx             # D
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm1, %xmm2

    mov 56(%rsp), %r10             # C
    lea (%r10,%r13,8), %r10        # r10 = &C[0][l]

    xor %r14, %r14                 # j = 0
.Lj2:
    cmp 8(%rsp), %r14              # j < nj ?
    jge .Lstore2

    movsd (%r15,%r14,8), %xmm3     # tmp[i][j]
    mulsd (%r10), %xmm3            # * C[j][l]
    addsd %xmm3, %xmm2             # acc += product

    mov 24(%rsp), %rax             # nl
    lea (%r10,%rax,8), %r10        # advance to C[j+1][l]
    inc %r14
    jmp .Lj2

.Lstore2:
    mov %r12, %rax
    imul 24(%rsp), %rax            # i*nl
    add %r13, %rax                 # i*nl + l
    mov 64(%rsp), %rdx             # D
    movsd %xmm2, (%rdx,%rax,8)    # D[i][l] = acc

    inc %r13
    jmp .Ll2

.Lnexti2:
    inc %r12
    jmp .Li2

.Ldone2:
    add  $80, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    ret

    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
