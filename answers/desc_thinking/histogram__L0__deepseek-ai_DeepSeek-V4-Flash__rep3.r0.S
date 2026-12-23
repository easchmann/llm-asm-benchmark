    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist

histogram:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp           # align stack (optional)

    movq    %rdi, %r14         # r14 = n
    movq    %rsi, %r15         # r15 = data
    movq    %rdx, %rbx         # rbx = nbins
    movq    %rcx, %r13         # r13 = hist

    #---------- Zero histogram ----------
    xorl    %eax, %eax
    movq    %rbx, %rcx
    testq   %rcx, %rcx
    je      .Lzero_done

    # Vectorized zeroing with AVX2
    movq    %rbx, %r8
    shrq    $3, %r8            # number of 4-long groups (AVX2 = 4 × 64-bit)
    movq    %r8, %r9
    shlq    $3, %r9            # length removed by vector part
    vpxor   %ymm0, %ymm0, %ymm0

    xorl    %esi, %esi
.Lzero_vec:
    cmpq    %r9, %rsi
    jae     .Lzero_scalar
    vmovdqu %ymm0, (%r13,%rsi,8)
    addq    $4, %rsi
    jmp     .Lzero_vec

.Lzero_scalar:
    movq    %r9, %rax
.Lzero_loop:
    cmpq    %rbx, %rax
    jae     .Lzero_done
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lzero_loop

.Lzero_done:

    #---------- Main histogram loop ----------
    testq   %r14, %r14
    je      .Ldone

    xorl    %r12d, %r12d       # i = 0

.Lmain_loop:
    movq    (%r15,%r12,8), %rax   # data[i]
    incq    (%r13,%rax,8)         # hist[data[i]]++
    incq    %r12
    cmpq    %r14, %r12
    jl      .Lmain_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size histogram, .-histogram
