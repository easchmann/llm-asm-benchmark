# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y[i] = sum_{j=0..i} L[i][j] * x[j]  (lower triangular L, row-major).
# Entries of L above the diagonal are ignored. y is write-only.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses only AVX (256-bit) instructions, no FMA, no AVX-512.

    .text
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    push %rbx
    mov  %rsi, %rbx           # rbx = L base pointer (callee-saved)
    xor  %r11d, %r11d         # r11 = i (row index)

.Lrow_loop:
    # r8 = &L[i][0] = L + i*n*8
    mov  %r11, %rax
    imul %rdi, %rax
    lea  (%rbx,%rax,8), %r8   # r8 = row pointer

    mov  %rdx, %r9            # r9 = x pointer, reset every row
    lea  1(%r11), %r10        # r10 = number of columns to process (i+1)

    vpxor %ymm0, %ymm0, %ymm0 # ymm0 = vector accumulator (4 partial sums)
    vxorpd %xmm4, %xmm4, %xmm4# xmm4 = scalar accumulator for the tail

.Lblock4:
    cmp  $4, %r10
    jb   .Lremainder

    # ymm2 = row chunk * x chunk ; ymm0 += ymm2
    vmovupd (%r8), %ymm1
    vmulpd (%r9), %ymm1, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add  $32, %r8
    add  $32, %r9
    sub  $4, %r10
    jmp  .Lblock4

.Lremainder:
    # Handle remaining 0..3 elements scalar
    test %r10, %r10
    je   .Lstore
    vmovsd (%r8), %xmm1
    vmulsd (%r9), %xmm1, %xmm2
    vaddsd %xmm2, %xmm4, %xmm4
    add  $8, %r8
    add  $8, %r9
    dec  %r10
    jmp  .Lremainder

.Lstore:
    # Horizontal sum of the 4 accumulator lanes:
    # xmm0 = [a0, a1], xmm1 = [a2, a3]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0     # xmm0 = [a0+a2, a1+a3]
    # vhaddpd: low lane = high lane + low lane => total sum
    vhaddpd %xmm0, %xmm0, %xmm0    # xmm0 low = (a0+a2)+(a1+a3)
    vaddsd %xmm4, %xmm0, %xmm0     # add scalar tail accumulator
    vmovsd %xmm0, (%rcx)           # y[i] = result
    add  $8, %rcx

    inc  %r11
    cmp  %rdi, %r11
    jb   .Lrow_loop

    vzeroupper
    pop  %rbx
    ret
    .size trmv, .-trmv
