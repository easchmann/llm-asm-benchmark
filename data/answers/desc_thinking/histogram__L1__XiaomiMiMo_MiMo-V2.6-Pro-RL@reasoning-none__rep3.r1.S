    .text
    .globl histogram
    .type histogram, @function

/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 * Arguments:
 *   rdi: n
 *   rsi: data
 *   rdx: nbins
 *   rcx: hist
 */
histogram:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments that need to persist past the clear loop.
    # r8  = n
    # r9  = data
    # r15 = hist
    movq    %rdi, %r8
    movq    %rsi, %r9
    movq    %rcx, %r15

    # ---------------------------------------------------------
    # Part 1: Zero out hist array (nbins elements)
    # ---------------------------------------------------------
    testq   %rdx, %rdx
    jle     .Lclear_done

    movq    %r15, %rdi
    movq    %rdx, %rcx
    xorq    %rax, %rax
    rep     stosq

.Lclear_done:
    # ---------------------------------------------------------
    # Part 2: Build histogram, processing 4 elements per iteration.
    # ---------------------------------------------------------
    cmpq    $4, %r8
    jl      .Lremainder_scalar

    movq    %r8, %rcx
    shrq    $2, %rcx           # rcx = n / 4
    andq    $3, %r8            # r8 = n % 4

.Lvector_loop:
    # Load 4 data values into xmm0 (32 bits would be too small, use xmm).
    # We use vmovdqu with the xmm register (one operand size = xmm).
    vmovdqu (%r9), %xmm0       # loads data[i..i+1] as two 64-bit lanes

    vmovq   %xmm0, %rbx        # data[i+0]
    pextrq  $1, %xmm0, %rax    # data[i+1]

    incq    (%r15, %rbx, 8)
    incq    (%r15, %rax, 8)

    vmovdqu 16(%r9), %xmm0     # loads data[i+2..i+3]

    vmovq   %xmm0, %rbx        # data[i+2]
    pextrq  $1, %xmm0, %rax    # data[i+3]

    incq    (%r15, %rbx, 8)
    incq    (%r15, %rax, 8)

    addq    $32, %r9

    decq    %rcx
    jnz     .Lvector_loop

.Lremainder_scalar:
    testq   %r8, %r8
    jz      .Ldone

.Lscalar_loop:
    movq    (%r9), %rax
    incq    (%r15, %rax, 8)

    addq    $8, %r9
    decq    %r8
    jnz     .Lscalar_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size histogram, .-histogram
