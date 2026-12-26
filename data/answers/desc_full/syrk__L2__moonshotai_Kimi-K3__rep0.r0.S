    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rsi, %r13
    shlq    $3, %r13              # r13 = m * 8 (byte stride of A rows)
    movq    %r13, %r12
    andq    $-32, %r12            # r12 = bound for 32-byte chunks
    movq    %rdi, %r14
    shlq    $3, %r14              # r14 = n * 8 (byte stride of C rows)

    xorl    %r8d, %r8d            # r8  = i
    movq    %rcx, %r11            # r11 = &A[i][0]
    movq    %rdx, %rbp            # rbp = &C[i][0]

.Li_loop:
    xorl    %r9d, %r9d            # r9  = j
    movq    %rcx, %rbx            # rbx = &A[j][0]

.Lj_loop:
    # dot product of A[i][0..m-1] and A[j][0..m-1]
    xorpd   %xmm2, %xmm2          # accumulator (elements 0,1 of each chunk)
    xorpd   %xmm5, %xmm5          # accumulator (elements 2,3 of each chunk)
    xorl    %r10d, %r10d          # byte offset k

.Lk32_loop:
    cmpq    %r12, %r10
    jae     .Lk32_done
    movupd  (%r11,%r10), %xmm3
    movupd  (%rbx,%r10), %xmm4
    mulpd   %xmm4, %xmm3
    addpd   %xmm3, %xmm2
    movupd  16(%r11,%r10), %xmm6
    movupd  16(%rbx,%r10), %xmm7
    mulpd   %xmm7, %xmm6
    addpd   %xmm6, %xmm5
    addq    $32, %r10
    jmp     .Lk32_loop
.Lk32_done:
    addpd   %xmm5, %xmm2

    # handle a remaining 16-byte (2-element) chunk, if any
    leaq    16(%r10), %rax
    cmpq    %r13, %rax
    ja      .Lk16_done
    movupd  (%r11,%r10), %xmm3
    movupd  (%rbx,%r10), %xmm4
    mulpd   %xmm4, %xmm3
    addpd   %xmm3, %xmm2
.Lk16_done:
    # horizontal sum of xmm2 -> low double of xmm2
    movapd  %xmm2, %xmm3
    unpckhpd %xmm2, %xmm3
    addsd   %xmm3, %xmm2

    # odd m: add the last element A[i][m-1] * A[j][m-1]
    testb   $1, %sil
    jz      .Ltail_done
    movsd   -8(%r11,%r13), %xmm3
    mulsd   -8(%rbx,%r13), %xmm3
    addsd   %xmm3, %xmm2
.Ltail_done:
    # C[i][j] = alpha * dot + beta * C[i][j]
    mulsd   %xmm0, %xmm2
    leaq    (%rbp,%r9,8), %rax
    movsd   (%rax), %xmm4
    mulsd   %xmm1, %xmm4
    addsd   %xmm4, %xmm2
    movsd   %xmm2, (%rax)

    addq    %r13, %rbx            # &A[j+1][0]
    incq    %r9
    cmpq    %r9, %r8
    jge     .Lj_loop              # while j <= i

    addq    %r13, %r11            # &A[i+1][0]
    addq    %r14, %rbp            # &C[i+1][0]
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Li_loop              # while i < n

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
