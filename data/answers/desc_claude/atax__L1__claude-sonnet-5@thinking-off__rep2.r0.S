# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Algorithm:
#   y[:] = 0
#   for i in 0..m:
#       tmp[i] = sum_j A[i*n+j] * x[j]
#       for j in 0..n:
#           y[j] += A[i*n+j] * tmp[i]

    .text
    .globl atax
    .type atax, @function

atax:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r12      # r12 = m
    movq %rsi, %r13      # r13 = n
    movq %rdx, %r14      # r14 = A
    movq %rcx, %r15      # r15 = x
    movq %r8,  %rbx      # rbx = y
    movq %r9,  %r10      # r10 = tmp

    # ---- zero y[0..n-1] ----
    xorq %rax, %rax
    vxorpd %xmm0, %xmm0, %xmm0
.zero_loop:
    cmpq %r13, %rax
    jge .zero_done
    movq %rax, %rcx
    addq $4, %rcx
    cmpq %r13, %rcx
    jg .zero_tail
    vmovupd %ymm0, (%rbx,%rax,8)
    addq $4, %rax
    jmp .zero_loop
.zero_tail:
    movsd %xmm0, (%rbx,%rax,8)
    incq %rax
    jmp .zero_loop
.zero_done:

    xorq %r8, %r8        # r8 = i, row index
    testq %r12, %r12
    jle .done

.row_loop:
    cmpq %r12, %r8
    jge .done

    movq %r8, %r9
    imulq %r13, %r9       # r9 = i*n
    leaq (%r14,%r9,8), %rcx  # rcx = &A[i*n]  (row pointer)

    # --- compute tmp[i] = dot(row, x) ---
    vxorpd %ymm1, %ymm1, %ymm1   # accumulator vector
    xorq %rax, %rax              # j = 0

.dot_loop:
    movq %rax, %rdx
    addq $4, %rdx
    cmpq %r13, %rdx
    jg .dot_tail_setup
    vmovupd (%rcx,%rax,8), %ymm2
    vmovupd (%r15,%rax,8), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm1
    addq $4, %rax
    jmp .dot_loop

.dot_tail_setup:
    # horizontal sum of ymm1 into xmm0 scalar
    vextractf128 $1, %ymm1, %xmm4
    vaddpd %xmm4, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1   # xmm1[0] = sum
.dot_tail:
    cmpq %r13, %rax
    jge .dot_done
    movsd (%rcx,%rax,8), %xmm5
    movsd (%r15,%rax,8), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm1
    incq %rax
    jmp .dot_tail
.dot_done:
    movsd %xmm1, (%r10,%r8,8)    # tmp[i] = sum

    # broadcast tmp[i] to ymm7
    vbroadcastsd (%r10,%r8,8), %ymm7
    vmovsd (%r10,%r8,8), %xmm8    # scalar version for tail

    # --- y[j] += A[i][j] * tmp[i] for all j ---
    xorq %rax, %rax
.col_loop:
    movq %rax, %rdx
    addq $4, %rdx
    cmpq %r13, %rdx
    jg .col_tail
    vmovupd (%rcx,%rax,8), %ymm2    # A row chunk
    vmovupd (%rbx,%rax,8), %ymm3    # y chunk
    vfmadd231pd %ymm2, %ymm7, %ymm3
    vmovupd %ymm3, (%rbx,%rax,8)
    addq $4, %rax
    jmp .col_loop

.col_tail:
    cmpq %r13, %rax
    jge .col_done
    movsd (%rcx,%rax,8), %xmm5
    mulsd %xmm8, %xmm5
    addsd (%rbx,%rax,8), %xmm5
    movsd %xmm5, (%rbx,%rax,8)
    incq %rax
    jmp .col_tail
.col_done:

    incq %r8
    jmp .row_loop

.done:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size atax, .-atax
