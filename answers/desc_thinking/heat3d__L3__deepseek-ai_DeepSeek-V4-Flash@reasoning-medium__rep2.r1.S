    .section .rodata
.LC0:
    .double 0.25
.LC1:
    .double 0.125

    .text
    .macro UPDATE_PASS
    # Macro: one full update pass.
    # On entry: %rbx = source array, %rsi = destination array.
    # Uses -16(%rbp)=n, -24(%rbp)=n2, -32(%rbp)=n-2.
    # Does not modify %rbx, %rsi, or %r12.

    movq    -16(%rbp), %r8          # r8 = n
    movq    -24(%rbp), %r9          # r9 = n2
    movq    -32(%rbp), %r10         # r10 = n-2

    movq    $1, %r13                # i = 1
.Li_\@:
    cmpq    %r10, %r13
    jg      .Lend_i_\@

    movq    $1, %r14                # j = 1
.Lj_\@:
    cmpq    %r10, %r14
    jg      .Lend_j_\@

    # base = i*n2 + j*n  (in elements)
    movq    %r13, %rax
    imulq   %r9, %rax               # i*n2
    movq    %r14, %rcx
    imulq   %r8, %rcx               # j*n
    addq    %rcx, %rax              # base

    movq    $1, %r15                # k = 1
.Lk_\@:
    cmpq    %r10, %r15
    jg      .Lend_k_\@

    movq    %rax, %rdx
    addq    %r15, %rdx              # rdx = offset = base + k

    # Address of center element: src + rdx*8
    leaq    (%rbx,%rdx,8), %rdi
    movsd   (%rdi), %xmm0           # center

    xorpd   %xmm1, %xmm1            # sum = 0.0

    # A[i-1,j,k] : offset - n2
    movq    %r9, %rcx
    negq    %rcx
    movsd   (%rdi,%rcx,8), %xmm2
    addsd   %xmm2, %xmm1

    # A[i+1,j,k] : offset + n2
    movq    %r9, %rcx
    movsd   (%rdi,%rcx,8), %xmm2
    addsd   %xmm2, %xmm1

    # A[i,j-1,k] : offset - n
    movq    %r8, %rcx
    negq    %rcx
    movsd   (%rdi,%rcx,8), %xmm2
    addsd   %xmm2, %xmm1

    # A[i,j+1,k] : offset + n
    movq    %r8, %rcx
    movsd   (%rdi,%rcx,8), %xmm2
    addsd   %xmm2, %xmm1

    # A[i,j,k-1] : offset - 1
    movq    $-1, %rcx
    movsd   (%rdi,%rcx,8), %xmm2
    addsd   %xmm2, %xmm1

    # A[i,j,k+1] : offset + 1
    movq    $1, %rcx
    movsd   (%rdi,%rcx,8), %xmm2
    addsd   %xmm2, %xmm1

    # new = 0.25*center + 0.125*sum
    movsd   .LC0(%rip), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   .LC1(%rip), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3

    # store to dst + rdx*8
    leaq    (%rsi,%rdx,8), %rcx
    movsd   %xmm3, (%rcx)

    incq    %r15
    jmp     .Lk_\@
.Lend_k_\@:
    incq    %r14
    jmp     .Lj_\@
.Lend_j_\@:
    incq    %r13
    jmp     .Li_\@
.Lend_i_\@:
    .endm

    .globl  heat3d
    .type   heat3d,@function
heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Save arguments
    movq    %rdi, -8(%rbp)      # tsteps
    movq    %rsi, -16(%rbp)     # n
    movq    %rdx, -40(%rbp)     # A
    movq    %rcx, -48(%rbp)     # B

    # Compute n2 = n * n
    movq    %rsi, %rax
    imulq   %rsi, %rax
    movq    %rax, -24(%rbp)

    # Compute limit = n - 2
    movq    %rsi, %rax
    subq    $2, %rax
    movq    %rax, -32(%rbp)

    # Outer loop over tsteps
    movq    -8(%rbp), %r12
.Ltsteps:
    testq   %r12, %r12
    jle     .Lend_tsteps

    # Pass 1: update B from A
    movq    -40(%rbp), %rbx     # src = A
    movq    -48(%rbp), %rsi     # dst = B
    UPDATE_PASS

    # Pass 2: update A from B
    movq    -48(%rbp), %rbx     # src = B
    movq    -40(%rbp), %rsi     # dst = A
    UPDATE_PASS

    decq    %r12
    jmp     .Ltsteps
.Lend_tsteps:

    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   heat3d, .-heat3d
