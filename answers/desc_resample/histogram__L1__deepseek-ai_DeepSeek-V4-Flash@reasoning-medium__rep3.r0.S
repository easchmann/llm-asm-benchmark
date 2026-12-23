    .text
    .globl histogram
# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64 calling convention: RDI=n, RSI=data, RDX=nbins, RCX=hist

histogram:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save parameters in callee-saved registers
    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # data
    movq    %rdx, %r14      # nbins
    movq    %rcx, %r15      # hist (original base)

    # ------------------------------------------------------------
    # Zero out the hist array
    # ------------------------------------------------------------
    vpxor   %ymm0, %ymm0, %ymm0     # all zero
    movq    %r14, %rax              # nbins
    movq    %r15, %rbx              # pointer to hist (scratch)
    movq    %rax, %rcx
    shrq    $2, %rcx                # number of 32-byte (4 long) blocks
    je      .Lzero_rem

.Lzero_loop:
    vmovdqu %ymm0, (%rbx)
    addq    $32, %rbx
    decq    %rcx
    jne     .Lzero_loop

.Lzero_rem:
    movq    %r14, %rax
    andq    $3, %rax                # remaining 0..3 longs
    je      .Lzero_done
.Lzero_rem_loop:
    movq    $0, (%rbx)
    addq    $8, %rbx
    decq    %rax
    jne     .Lzero_rem_loop
.Lzero_done:
    vzeroupper

    # ------------------------------------------------------------
    # Histogram counting
    # ------------------------------------------------------------
    movq    %r13, %rsi              # data pointer
    movq    %r15, %rdi              # hist base
    movq    %r12, %rcx              # n

    # Unroll by 4
    movq    %rcx, %rax
    shrq    $2, %rax                # number of 4-element groups
    je      .Lhist_rem

    .align  16
.Lhist_loop:
    movq    (%rsi), %r8
    incq    (%rdi,%r8,8)
    movq    8(%rsi), %r9
    incq    (%rdi,%r9,8)
    movq    16(%rsi), %r10
    incq    (%rdi,%r10,8)
    movq    24(%rsi), %r11
    incq    (%rdi,%r11,8)
    addq    $32, %rsi
    decq    %rax
    jne     .Lhist_loop

.Lhist_rem:
    movq    %rcx, %rax
    andq    $3, %rax                # remaining 0..3 elements
    je      .Lhist_done
    .align  16
.Lhist_rem_loop:
    movq    (%rsi), %r8
    incq    (%rdi,%r8,8)
    addq    $8, %rsi
    decq    %rax
    jne     .Lhist_rem_loop
.Lhist_done:

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size histogram, .-histogram
