.text
.globl atax
.type atax, @function

atax:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments
    movq %rdi, %r12    # m
    movq %rsi, %r13    # n
    movq %rdx, %r14    # A
    movq %rcx, %r15    # x
    movq %r8,  %rbx    # y
    movq %r9,  %rbp    # tmp

    # Zero the output vector y[0..n-1]
    movq %rbx, %rdi
    xorl %eax, %eax
    movq %r13, %rcx
    cld
    rep stosq            # n * 8 bytes, sets double to 0.0

    # ------------------------------------------------------------
    # Compute tmp = A * x
    #   for i = 0 .. m-1
    #     sum = 0
    #     for j = 0 .. n-1
    #       sum += A[i*n + j] * x[j]
    #     tmp[i] = sum
    # ------------------------------------------------------------
    xorl %edi, %edi      # i = 0
.Ltmp_outer:
    cmpq %r12, %rdi
    jge  .Ltmp_done

    # sum = 0.0
    xorpd %xmm0, %xmm0

    # row_start = A + i*n*8
    movq %rdi, %rax
    imulq %r13, %rax
    shlq  $3, %rax
    addq  %r14, %rax

    # j = 0
    xorl %ecx, %ecx
.Ltmp_inner:
    cmpq %r13, %rcx
    jge  .Ltmp_inner_done
    # temp = A[row_start + j*8] * x[j]
    movsd (%rax,%rcx,8), %xmm1   # A[i*n+j]
    movsd (%r15,%rcx,8), %xmm2   # x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq  %rcx
    jmp   .Ltmp_inner
.Ltmp_inner_done:
    movsd %xmm0, (%rbp,%rdi,8)   # tmp[i] = sum
    incq  %rdi
    jmp   .Ltmp_outer
.Ltmp_done:

    # ------------------------------------------------------------
    # Compute y = A^T * tmp
    #   for i = 0 .. m-1
    #     ti = tmp[i]
    #     for j = 0 .. n-1
    #       y[j] += ti * A[i*n + j]
    # ------------------------------------------------------------
    xorl %edi, %edi      # i = 0
.Ly_outer:
    cmpq %r12, %rdi
    jge  .Ldone

    movsd (%rbp,%rdi,8), %xmm0   # ti = tmp[i]

    # row_start = A + i*n*8
    movq %rdi, %rax
    imulq %r13, %rax
    shlq  $3, %rax
    addq  %r14, %rax

    # j = 0
    xorl %ecx, %ecx
.Ly_inner:
    cmpq %r13, %rcx
    jge  .Ly_inner_done
    movsd (%rbx,%rcx,8), %xmm1   # y[j]
    movsd (%rax,%rcx,8), %xmm2   # A[i*n+j]
    mulsd %xmm0, %xmm2           # ti * A
    addsd %xmm2, %xmm1           # y[j] + product
    movsd %xmm1, (%rbx,%rcx,8)   # store back
    incq  %rcx
    jmp   .Ly_inner
.Ly_inner_done:
    incq  %rdi
    jmp   .Ly_outer

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size atax, .-atax
