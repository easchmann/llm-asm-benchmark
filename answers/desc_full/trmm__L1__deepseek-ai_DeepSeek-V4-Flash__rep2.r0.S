.text
.globl trmm
.type trmm, @function

trmm:
    # Save callee-saved registers
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp           # align stack

    # Arguments:
    # rdi = m
    # rsi = n
    # xmm0 = alpha
    # rdx = A
    # rcx = B

    movq  %rdi, %r12         # m
    movq  %rsi, %r13         # n
    vmovsd %xmm0, %xmm15     # alpha in xmm15

    # Loop i from m-1 down to 0
    leaq -1(%r12), %r14      # i = m-1
.Li_loop:
    cmp  $0, %r14            # while i >= 0
    jl   .Li_done

    # Loop j from 0 to n-1
    xorl %r15d, %r15d        # j = 0
.Lj_loop:
    cmp  %r13, %r15          # j < n?
    jge  .Lj_done

    # Compute sum over k from i+1 to m-1 of A[k][i] * B[k][j]
    xorps %xmm0, %xmm0       # acc = 0
    movq  %r14, %rbx         # k = i+1 actually (but wait, i+1 will be used)
    addq  $1, %rbx           # k = i+1
    cmpq  %r12, %rbx         # if k >= m, skip sum
    jge   .Lsum_done

.Lk_loop:
    # A[k][i] a double
    # index = k*m + i  (row-major)
    movq  %rbx, %rax
    imulq %r12, %rax         # k * m
    addq  %r14, %rax         # + i
    salq  $3, %rax           # * 8 (double)
    movsd (%rdx,%rax), %xmm1 # a_ki

    # B[k][j] index = k*n + j
    movq  %rbx, %rax
    imulq %r13, %rax         # k * n
    addq  %r15, %rax         # + j
    salq  $3, %rax
    movsd (%rcx,%rax), %xmm2 # b_kj

    vfmadd231sd %xmm2, %xmm1, %xmm0   # acc += a_ki * b_kj

    incq  %rbx
    cmpq  %r12, %rbx
    jl    .Lk_loop

.Lsum_done:
    # B[i][j] = alpha * (B[i][j] + acc)
    # index for B[i][j] = i*n + j
    movq  %r14, %rax
    imulq %r13, %rax
    addq  %r15, %rax
    salq  $3, %rax
    addsd (%rcx,%rax), %xmm0   # B[i][j] + acc (use scalar fast path)
    vmulsd %xmm15, %xmm0, %xmm0
    movsd %xmm0, (%rcx,%rax)

    incq  %r15
    jmp   .Lj_loop

.Lj_done:
    decq  %r14
    jmp   .Li_loop

.Li_done:
    # Restore callee-saved registers
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size trmm, .-trmm
.section .note.GNU-stack,"",@progbits
