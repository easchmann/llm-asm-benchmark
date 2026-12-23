        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4

trmv:
        # Inputs (System V): RDI = n, RSI = L, RDX = x, RCX = y
        # Only caller-saved registers are used; no stack frame needed.
        xorl    %r8d, %r8d              # i = 0
        movq    %rdi, %rax
        shlq    $3, %rax                # RAX = n*8 = row stride of L in bytes

.Louter:
        leaq    1(%r8), %r9             # k = i + 1 (elements of row i with j <= i)
        vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator = 0
        vxorpd  %xmm1, %xmm1, %xmm1     # scalar partial accumulator = 0
        xorl    %r10d, %r10d            # r10 = byte offset into current row / into x
        movq    %r9, %r11
        shrq    $2, %r11                # r11 = number of 4-double vector blocks
        jz      .Ltail                  # fewer than 4 elements: scalar tail only

.Lvloop:
        vmovupd (%rsi,%r10), %ymm2      # L[i][j .. j+3] (4 doubles, unaligned)
        vmovupd (%rdx,%r10), %ymm3      # x[j .. j+3]
        vmulpd  %ymm3, %ymm2, %ymm2     # 4 products
        vaddpd  %ymm2, %ymm0, %ymm0     # accumulate
        addq    $32, %r10
        decq    %r11
        jnz     .Lvloop

        # Horizontal reduction of ymm0 into the scalar partial in xmm1.
        # IMPORTANT: this must happen BEFORE the scalar tail. Any VEX.128
        # write to xmm0 (like vaddsd in the tail loop) zeroes the upper
        # 128 bits of ymm0, which would lose lanes a2/a3 of the sum.
        vextractf128 $1, %ymm0, %xmm2   # xmm2 = [a2, a3]
        vaddpd  %xmm2, %xmm0, %xmm0     # xmm0 = [a0+a2, a1+a3]
        vhaddpd %xmm0, %xmm0, %xmm0     # low lane = a0+a1+a2+a3 (sum of block sums)
        vaddsd  %xmm0, %xmm1, %xmm1     # scalar partial += vector partial

.Ltail:
        # Scalar tail: (k & 3) elements, starting at byte offset 8*(k & ~3),
        # which is exactly where the vector part stopped (r10 already holds it).
        # Only j <= i is touched, so the garbage above the diagonal is never read.
        movq    %r9, %r11
        andq    $3, %r11
        jz      .Lstore
.Lsloop:
        vmovsd  (%rsi,%r10), %xmm2      # L[i][j]
        vmulsd  (%rdx,%r10), %xmm2, %xmm2   # * x[j]
        vaddsd  %xmm2, %xmm1, %xmm1     # accumulate into scalar partial
        addq    $8, %r10
        decq    %r11
        jnz     .Lsloop

.Lstore:
        vmovsd  %xmm1, (%rcx)           # y[i] = result (y is write-only)

        # Advance outer state: i++, y++, row base of L += n*8 bytes
        incq    %r8
        addq    $8, %rcx
        addq    %rax, %rsi
        cmpq    %rdi, %r8
        jb      .Louter

        vzeroupper
        ret

        .size   trmv, .-trmv
