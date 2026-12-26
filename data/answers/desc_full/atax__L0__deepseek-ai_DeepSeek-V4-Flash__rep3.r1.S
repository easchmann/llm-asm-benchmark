.text
.globl atax
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# A: m x n matrix, row-major
# x: n elements
# y: n elements (output)
# tmp: m elements (scratch)

atax:
    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    movq %rdi, %r14        # m
    movq %rsi, %r15        # n
    movq %rdx, %rbx        # A
    movq %rcx, %r12        # x
    movq %r8, %r13         # y
    movq %r9, %r10         # tmp (using r10 as caller-saved)

    # Zero out y[0..n-1]
    xorps %xmm0, %xmm0
    movq $0, %rax          # index j = 0
.L_zero_loop:
    cmpq %r15, %rax
    jge .L_zero_done
    movsd %xmm0, (%r13,%rax,8)
    incq %rax
    jmp .L_zero_loop
.L_zero_done:

    # Outer loop over i = 0 .. m-1
    movq $0, %r8           # i = 0 (we can use r8 since y pointer is saved in r13)
.L_i_loop:
    cmpq %r14, %r8
    jge .L_done

    # Compute i*n for base offset
    movq %r8, %rax
    imulq %r15, %rax        # rax = i*n

    # tmp[i] = 0.0
    movq %r10, %rcx
    xorps %xmm1, %xmm1
    movsd %xmm1, (%rcx,%r8,8)

    # Inner loop j = 0 .. n-1 : tmp[i] += A[i*n + j] * x[j]
    movq $0, %r9            # j = 0 (we can use r9 since tmp starts at r10)
.L_tmp_loop:
    cmpq %r15, %r9
    jge .L_tmp_done
    # Load A[i*n + j]
    movq %rax, %rdx
    addq %r9, %rdx
    movsd (%rbx,%rdx,8), %xmm2
    # Load x[j]
    movsd (%r12,%r9,8), %xmm3
    mulsd %xmm3, %xmm2
    # Add to tmp[i]
    movq %r10, %rsi
    movsd (%rsi,%r8,8), %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, (%rsi,%r8,8)
    incq %r9
    jmp .L_tmp_loop
.L_tmp_done:

    # Now compute y[j] += A[i*n + j] * tmp[i]  for j = 0..n-1
    # Load tmp[i] once
    movsd (%r10,%r8,8), %xmm5

    movq $0, %r9            # j = 0
.L_y_loop:
    cmpq %r15, %r9
    jge .L_y_done
    # Compute A[i*n + j] * tmp[i]
    movq %rax, %rdx
    addq %r9, %rdx
    movsd (%rbx,%rdx,8), %xmm6
    mulsd %xmm5, %xmm6
    # Add to y[j]
    movq %r13, %rsi
    movsd (%rsi,%r9,8), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, (%rsi,%r9,8)
    incq %r9
    jmp .L_y_loop
.L_y_done:

    incq %r8
    jmp .L_i_loop

.L_done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
