        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        # Parameters (System V):
        # %rdi = n, %rsi = L, %rdx = x, %rcx = y

        movq    %rdi, %r8           # r8 = n
        movq    %rdi, %r9
        shlq    $3, %r9             # r9 = row stride in bytes = 8*n

        movq    %rsi, %r10          # r10 = pointer to current row of L
        movq    %rcx, %r11          # r11 = pointer to current element of y

        xorq    %r12, %r12          # i = 0

.L_row_loop:
        xorpd   %xmm0, %xmm0        # xmm0 = accumulator
        xorq    %rbx, %rbx          # j = 0

.L_vec_loop:
        leaq    (%rbx), %rax
        addq    $2, %rax
        cmpq    %r12, %rax
        jg      .L_scalar_loop      # if j+2 > i, switch to scalar

        movq    %rbx, %r13
        shlq    $3, %r13
        movups  (%r10, %r13), %xmm1   # load L[i][j..j+1]
        movups  (%rdx, %r13), %xmm2   # load x[j..j+1]
        mulpd   %xmm2, %xmm1
        addpd   %xmm1, %xmm0

        addq    $2, %rbx
        jmp     .L_vec_loop

.L_scalar_loop:
        cmpq    %r12, %rbx
        jg      .L_row_done

        movq    %rbx, %r13
        shlq    $3, %r13
        movsd   (%r10, %r13), %xmm1
        mulsd   (%rdx, %r13), %xmm1
        addsd   %xmm1, %xmm0

        incq    %rbx
        jmp     .L_scalar_loop

.L_row_done:
        # horizontal sum in xmm0 (elem0 + elem1)
        movhlps %xmm0, %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%r11)

        addq    %r9, %r10             # advance L row pointer by one row
        addq    $8, %r11              # advance y pointer by one element
        incq    %r12                  # i++
        cmpq    %r8, %r12
        jl      .L_row_loop

        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   trmv, .-trmv
