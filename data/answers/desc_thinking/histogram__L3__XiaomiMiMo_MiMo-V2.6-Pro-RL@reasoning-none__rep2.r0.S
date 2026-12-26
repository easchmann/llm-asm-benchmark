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

        cmp     $4, %r9
        jb      .Lzero_small

        vpxor   %ymm0, %ymm0, %ymm0
        mov     %r9, %rax
        shr     $2, %rax                  # full 4-element blocks
        mov     %rax, %r10
        shl     $2, %rax
        sub     %rax, %r9                 # remainder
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
        # 2) Build the histogram
        # ===========================================================
        test    %rdi, %rdi
        jz      .Ldone

        mov     %rsi, %r8                 # r8 = data pointer
        mov     %rdi, %r9                 # r9 = remaining elements

        cmp     $4, %r9
        jb      .Lscalar_tail

        # ---------------- vectorized loop (4 x 64-bit) ----------------
        vpxor   %ymm15, %ymm15, %ymm15    # zero constant

.Lvec:
        vmovdqu (%r8), %ymm0              # 4 values
        add     $32, %r8

        vpsllq  $3, %ymm0, %ymm1          # byte offsets = val * 8

        # gather hist[val] -> ymm2
        vpcmpeqq %ymm15, %ymm15, %ymm5    # all-ones mask
        vpxor   %ymm2, %ymm2, %ymm2       # dest
        vpgatherqq %ymm2, (%rcx, %ymm1, 1), %ymm5

        # ymm2 += 1  (per lane)
        vpcmpeqq %ymm15, %ymm15, %ymm5
        vpsrlq  $63, %ymm5, %ymm5         # all lanes = 1
        vpaddq  %ymm2, %ymm5, %ymm2

        # scatter back to hist[val]
        vpcmpeqq %ymm15, %ymm15, %ymm5
        vpscatterqq %ymm2, (%rcx, %ymm1, 1), %ymm5

        sub     $4, %r9
        cmp     $4, %r9
        jae     .Lvec

        # ---------------- scalar tail ----------------
.Lscalar_tail:
        test    %r9, %r9
        jz      .Ldone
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
