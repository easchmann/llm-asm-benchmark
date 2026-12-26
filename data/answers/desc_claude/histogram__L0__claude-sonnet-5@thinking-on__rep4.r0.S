    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    # ---- Zero out hist[0..nbins-1] ----
    xorq    %rax, %rax          # rax = index into hist
    vpxor   %ymm0, %ymm0, %ymm0 # zero vector

    movq    %rdx, %r8
    shrq    $2, %r8             # r8 = number of 4-element chunks

.Lzero_vec_loop:
    testq   %r8, %r8
    jz      .Lzero_rem
    vmovdqu %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    decq    %r8
    jmp     .Lzero_vec_loop

.Lzero_rem:
    cmpq    %rdx, %rax
    jge     .Lzero_done
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzero_rem

.Lzero_done:
    vzeroupper

    # ---- Build histogram ----
    xorq    %r8, %r8            # i = 0
    testq   %rdi, %rdi
    jle     .Lhist_done

.Lhist_loop:
    movq    (%rsi,%r8,8), %r9   # r9 = data[i]
    incq    (%rcx,%r9,8)        # hist[data[i]]++
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lhist_loop

.Lhist_done:
    ret

    .size histogram, .-histogram
