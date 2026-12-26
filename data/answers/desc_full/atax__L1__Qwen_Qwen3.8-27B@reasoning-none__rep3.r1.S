# atax - x86-64 Linux, System V ABI, AT&T syntax
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)

    .text
    .globl atax
    .type atax, @function

atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = x
    # rbx = y
    # rdi = tmp
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8,  %rbx
    movq    %r9,  %rdi

    # --- Zero out y[0..n-1] ---
    movq    %rbx, %rax       # rax = pointer to y
    movq    %r13, %rcx       # rcx = n
    testq   %rcx, %rcx
    je      .Lzero_done
.Lzero_loop:
    xorpd   %xmm0, %xmm0
    movlpd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jne     .Lzero_loop
.Lzero_done:

    # --- Main loop: for i = 0 to m-1 ---
    testq   %r12, %r12
    je      .Ldone_outer

.Louter_loop:
    # i is in rdi? No, rdi is tmp. Let me use r11 as i.
    # Actually, let me use a counter from 0 to m-1.
    # I'll use r11 as the loop counter i.

    # Wait, I need a clean register for i. Let me use r11.
    movq    $0, %r11         # i = 0

.Louter_check:
    cmpq    %r12, %r11
    jge     .Ldone_outer

    # Compute row pointer: &A[i][0]
    # = r14 + i * n * 8
    movq    %r13, %rax
    imulq   %r11, %rax
    salq    $3, %rax
    addq    %r14, %rax       # rax = &A[i][0]

    # Compute tmp[i] = sum_j A[i][j] * x[j]
    xorpd   %xmm0, %xmm0     # accumulator
    movq    %r13, %rcx       # j counter = 0 to n-1
    testq   %rcx, %rcx
    jle     .Linner_done

.Linner_loop:
    # A[i][j] = *(rax + rcx*8)
    leaq    (%rax, %rcx, 8), %r10
    movlpd  (%r10), %xmm1

    # x[j] = *(r15 + rcx*8)
    leaq    (%r15, %rcx, 8), %r10
    movlpd  (%r10), %xmm2

    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Linner_loop

.Linner_done:
    # Save tmp[i]
    # tmp[i] = rdi + i*8
    leaq    (%rdi, %r11, 8), %r10
    movlpd  %xmm0, (%r10)

    # Update y[j] += A[i][j] * tmp[i] for j = 0 to n-1
    movq    %r13, %rcx
    testq   %rcx, %rcx
    jle     .Ly_done

    # rax still holds &A[i][0]
    # tmp[i] is in xmm0

.Ly_loop:
    # A[i][j] = *(rax + rcx*8)
    leaq    (%rax, %rcx, 8), %r10
    movlpd  (%r10), %xmm1

    mulpd   %xmm0, %xmm1     # xmm1 = A[i][j] * tmp[i]

    # y[j] += xmm1
    leaq    (%rbx, %rcx, 8), %r10
    movlpd  (%r10), %xmm2
    addpd   %xmm1, %xmm2
    movlpd  %xmm2, (%r10)

    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Ly_loop

.Ly_done:
    incq    %r11
    jmp     .Louter_check

.Ldone_outer:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size atax, .-atax
