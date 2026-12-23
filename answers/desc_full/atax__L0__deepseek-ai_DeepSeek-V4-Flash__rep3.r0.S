.text
.globl atax
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# A: m x n matrix, row-major
# x: n elements
# y: n elements (output)
# tmp: m elements (scratch)

atax:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save registers and parameters
    movq %rdi, %r14        # m
    movq %rsi, %r15        # n
    movq %rdx, %rbx        # A
    movq %rcx, %r12        # x
    movq %r8, %r13         # y
    movq %r9, %r10         # tmp

    # Zero out y[0..n-1]
    movq %r15, %rcx
    xorps %xmm0, %xmm0
    movq %r13, %rdi
    xorl %eax, %eax
.L_zero_loop:
    cmpq %rax, %rcx
    jle .L_zero_done
    movsd %xmm0, (%rdi,%rax,8)
    incq %rax
    jmp .L_zero_loop
.L_zero_done:

    # Outer loop over i = 0 .. m-1
    xorl %r8d, %r8d             # i = 0
.L_i_loop:
    cmpq %r14, %r8
    jge .L_done

    # tmp[i] = 0.0
    movq %r8, %rax
    imulq %r15, %rax            # base offset for row i: i*n
    movq %r8, %rbx              # keep i index
    movq %r10, %rdi
    xorps %xmm1, %xmm1
    movsd %xmm1, (%rdi,%rbx,8)

    # Inner loop j = 0 .. n-1 : tmp[i] += A[i*n + j] * x[j]
    xorl %ecx, %ecx             # j = 0
.L_tmp_loop:
    cmpq %r15, %rcx
    jge .L_tmp_done
    # compute address: A + (i*n + j)*8
    leaq (%rax,%rcx), %rdx
    movsd (%rbx,%rdx,8), %xmm2   # load A[i*n+j]
    movsd (%r12,%rcx,8), %xmm3   # load x[j]
    mulsd %xmm3, %xmm2
    # add to tmp[i]
    movq %r10, %rsi
    movsd (%rsi,%rbx,8), %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, (%rsi,%rbx,8)
    incq %rcx
    jmp .L_tmp_loop
.L_tmp_done:

    # Now compute y[j] += A[i*n + j] * tmp[i]  for j = 0..n-1
    # Load tmp[i] once
    movsd (%r10,%rbx,8), %xmm5

    xorl %ecx, %ecx             # j = 0
.L_y_loop:
    cmpq %r15, %rcx
    jge .L_y_done
    # A[i*n + j] * tmp[i]
    leaq (%rax,%rcx), %rdx
    movsd (%rbx,%rdx,8), %xmm6   # A[i*n+j]
    mulsd %xmm5, %xmm6           # * tmp[i]
    # add to y[j]
    movq %r13, %rsi
    movsd (%rsi,%rcx,8), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, (%rsi,%rcx,8)
    incq %rcx
    jmp .L_y_loop
.L_y_done:

    incq %r8
    jmp .L_i_loop

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
