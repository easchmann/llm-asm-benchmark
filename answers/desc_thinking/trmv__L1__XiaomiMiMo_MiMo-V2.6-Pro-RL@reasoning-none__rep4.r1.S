        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        # rdi = n, rsi = L, rdx = x, rcx = y
        movq    %rdi, %r8        # r8 = n

        # r9 = row stride in bytes = 8*n
        movq    %rdi, %r9
        shlq    $3, %r9

        # r10 = &L[i][0], r11 = &y[i]
        movq    %rsi, %r10
        movq    %rcx, %r11

        # Clear y
        xorl    %eax, %eax
.Lclear:
        movq    %rax, (%r11,%rax,8)
        addq    $8, %rax
        cmpq    %r9, %rax
        jb      .Lclear

        xorl    %r12d, %r12d     # i = 0

.Lrow_loop:
        xorq    %rbx, %rbx       # j = 0
        xorpd   %xmm7, %xmm7     # vec accumulator

.Lvec_loop:
        # if (i-1)-j < 3 -> scalar tail
        leaq    -2(%r12), %rax   # rax = i-1
        subq    %rbx, %rax       # rax = (i-1)-j
        cmpq    $4, %rax
        jb      .Lscalar

        movq    %rbx, %r13
        shlq    $3, %r13
        movups  (%r10,%r13), %xmm0
        movups  (%rdx,%r13), %xmm1
        mulpd   %xmm1, %xmm0
        addpd   %xmm0, %xmm7

        addq    $2, %rbx
        jmp     .Lvec_loop

.Lscalar:
        # reset j = 0 and accumulate L[i][0..i-1]*x[0..i-1] sequentially
        xorq    %rbx, %rbx       # j = 0

.Lsrc_loop:
        cmpq    %r12, %rbx       # if j >= i stop (diagonal handled later)
        jge     .Lrow_done

        movq    %rbx, %r13
        shlq    $3, %r13
        movsd   (%r10,%r13), %xmm0
        mulsd   (%rdx,%r13), %xmm0
        addsd   %xmm0, %xmm7

        incq    %rbx
        jmp     .Lsrc_loop

.Lrow_done:
        # y[i] currently holds L[i][i]*x[i] (from the vectorized prefill).
        # We need y[i] = sum_{j=0..i} L[i][j]*x[j] = xmm7 + L[i][i]*x[i].
        movsd   (%r11), %xmm0
        addsd   %xmm0, %xmm6   # xmm6 = L[i][i]*x[i]
        addsd   %xmm6, %xmm7   # xmm7 = full row sum
        movsd   %xmm7, (%r11)

        addq    %r9, %r10        # next row of L
        addq    $8, %r11         # y++
        incq    %r12             # i++
        cmpq    %r8, %r12
        jb      .Lrow_loop

        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   trmv, .-trmv
