.section .text
.globl trmv
.type trmv, @function
trmv:
    # void trmv(long n, const double *L, const double *x, double *y)
    # RDI = n, RSI = L, RDX = x, RCX = y
    # All registers used are caller-saved per System V AMD64 ABI.
    # No stack frame needed.

    xorq    %r8, %r8            # i = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # zero accumulator (will be reused)

.outer_loop:
    # Compute row_ptr_base = L + i * n * 8
    movq    %r8, %rax
    imulq   %rdi, %rax          # rax = i * n
    shlq    $3, %rax            # rax *= 8 (sizeof(double))
    addq    %rsi, %rax          # rax = L + i*n*8
    movq    %rax, %r9           # r9 = current L pointer (row start)
    movq    %rdx, %r10          # r10 = current x pointer (x start)

    # vec_count = (i + 1) / 4
    movq    %r8, %rax
    incq    %rax                # rax = i + 1
    movq    %rax, %r11          # save i+1 for remainder calculation
    shrq    $2, %rax            # rax = vec_count
    movq    %rax, %r11          # r11 = vec_count

    # Zero vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vectorized dot product loop (4 doubles per iteration)
    testq   %r11, %r11
    jz      .vec_done
.vec_loop:
    vmovupd (%r9), %ymm1        # load 4 doubles from L
    vmovupd (%r10), %ymm2       # load 4 doubles from x
    vmulpd  %ymm2, %ymm1, %ymm1 # multiply
    vaddpd  %ymm1, %ymm0, %ymm0 # accumulate
    addq    $32, %r9            # advance L pointer by 4*8
    addq    $32, %r10           # advance x pointer by 4*8
    decq    %r11
    jnz     .vec_loop

.vec_done:
    # Horizontal sum of 4 partial sums in ymm0 -> xmm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vextractf128 $0, %ymm0, %xmm0   # xmm0[0] = total vector sum

    # Remainder elements: (i + 1) % 4
    movq    %r8, %rax
    incq    %rax
    andq    $3, %rax
    movq    %rax, %r11          # r11 = remainder count
    testq   %r11, %r11
    jz      .rem_done
.rem_loop:
    vmovsd  (%r9), %xmm1        # load L element
    vmulsd  (%r10), %xmm1, %xmm1# multiply by x element
    vaddsd  %xmm1, %xmm0, %xmm0 # accumulate
    addq    $8, %r9
    addq    $8, %r10
    decq    %r11
    jnz     .rem_loop

.rem_done:
    # Store result to y[i]
    movq    %r8, %rax
    shlq    $3, %rax            # rax = i * 8
    addq    %rcx, %rax          # rax = y + i*8
    vmovsd  %xmm0, (%rax)       # store y[i]

    # Next row
    incq    %r8
    cmpq    %rdi, %r8
    jl      .outer_loop

    vzeroupper                  # clean up upper YMM state
    ret

.size trmv, .-trmv
