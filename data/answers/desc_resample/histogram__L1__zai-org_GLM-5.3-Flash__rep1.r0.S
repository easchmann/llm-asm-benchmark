# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: n=%rdi, data=%rsi, nbins=%rdx, hist=%rcx
# Uses only SSE2 integer instructions.

    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Save hist base pointer for the counting loop.
    movq    %rcx, %r9               # r9 = hist

    # ---- Phase 1: zero hist[0 .. nbins-1] ----
    pxor    %xmm0, %xmm0            # xmm0 = 0 (16 zero bytes)
    xorl    %eax, %eax              # rax = 0 (scalars zero qwords)

.Lzero_vec:
    cmpq    $2, %rdx
    jl      .Lzero_scalar
    movdqu  %xmm0, (%rcx)           # zero two histogram entries
    addq    $16, %rcx
    subq    $2, %rdx
    jmp     .Lzero_vec

.Lzero_scalar:
    testq   %rdx, %rdx
    jz      .Lzero_done
    movq    %rax, (%rcx)            # zero one histogram entry
    addq    $8, %rcx
    decq    %rdx
    jmp     .Lzero_scalar

.Lzero_done:
    # ---- Phase 2: count ----
    # rsi = current data pointer, r8 = one-past-the-end of data
    leaq    (%rsi,%rdi,8), %r8      # r8 = data + n

.Lhist_loop:
    cmpq    %r8, %rsi
    jae     .Ldone

    movq    (%rsi), %rax            # rax = data[i]
    addq    $8, %rsi
    incq    (%r9,%rax,8)            # hist[data[i]]++

    cmpq    %r8, %rsi
    jae     .Ldone

    movq    (%rsi), %rax            # rax = data[i+1]
    addq    $8, %rsi
    incq    (%r9,%rax,8)            # hist[data[i+1]]++

    jmp     .Lhist_loop

.Ldone:
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
