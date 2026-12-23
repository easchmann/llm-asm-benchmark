    .text
    .globl histogram
    .type   histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    # Keep the base pointer of hist in r8 for phase 2.
    movq    %rcx, %r8

    # ---- Phase 1: zero all nbins elements of hist ----
    # First clear 4 elements (32 bytes) at a time with SSE2.
    movq    %rdx, %rax
    shrq    $2, %rax            # number of 4-element blocks
    je      .Lzero_tail_prep
    pxor    %xmm0, %xmm0
.Lzero_vec:
    movdqu  %xmm0, (%rcx)
    addq    $16, %rcx
    decq    %rax
    jnz     .Lzero_vec
.Lzero_tail_prep:
    andl    $3, %edx            # nbins & 3 remaining elements
    je      .Lcount_setup
    xorl    %eax, %eax
.Lzero_tail:
    movq    %rax, (%rcx)
    addq    $8, %rcx
    decl    %edx
    jnz     .Lzero_tail

    # ---- Phase 2: histogram bin counting ----
.Lcount_setup:
    movq    %rdi, %r10          # loop counter i
    testq   %r10, %r10
    je      .Ldone
.Lcount_loop:
    movq    (%rsi), %rax        # bin index = data[i]
    incq    (%r8,%rax,8)        # hist[bin] += 1
    addq    $8, %rsi
    decq    %r10
    jnz     .Lcount_loop
.Ldone:
    ret

    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
