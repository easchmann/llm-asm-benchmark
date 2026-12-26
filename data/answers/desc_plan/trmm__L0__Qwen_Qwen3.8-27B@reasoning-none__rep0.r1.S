.text
.globl trmm
.type trmm, @function

trmm:
    # System V x86-64 arguments:
    #   rdi  = m
    #   rsi  = n
    #   xmm0 = alpha
    #   rdx  = A (const double*)
    #   rcx  = B (double*)

    # Prologue
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp           # alignment / scratch

    # Save arguments
    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B
    movsd   %xmm0, %xmm1        # xmm1 = alpha (scalar)

    # Broadcast alpha to xmm1 (4 copies)
    unpcklpd %xmm1, %xmm1       # [a, a, 0, 0]
    unpcklpd %xmm1, %xmm1       # [a, a, a, a]

    # Outer loop: i = 0 .. m-1
    movq    $0, %r10            # r10 = i

.Louter:
    cmpq    %r12, %r10
    jge     .Lend_outer

    # B_row_i = B + i * n * 8
    movq    %r10, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    leaq    (%r15, %rax), %r9   # r9 = B_row_i base

    # k loop: k = i+1 .. m-1
    leaq    1(%r10), %rbx       # rbx = k

.Lk_loop:
    cmpq    %r12, %rbx
    jge     .Lscale_i

    # B_row_k = B + k * n * 8
    movq    %rbx, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    leaq    (%r15, %rax), %r8   # r8 = B_row_k base

    # A_scalar = A[k*m + i]
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    shlq    $3, %rax
    leaq    (%r14, %rax), %r11  # r11 = &A[k*m+i]

    # Broadcast A scalar to xmm0
    movlpd  (%r11), %xmm0
    unpcklpd %xmm0, %xmm0
    unpcklpd %xmm0, %xmm0

    # j loop over n columns
    leaq    (%r9, $0), %r9      # r9 already at B_row_i start (just be explicit)
    leaq    (%r8, $0), %r8
    movq    %r13, %r11          # r11 = remaining count

.Lj_vec:
    cmpq    $4, %r11
    jl      .Lj_tail

    movupd  (%r9), %xmm2
    movupd  (%r8), %xmm3
    mulpd   %xmm0, %xmm3
    addpd   %xmm3, %xmm2
    movupd  %xmm2, (%r9)

    addq    $32, %r9
    addq    $32, %r8
    subq    $4, %r11
    jmp     .Lj_vec

.Lj_tail:
    testq   %r11, %r11
    jz      .Lend_j

    # tail: scalar loop
.Lj_tail_loop:
    movlpd  (%r9), %xmm2
    movlpd  (%r8), %xmm3
    mulsd   %xmm0, %xmm3
    addsd   %xmm3, %xmm2
    movlpd  %xmm2, (%r9)
    addq    $8, %r9
    addq    $8, %r8
    decq    %r11
    jnz     .Lj_tail_loop

.Lend_j:
    incq    %rbx
    jmp     .Lk_loop

.Lscale_i:
    # Recompute B_row_i pointer (r9 was advanced in j loop)
    movq    %r10, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    leaq    (%r15, %rax), %r9

    movq    %r13, %r11          # count = n

.Lscale_vec:
    cmpq    $4, %r11
    jl      .Lscale_tail

    movupd  (%r9), %xmm2
    mulpd   %xmm1, %xmm2
    movupd  %xmm2, (%r9)
    addq    $32, %r9
    subq    $4, %r11
    jmp     .Lscale_vec

.Lscale_tail:
    testq   %r11, %r11
    jz      .Lnext_i

.Lscale_tail_loop:
    movlpd  (%r9), %xmm2
    mulsd   %xmm1, %xmm2
    movlpd  %xmm2, (%r9)
    addq    $8, %r9
    decq    %r11
    jnz     .Lscale_tail_loop

.Lnext_i:
    incq    %r10
    jmp     .Louter

.Lend_outer:
    # Epilogue
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
