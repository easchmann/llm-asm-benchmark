.text
.globl trmv
.type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %rbp        # n
    movq    %rsi, %r12        # L
    movq    %rdx, %r13        # x
    movq    %rcx, %r14        # y

    xorq    %rbx, %rbx        # i = 0
.Lrow_loop:
    xorq    %rcx, %rcx        # j = 0
    xorpd   %xmm0, %xmm0      # acc = 0.0
    # compute row pointer = L + i*n
    movq    %rbx, %rax
    imulq   %rbp, %rax        # i*n
    shlq    $3, %rax          # *8 (double is 8 bytes)
    leaq    (%r12,%rax), %r8  # row pointer
.Lcol_loop:
    # if j > i, exit loop
    cmpq    %rbx, %rcx
    jg      .Lstore
    movsd   (%r8,%rcx,8), %xmm1      # L[i*n+j]
    mulsd   (%r13,%rcx,8), %xmm1      # * x[j]
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lcol_loop
.Lstore:
    movsd   %xmm0, (%r14,%rbx,8)     # y[i] = acc
    incq    %rbx
    cmpq    %rbp, %rbx
    jl      .Lrow_loop

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmv, .-trmv
