    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    movq    %rdi, %r12     # m
    movq    %rsi, %r13     # n
    movq    %rdx, %r14     # A
    movq    %rcx, %r15     # B

    # Save alpha in xmm15 (callee-saved portion can be used)
    movsd   %xmm0, %xmm15

    # Outer loop over i (rows of output)
    xorq    %rbx, %rbx     # i = 0
.Louter_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    # Precompute i*n and store in r10
    movq    %rbx, %r10
    imulq   %r13, %r10     # r10 = i*n

    # Inner loop over j (columns)
    xorq    %r12_save, %r12_save  # will use a different register for j
    # Actually, let's use rsi for j but save n first
    # We saved n in r13, so we can use other registers
    xorq    %rax, %rax     # j = 0, use rax as loop counter
.Linner_loop:
    cmpq    %r13, %rax
    jge     .Lnext_i

    # Compute B[i*n + j] address
    leaq    (%r15,%r10,8), %rdx   # B + (i*n)*8
    leaq    (%rdx,%rax,8), %rcx   # + j*8 = &B[i*n + j]

    # Load current B[i*n + j]
    movsd   (%rcx), %xmm1

    # Inner loop over k from i+1 to m-1
    movq    %rbx, %rsi     # k = i+1
    incq    %rsi
.Lk_loop:
    cmpq    %r12, %rsi
    jge     .Lapply_alpha

    # Load A[k*m + i]
    movq    %rsi, %rdx     # k
    imulq   %r12, %rdx     # k*m
    addq    %rbx, %rdx     # + i
    movsd   (%r14,%rdx,8), %xmm2

    # Load B[k*n + j]
    movq    %rsi, %rdx     # k
    imulq   %r13, %rdx     # k*n
    addq    %rax, %rdx     # + j
    movsd   (%r15,%rdx,8), %xmm3

    # acc += A[k*m + i] * B[k*n + j]
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    incq    %rsi
    jmp     .Lk_loop

.Lapply_alpha:
    # B[i*n + j] = alpha * B[i*n + j]
    mulsd   %xmm15, %xmm1

    # Store result
    movsd   %xmm1, (%rcx)

    incq    %rax
    jmp     .Linner_loop

.Lnext_i:
    incq    %rbx
    jmp     .Louter_loop

.Ldone:
    # Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size trmm, .-trmm
