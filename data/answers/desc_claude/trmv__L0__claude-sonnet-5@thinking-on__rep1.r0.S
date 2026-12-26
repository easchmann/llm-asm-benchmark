.text
.globl trmv
.type trmv,@function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    testq   %rdi, %rdi
    jle     .Ldone

    leaq    (,%rdi,8), %r10      # r10 = n*8 (row stride in bytes)
    xorq    %rax, %rax           # rax = i = 0
    movq    %rsi, %r11           # r11 = pointer to row i (starts at L)

.Louter:
    xorpd   %xmm0, %xmm0         # accumulator (2 lanes)
    xorq    %r9, %r9             # j = 0

.Linner:
    leaq    1(%r9), %r12
    cmpq    %rax, %r12
    jg      .Lrem                # if j+1 > i, no more full pairs

    movupd  (%r11,%r9,8), %xmm1  # L[i*n+j], L[i*n+j+1]
    movupd  (%rdx,%r9,8), %xmm2  # x[j], x[j+1]
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    addq    $2, %r9
    jmp     .Linner

.Lrem:
    # horizontal sum of xmm0 (SSE2 only, no haddpd)
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1
    addsd   %xmm1, %xmm0

    cmpq    %rax, %r9
    jg      .Lstore               # no leftover single element

    movsd   (%r11,%r9,8), %xmm5
    movsd   (%rdx,%r9,8), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm0

.Lstore:
    movsd   %xmm0, (%rcx,%rax,8)

    addq    %r10, %r11            # advance row pointer to next row
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Louter

.Ldone:
    ret
.size trmv, .-trmv
