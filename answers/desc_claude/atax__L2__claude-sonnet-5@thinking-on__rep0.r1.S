    .text
    .globl atax
    .type atax,@function
atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    pushq   %r12
    pushq   %r13

    testq   %rdi, %rdi
    jle     .Lret
    testq   %rsi, %rsi
    jle     .Lret

    # zero out y[0..n-1]
    xorq    %rax, %rax
.Lzero_y:
    cmpq    %rsi, %rax
    jge     .Lzero_done
    movq    $0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzero_y
.Lzero_done:

    xorq    %r10, %r10        # r10 = i
.Louter:
    cmpq    %rdi, %r10
    jge     .Lend

    # compute pointer to row i of A: r11 = A + i*n*8
    movq    %r10, %rax
    imulq   %rsi, %rax
    leaq    (%rdx,%rax,8), %r11

    # tmp[i] = dot(A[i,:], x)
    xorq    %r12, %r12
    pxor    %xmm0, %xmm0
.Linner1:
    cmpq    %rsi, %r12
    jge     .Linner1_done
    movsd   (%r11,%r12,8), %xmm1
    movsd   (%rcx,%r12,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r12
    jmp     .Linner1
.Linner1_done:
    movsd   %xmm0, (%r9,%r10,8)

    # y[j] += tmp[i] * A[i,j]  for all j
    xorq    %r12, %r12
.Linner2:
    cmpq    %rsi, %r12
    jge     .Linner2_done
    movsd   (%r11,%r12,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%r8,%r12,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r8,%r12,8)
    incq    %r12
    jmp     .Linner2
.Linner2_done:

    incq    %r10
    jmp     .Louter

.Lend:
.Lret:
    popq    %r13
    popq    %r12
    ret
    .size atax, .-atax
