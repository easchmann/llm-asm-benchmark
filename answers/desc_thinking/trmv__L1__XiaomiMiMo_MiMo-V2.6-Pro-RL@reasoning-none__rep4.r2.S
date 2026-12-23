        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        %define n      %rdi
        %define L      %rsi
        %define x      %rdx
        %define y      %rcx

        movq    n, %r8            % r8 = n
        movq    n, %r9
        shlq    $3, %r9           % r9 = row stride in bytes = 8*n

        movq    L, %r10           % r10 = pointer to current row of L
        movq    y, %r11           % r11 = pointer to current element of y

        xorq    %r12, %r12        % i = 0

.row_loop:
        xorpd   %xmm0, %xmm0      % xmm0 = accumulator
        xorq    %rbx, %rbx        % j = 0

.vec_loop:
        leaq    (%rbx), %rax
        addq    $2, %rax
        cmpq    %r12, %rax
        jg      .scalar_loop      % If j+2 > i, do scalar

        movq    %rbx, %r13
        shlq    $3, %r13
        movups  (%r10, %r13), %xmm1   % load L[i][j..j+1]
        movups  (%x,   %r13), %xmm2   % load x[j..j+1]
        mulpd   %xmm2, %xmm1
        addpd   %xmm1, %xmm0

        addq    $2, %rbx
        jmp     .vec_loop

.scalar_loop:
        cmpq    %r12, %rbx
        jg      .row_done

        movq    %rbx, %r13
        shlq    $3, %r13
        movsd   (%r10, %r13), %xmm1
        mulsd   (%x,   %r13), %xmm1
        addsd   %xmm1, %xmm0

        incq    %rbx
        jmp     .scalar_loop

.row_done:
        % Combine horizontal sum in xmm0 (elem0 + elem1)
        movhlps %xmm0, %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%r11)

        addq    %r9, %r10
        addq    $8, %r11
        incq    %r12
        cmpq    %r8, %r12
        jl      .row_loop

        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   trmv, .-trmv
