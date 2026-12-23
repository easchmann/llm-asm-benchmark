.text
.globl trmm
.type trmm, @function

trmm:
    # System V x86-64 calling convention:
    #   rdi  = m
    #   rsi  = n
    #   xmm0 = alpha
    #   rdx  = A (const double*)
    #   rcx  = B (double*)

    # Prologue - save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

    # Broadcast alpha to xmm1
    movsd   %xmm0, %xmm1
    unpcklpd %xmm1, %xmm1       # xmm1 = [alpha, alpha, alpha, alpha]

    # Outer loop: i from 0 to m-1
    movq    $0, %r10            # r10 = i

.Louter:
    cmpq    %r12, %r10
    jge     .Lend_outer

    # Compute B_row_i base = B + i * n * 8
    movq    %r10, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    leaq    (%r15, %rax), %r8   # r8 = B_row_i base

    # k loop: k from i+1 to m-1
    leaq    1(%r10), %rbx       # rbx = k = i + 1

.Lk_loop:
    cmpq    %r12, %rbx
    jge     .Lscale_i

    # Compute B_row_k base = B + k * n * 8
    movq    %rbx, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    leaq    (%r15, %rax), %r9   # r9 = B_row_k base

    # Compute A[k*m + i] address
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    shlq    $3, %rax
    leaq    (%r14, %rax), %r11  # r11 = &A[k*m + i]

    # Load and broadcast A[k*m+i] to xmm0
    movlpd  (%r11), %xmm0
    unpcklpd %xmm0, %xmm0
    unpcklpd %xmm0, %xmm0       # xmm0 = [A_ki, A_ki, A_ki, A_ki]

    # j loop for this (i, k)
    movq    %r8, %rax           # rax = B_row_i pointer
    movq    %r9, %r11           # r11 = B_row_k pointer
    movq    %r13, %rcx          # rcx = n (remaining elements)

.Lj_vec:
    cmpq    $4, %rcx
    jl      .Lj_tail

    movupd  (%rax), %xmm2       # load 4 doubles from B_row_i
    movupd  (%r11), %xmm3       # load 4 doubles from B_row_k
    mulpd   %xmm0, %xmm3        # xmm3 = A_ki * B_row_k
    addpd   %xmm3, %xmm2        # xmm2 = B_row_i + A_ki * B_row_k
    movupd  %xmm2, (%rax)       # store back to B_row_i

    addq    $32, %rax
    addq    $32, %r11
    subq    $4, %rcx
    jmp     .Lj_vec

.Lj_tail:
    testq   %rcx, %rcx
    jz      .Lend_j

.Lj_tail_loop:
    movlpd  (%rax), %xmm2
    movlpd  (%r11), %xmm3
    mulsd   %xmm0, %xmm3
    addsd   %xmm3, %xmm2
    movlpd  %xmm2, (%rax)
    addq    $8, %rax
    addq    $8, %r11
    decq    %rcx
    jnz     .Lj_tail_loop

.Lend_j:
    incq    %rbx
    jmp     .Lk_loop

.Lscale_i:
    # Scale B_row_i by alpha
    movq    %r8, %rax           # rax = B_row_i pointer
    movq    %r13, %rcx          # rcx = n

.Lscale_vec:
    cmpq    $4, %rcx
    jl      .Lscale_tail

    movupd  (%rax), %xmm2
    mulpd   %xmm1, %xmm2        # xmm2 = B_row_i * alpha
    movupd  %xmm2, (%rax)

    addq    $32, %rax
    subq    $4, %rcx
    jmp     .Lscale_vec

.Lscale_tail:
    testq   %rcx, %rcx
    jz      .Lnext_i

.Lscale_tail_loop:
    movlpd  (%rax), %xmm2
    mulsd   %xmm1, %xmm2
    movlpd  %xmm2, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lscale_tail_loop

.Lnext_i:
    incq    %r10
    jmp     .Louter

.Lend_outer:
    # Epilogue - restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
