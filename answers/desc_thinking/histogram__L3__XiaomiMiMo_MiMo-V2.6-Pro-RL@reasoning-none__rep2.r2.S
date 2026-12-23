        .text
        .globl  histogram
        .type   histogram, @function
histogram:
        # Arguments (System V AMD64):
        #   rdi = n, rsi = data, rdx = nbins, rcx = hist

        # ===========================================================
        # 1) Zero out hist[0 .. nbins-1]
        # ===========================================================
        mov     %rcx, %r8                 # r8  = dest pointer
        mov     %rdx, %r9                 # r9  = remaining to zero

        # Try to zero in 32-byte (4 x 64-bit) chunks, then scalar remainder
        cmp     $4, %r9
        jb      .Lzero_small

        vpxor   %ymm0, %ymm0, %ymm0
        mov     %r9, %rax
        shr     $2, %rax                  # number of 4-element blocks
        mov     %rax, %r10
        shl     $2, %rax
        sub     %rax, %r9                 # remainder count
.Lzero4:
        vmovdqu %ymm0, (%r8)
        add     $32, %r8
        dec     %r10
        jnz     .Lzero4

.Lzero_small:
        test    %r9, %r9
        jz      .Lzero_done
.Lzero1:
        movq    $0, (%r8)
        add     $8, %r8
        dec     %r9
        jnz     .Lzero1

.Lzero_done:

        # ===========================================================
        # 2) Accumulate histogram (scalar loop)
        # ===========================================================
        test    %rdi, %rdi
        jz      .Ldone

        mov     %rsi, %r8                 # r8 = data pointer
        mov     %rdi, %r9                 # r9 = remaining elements

.Lscalar:
        mov     (%r8), %rax
        add     $8, %r8
        addq    $1, (%rcx, %rax, 8)
        dec     %r9
        jnz     .Lscalar

.Ldone:
        vzeroupper
        ret

        .size   histogram, .-histogram
