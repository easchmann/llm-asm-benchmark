    .section .rodata
    .align 8
.LC0:
    .double 0.25
    .align 8
.LC1:
    .double 0.125

    .section .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp          # tsteps
    movq    %rsi, %r12          # n
    movq    %rdx, %r15          # A
    movq    %rcx, %rbx          # B

    # r14 = row size in bytes = n * 8
    movq    %r12, %rax
    shlq    $3, %rax
    movq    %rax, %r14

    # r13 = plane size in bytes = n * n * 8
    movq    %r12, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    movq    %rax, %r13

    # r9 = last interior index = n - 2
    movq    %r12, %r9
    subq    $2, %r9

.Ltstep_loop:
    testq   %rbp, %rbp
    jz      .Ldone

    # Pass 1: B = f(A)
    movq    $1, %r8             # i = 1
.Lpass1_i_loop:
    cmpq    %r9, %r8
    jg      .Lpass1_i_done

    movq    %r15, %rsi          # source base = A
    movq    %rbx, %rdi          # destination base = B
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%rsi,%rax), %r10   # source i-plane base
    leaq    (%rdi,%rax), %r11   # destination i-plane base

    movq    $1, %rdx            # j = 1
.Lpass1_j_loop:
    cmpq    %r9, %rdx
    jg      .Lpass1_j_done

    movq    %rdx, %rax
    imulq   %r14, %rax
    leaq    8(%r10,%rax), %rsi  # current source center
    leaq    8(%r11,%rax), %rdi  # current destination

    movq    $1, %rcx            # k = 1
.Lpass1_k_loop:
    cmpq    %r9, %rcx
    jg      .Lpass1_k_done

    movsd   (%rsi), %xmm0       # center
    movsd   -8(%rsi), %xmm1     # k-1
    addsd   8(%rsi), %xmm1      # + k+1

    # i-1 and i+1
    movq    %rsi, %rax
    subq    %r13, %rax
    movsd   (%rax), %xmm2
    movq    %rsi, %rax
    addq    %r13, %rax
    addsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1

    # j-1 and j+1
    movq    %rsi, %rax
    subq    %r14, %rax
    movsd   (%rax), %xmm3
    movq    %rsi, %rax
    addq    %r14, %rax
    addsd   (%rax), %xmm3
    addsd   %xmm3, %xmm1

    # result = 0.25 * center + 0.125 * sum_of_six_neighbors
    mulsd   .LC0(%rip), %xmm0
    mulsd   .LC1(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    incq    %rcx
    jmp     .Lpass1_k_loop
.Lpass1_k_done:
    incq    %rdx
    jmp     .Lpass1_j_loop
.Lpass1_j_done:
    incq    %r8
    jmp     .Lpass1_i_loop
.Lpass1_i_done:

    # Pass 2: A = f(B)
    movq    $1, %r8             # i = 1
.Lpass2_i_loop:
    cmpq    %r9, %r8
    jg      .Lpass2_i_done

    movq    %rbx, %rsi          # source base = B
    movq    %r15, %rdi          # destination base = A
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%rsi,%rax), %r10
    leaq    (%rdi,%rax), %r11

    movq    $1, %rdx            # j = 1
.Lpass2_j_loop:
    cmpq    %r9, %rdx
    jg      .Lpass2_j_done

    movq    %rdx, %rax
    imulq   %r14, %rax
    leaq    8(%r10,%rax), %rsi
    leaq    8(%r11,%rax), %rdi

    movq    $1, %rcx            # k = 1
.Lpass2_k_loop:
    cmpq    %r9, %rcx
    jg      .Lpass2_k_done

    movsd   (%rsi), %xmm0
    movsd   -8(%rsi), %xmm1
    addsd   8(%rsi), %xmm1

    movq    %rsi, %rax
    subq    %r13, %rax
    movsd   (%rax), %xmm2
    movq    %rsi, %rax
    addq    %r13, %rax
    addsd   (%rax), %xmm2
    addsd   %xmm2, %xmm1

    movq    %rsi, %rax
    subq    %r14, %rax
    movsd   (%rax), %xmm3
    movq    %rsi, %rax
    addq    %r14, %rax
    addsd   (%rax), %xmm3
    addsd   %xmm3, %xmm1

    mulsd   .LC0(%rip), %xmm0
    mulsd   .LC1(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    incq    %rcx
    jmp     .Lpass2_k_loop
.Lpass2_k_done:
    incq    %rdx
    jmp     .Lpass2_j_loop
.Lpass2_j_done:
    incq    %r8
    jmp     .Lpass2_i_loop
.Lpass2_i_done:

    decq    %rbp
    jmp     .Ltstep_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size heat3d, .-heat3d

    .section .note.GNU-stack,"",@progbits
