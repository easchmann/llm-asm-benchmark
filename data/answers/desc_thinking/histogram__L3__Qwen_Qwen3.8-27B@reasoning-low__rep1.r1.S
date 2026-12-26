.text
.globl histogram
.type histogram, @function

histogram:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r14        # r14 = data
    movq    %rcx, %r13        # r13 = hist
    # %rdx = nbins

    # === Phase 1: Zero hist[0..nbins-1] ===
    xorps   %xmm0, %xmm0

    movq    %rdx, %rax
    shrq    $1, %rax          # rax = nbins / 2
    movq    %r13, %rbx        # rbx = write pointer

    testq   %rax, %rax
    jz      .Lzero_vec_done

.Lzero_vec:
    movdqu  %xmm0, (%rbx)
    addq    $16, %rbx
    decq    %rax
    jnz     .Lzero_vec

.Lzero_vec_done:
    # Handle odd remainder (one 8-byte element if nbins is odd)
    testl   $1, %edx
    jz      .Lzero_done

    movq    $0, (%rbx)

.Lzero_done:

    # === Phase 2: Build histogram (4-way unrolled) ===
    movq    %r12, %r15        # r15 = remaining element count
    xorl    %eax, %eax        # rax = running index

.Lmain_loop:
    cmpq    $4, %r15
    jl      .Ltail

    # Load four data values
    movq    (%r14, %rax, 8), %rdi
    movq    8(%r14, %rax, 8), %rbx
    movq    16(%r14, %rax, 8), %rcx
    movq    24(%r14, %rax, 8), %rdx

    # Increment the corresponding histogram bins
    incq    (%r13, %rdi, 8)
    incq    (%r13, %rbx, 8)
    incq    (%r13, %rcx, 8)
    incq    (%r13, %rdx, 8)

    addq    $4, %rax
    subq    $4, %r15
    jmp     .Lmain_loop

.Ltail:
    testq   %r15, %r15
    jz      .Ldone

.Ltail_loop:
    movq    (%r14, %rax, 8), %rdi
    incq    (%r13, %rdi, 8)
    incq    %rax
    decq    %r15
    jnz     .Ltail_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size histogram, .-histogram
