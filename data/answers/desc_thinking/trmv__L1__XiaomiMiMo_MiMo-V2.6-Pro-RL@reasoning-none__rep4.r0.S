        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        # rdi = n, rsi = L, rdx = x, rcx = y
        cmpq    $1, %rdi
        jl      .Ldone

        movq    %rdi, %r8        # n
        # row stride bytes = 8*n
        leaq    (%rdi,%rdi,2), %r9
        shlq    $3, %r9          # 24? no — fix: 8*n = n*8
        # (Recompute properly below to avoid error)

        movq    %rdi, %r9
        shlq    $3, %r9          # r9 = 8*n

        movq    %rsi, %r10       # &L[i][0]
        movq    %rcx, %r11       # &y[i]
        xorl    %r12d, %r12d     # i = 0

.Lrow_loop:
        xorq    %rbx, %rbx       # j = 0
        xorpd   %xmm7, %xmm7     # vec accumulator

.Lunroll4:
        movq    %r12, %rax
        incq    %rax             # rax = i+1
        subq    %rbx, %rax       # rax = (i+1) - j
        cmpq    $4, %rax
        jl      .Lreduce

        movq    %rbx, %r13
        shlq    $3, %r13
        movups  (%r10,%r13), %xmm0
        movups  (%rdx,%r13), %xmm1
        mulpd   %xmm1, %xmm0
        addpd   %xmm0, %xmm7

        addq    $4, %rbx
        jmp     .Lunroll4

.Lreduce:
        movaps  %xmm7, %xmm6
        shufpd  $1, %xmm6, %xmm6
        addsd   %xmm6, %xmm7

.Ltail:
        cmpq    %r12, %rbx
        jg      .Lrow_done

        movq    %rbx, %r13
        shlq    $3, %r13
        movsd   (%r10,%r13), %xmm0
        mulsd   (%rdx,%r13), %xmm0
        addsd   %xmm0, %xmm7
        incq    %rbx
        jmp     .Ltail

.Lrow_done:
        movsd   %xmm7, (%r11)
        addq    %r9, %r10        # next row of L
        addq    $8, %r11         # y++
        incq    %r12             # i++
        cmpq    %r8, %r12
        jl      .Lrow_loop

.Ldone:
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   trmv, .-trmv
