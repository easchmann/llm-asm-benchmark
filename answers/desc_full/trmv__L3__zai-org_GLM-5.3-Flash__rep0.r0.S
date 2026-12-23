# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y[i] = sum_{j=0..i} L[i][j] * x[j]  (lower triangular L, row-major).
# y is written (never read); its initial contents are ignored.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX (no FMA, no AVX-512) so correctness only relies on AVX/AVX2-class
# vector instructions.

    .text
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    push %rbx
    mov  %rsi, %rbx           # rbx = L (base pointer, callee-saved)
    xor  %r11d, %r11d         # r11 = i (row index), starts at 0

.Lrow_loop:
    # r8 = &L[i][0] = L + i*n (byte offset (i*n)*8)
    mov  %r11, %rax
    imul %rdi, %rax
    lea  (%rbx,%rax,8), %r8   # r8 = row pointer

    mov  %rdx, %r9            # r9 = x pointer, reset each row
    lea  1(%r11), %r10        # r10 = number of elements in this row (i+1)

    vpxor %ymm0, %ymm0, %ymm0 # ymm0 = vector accumulator (zero)
    vxorpd %xmm4, %xmm4, %xmm4# xmm4 = scalar accumulator for remainder (zero)

.Lblock4:
    cmp  $4, %r10
    jb   .Lremainder

    # Process 4 elements: L row chunk * x chunk, accumulate
    vmovupd (%r8), %ymm1
    vmovupd (%r9), %ymm2
    vmulpd %ymm1, %ymm1, %ymm2
    vaddpd %ymm0, %ymm0, %ymm1
    add  $32, %r8
    add  $32, %r9
    sub  $4, %r10
    jmp  .Lblock4

.Lremainder:
    # Handle remaining 0..3 elements scalar
    test %r10, %r10
    je   .Lstore
    vmovsd (%r8), %xmm1
    vmovsd (%r9), %xmm2
    vmulsd %xmm1, %xmm1, %xmm2
    vaddsd %xmm4, %xmm4, %xmm1
    add  $8, %r8
    add  $8, %r9
    dec  %r10
    jne  .Lremainder

.Lstore:
    # Horizontal sum of the 4 accumulator lanes
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm0, %xmm1     # xmm0 = [a0+a2, a1+a3]
    vunpckhpd %xmm0, %xmm0, %xmm1  # xmm1 = high double of xmm0
    vaddsd %xmm0, %xmm0, %xmm1     # sum of the two partial sums
    vaddsd %xmm4, %xmm0, %xmm0     # add scalar remainder part (0 if none)
    vmovsd %xmm0, (%rcx)           # y[i] = result
    add  $8, %rcx

    inc  %r11
    cmp  %rdi, %r11
    jb   .Lrow_loop

    pop  %rbx
    ret
    .size trmv, .-trmv
