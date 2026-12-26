    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r16
    pushq   %r17

    # Arguments: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movsd   %xmm0, %xmm2
    movsd   %xmm1, %xmm3

    # Precompute strides in bytes
    movq    %r13, %r16
    salq    $3, %r16            # r16 = m * 8
    movq    %r12, %r17
    salq    $3, %r17            # r17 = n * 8

    xorq    %rax, %rax          # i = 0
.Louter:
    cmpq    %r12, %rax
    jbe     .Lend

    # r11 = &A[i][0]
    movq    %rax, %r11
    imulq   %r16, %r11
    addq    %r15, %r11

    # r10 = &C[i][0]
    movq    %rax, %r10
    imulq   %r17, %r10
    addq    %r14, %r10

    xorq    %rbx, %rbx          # j = 0
.Lmiddle:
    cmpq    %rax, %rbx
    ja      .Lmid_done

    # Set up dot product pointers
    movq    %r11, %r8           # r8 = &A[i][0]
    movq    %rbx, %r9
    imulq   %r16, %r9
    addq    %r15, %r9           # r9 = &A[j][0]

    # SSE2 dot product: 2 doubles per iteration
    movq    %r13, %rcx
    shrq    $1, %rcx            # rcx = m / 2

    xorpd   %xmm4, %xmm4
    testq   %rcx, %rcx
    jz      .Lsse_done
.Lsse:
    movupd  (%r8), %xmm5
    mulpd   (%r9), %xmm5
    addpd   %xmm5, %xmm4
    addq    $16, %r8
    addq    $16, %r9
    decq    %rcx
    jnz     .Lsse
.Lsse_done:

    # Scalar tail (if m is odd)
    testq   $1, %r13
    jz      .Lscalar_done
    movsd   (%r8), %xmm5
    mulsd   (%r9), %xmm5
    addsd   %xmm5, %xmm4
.Lscalar_done:

    # Horizontal sum: xmm4 = [s0, s1] -> low double = s0+s1
    movhlps %xmm4, %xmm5
    addsd   %xmm5, %xmm4

    # C[i][j] = beta * C[i][j] + alpha * dot
    leaq    (%r10, %rbx, 8), %rcx
    movsd   (%rcx), %xmm5
    mulsd   %xmm3, %xmm5        # beta * C[i][j]
    mulsd   %xmm2, %xmm4        # alpha * dot
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%rcx)

    incq    %rbx
    jmp     .Lmiddle
.Lmid_done:

    incq    %rax
    jmp     .Louter
.Lend:
    popq    %r17
    popq    %r16
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size syrk, .-syrk
