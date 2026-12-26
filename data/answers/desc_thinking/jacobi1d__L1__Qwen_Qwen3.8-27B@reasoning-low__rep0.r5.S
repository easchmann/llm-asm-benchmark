.code64
.text
.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r12            # r12 = A
    movq    %rcx, %r13            # r13 = B

    # Compute vec_groups and tail_count
    leaq    -2(%rsi), %r15        # r15 = count = n - 2
    leaq    -1(%r15), %rbx        # rbx = count - 1
    shrq    $2, %rbx              # rbx = vec_groups = (count-1)/4
    movq    %rbx, %r14
    shlq    $2, %r14              # r14 = 4 * vec_groups
    subq    %r14, %r15            # r15 = tail_count

    movupd  .Lthree4(%rip), %xmm5

.outer:
    # ===== Pass 1: A -> B =====
    leaq    8(%r12), %rsi         # rsi = &A[1]
    leaq    8(%r13), %rdx         # rdx = &B[1]
    movq    %rbx, %rax
    jz      .a2b_tail

.a2b_vec:
    movupd  -8(%rsi), %xmm0       # [A[i-1], A[i],   A[i+1], A[i+2]]
    movupd  (%rsi), %xmm1         # [A[i],   A[i+1], A[i+2], A[i+3]]
    movupd  8(%rsi), %xmm2        # [A[i+1], A[i+2], A[i+3], A[i+4]]

    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    divpd   %xmm5, %xmm0
    movupd  %xmm0, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rax
    jnz     .a2b_vec

.a2b_tail:
    movq    %r15, %rax
    jz      .pass2
.a2b_scalar:
    movsd   -8(%rsi), %xmm0
    addsd   (%rsi), %xmm0
    addsd   8(%rsi), %xmm0
    divsd   .Lthree(%rip), %xmm0
    movsd   %xmm0, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rax
    jnz     .a2b_scalar

    # ===== Pass 2: B -> A =====
.pass2:
    leaq    8(%r13), %rsi         # rsi = &B[1]
    leaq    8(%r12), %rdx         # rdx = &A[1]
    movq    %rbx, %rax
    jz      .b2a_tail

.b2a_vec:
    movupd  -8(%rsi), %xmm0
    movupd  (%rsi), %xmm1
    movupd  8(%rsi), %xmm2

    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    divpd   %xmm5, %xmm0
    movupd  %xmm0, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rax
    jnz     .b2a_vec

.b2a_tail:
    movq    %r15, %rax
    jz      .end_outer
.b2a_scalar:
    movsd   -8(%rsi), %xmm0
    addsd   (%rsi), %xmm0
    addsd   8(%rsi), %xmm0
    divsd   .Lthree(%rip), %xmm0
    movsd   %xmm0, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rax
    jnz     .b2a_scalar

.end_outer:
    decq    %rdi
    jnz     .outer

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size jacobi1d, .-jacobi1d

.section .rodata
.align 16
.Lthree4:
    .double 3.0, 3.0, 3.0, 3.0
.Lthree:
    .double 3.0
