        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4

trmv:
        # Inputs: RDI = n, RSI = L, RDX = x, RCX = y
        # Caller-saved registers only; everything fits without pushing anything.
        xorl    %r8d, %r8d              # i = 0

.Louter:
        leaq    1(%r8), %r9             # k = i + 1 = number of useful elements in row i
        vxorpd  %xmm0, %xmm0, %xmm0     # accumulator = 0 (zeroes full ymm0)
        xorl    %r10d, %r10d            # R10 = byte offset into row / x = 0
        movq    %r9, %r11
        shrq    $2, %r11                # R11 = number of 4-double vector blocks
        jz      .Ltail                  # row shorter than 4 elements: scalar tail only

.Lvloop:
        vmovupd (%rsi,%r10), %ymm2      # L[i][j .. j+3] (4 doubles, unaligned)
        vmovupd (%rdx,%r10), %ymm3      # x[j .. j+3]
        vmulpd  %ymm3, %ymm2, %ymm2     # 4 products
        vaddpd  %ymm2, %ymm0, %ymm0     # accumulate
        addq    $32, %r10               # next block of 4 doubles
        decq    %r11
        jnz     .Lvloop

.Ltail:
        # Scalar tail: (k & 3) elements, starting at byte offset 8*(k & ~3),
        # which is exactly where the vector part stopped (R10 already holds it).
        # Reads only j <= i, so the garbage upper-triangle values are never touched.
        movq    %r9, %r11
        andq    $3, %r11
        jz      .Lreduce
.Lsloop:
        vmovsd  (%rsi,%r10), %xmm2      # L[i][j]
        vmulsd  (%rdx,%r10), %xmm2, %xmm2   # * x[j]
        vaddsd  %xmm2, %xmm0, %xmm0     # accumulate
        addq    $8, %r10
        decq    %r11
        jnz     .Lsloop

.Lreduce:
        # Horizontal reduction of ymm0 into xmm0 low lane
        vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 128 bits of ymm0
        vaddpd  %xmm0, %xmm1, %xmm1     # xmm1 = [a0+a2, a1+a3]
        vhaddpd %xmm1, %xmm1, %xmm1     # low lane = complete sum
        vmovsd  %xmm1, (%rcx)           # y[i] = result (write-only; never read y)

        # Advance outer state: i++, y++, row of L += n*8 bytes
        incq    %r8
        addq    $8, %rcx
        movq    %rdi, %rax
        shlq    $3, %rax                # n*8 = row stride in bytes
        addq    %rax, %rsi
        cmpq    %rdi, %r8
        jb      .Louter

        vzeroupper
        ret

        .size   trmv, .-trmv
