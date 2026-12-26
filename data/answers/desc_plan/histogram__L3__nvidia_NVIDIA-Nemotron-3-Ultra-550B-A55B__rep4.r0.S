.section .text
.global histogram
.type histogram, @function
histogram:
    pushq   %rbx                # save callee-saved RBX

    # Zero histogram using AVX2 (4 bins per iteration)
    vxorpd  %ymm0, %ymm0, %ymm0 # YMM0 = 0
    movq    %rdx, %r8           # R8 = nbins (remaining bins to zero)
    movq    %rcx, %rbx          # RBX = hist base pointer (save original)
    movq    %rbx, %rcx          # RCX = current write pointer (start at hist)

    # Vector zeroing loop: process 4 bins (32 bytes) per iteration
    cmpq    $4, %r8
    jl      .Lzero_remainder    # if nbins < 4, skip vector loop
.Lzero_vector:
    vmovdqu %ymm0, (%rcx)       # store 4 zeros (unaligned)
    addq    $32, %rcx           # advance pointer by 32 bytes
    subq    $4, %r8             # decrement remaining bins by 4
    cmpq    $4, %r8
    jge     .Lzero_vector

    # Scalar remainder loop for 0-3 bins
.Lzero_remainder:
    testq   %r8, %r8
    jz      .Lzero_done
.Lzero_scalar:
    movq    $0, (%rcx)          # store one zero (8 bytes)
    addq    $8, %rcx
    decq    %r8
    jnz     .Lzero_scalar

.Lzero_done:
    # Histogram counting loop (scalar)
    movq    %rbx, %rcx          # RCX = hist base pointer
    testq   %rdi, %rdi          # n >= 1 per spec, but guard anyway
    jz      .Lhist_done
.Lhist_loop:
    movq    (%rsi), %rax        # load data value (0 <= value < nbins)
    incq    (%rcx,%rax,8)       # hist[value]++
    addq    $8, %rsi            # next data element
    decq    %rdi                # decrement element counter
    jnz     .Lhist_loop

.Lhist_done:
    popq    %rbx                # restore RBX
    ret
.size histogram, .-histogram
