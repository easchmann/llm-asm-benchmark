# popcount(long n, const unsigned long *a, long *counts)
# x86-64 System V, GNU as, AT&T syntax.
#
# counts[i] = number of set bits in a[i], for 0 <= i < n.
#
# Implementation:
#   * AVX2 loop processes 4 words (32 bytes) per iteration using the
#     64-bit-lane SWAR shift-and-mask algorithm (no popcnt, no pshufb).
#   * The remaining 0..3 words are handled by plain scalar integer code
#     with the same algorithm.
#   * No callee-saved registers and no stack are used, no calls are made.

        .text
        .globl  popcount
        .type   popcount,@function
popcount:
        # %rdi = n (>= 1), %rsi = a, %rdx = counts
        movq    %rdi, %rcx              # %rcx = n
        shrq    $2, %rcx                # %rcx = q = n / 4
        movq    %rdi, %r8               # %r8  = n
        andq    $3, %r8                 # %r8  = r = n & 3
        xorl    %eax, %eax              # %rax = running byte offset

        # vector constants, broadcast to the whole ymm register
        vpbroadcastq .LC0(%rip), %ymm3  # 0x5555555555555555
        vpbroadcastq .LC1(%rip), %ymm4  # 0x3333333333333333
        vpbroadcastq .LC2(%rip), %ymm5  # 0x0f0f0f0f0f0f0f0f
        vpbroadcastq .LC3(%rip), %ymm6  # 0x000000000000007f

        # scalar tail constants: these are set exactly once and must stay
        # stable for every tail iteration (never re-used as scratch values).
        movabsq $0x5555555555555555, %r11
        movabsq $0x3333333333333333, %r10
        movabsq $0x0f0f0f0f0f0f0f0f, %r9

        testq   %rcx, %rcx
        jz      .Ltail                  # n < 4: only the scalar tail runs

        .p2align 4,,15
.Lvloop:
        vmovdqu (%rsi,%rax), %ymm0      # load 4 unsigned long words

        # step 1: 2-bit popcounts
        vpsrlq  $1, %ymm0, %ymm1
        vpand   %ymm3, %ymm1, %ymm1     # (x >> 1) & 0x5555...
        vpsubq  %ymm1, %ymm0, %ymm0     # x - ((x >> 1) & 0x5555...)

        # step 2: 4-bit popcounts
        vpsrlq  $2, %ymm0, %ymm1
        vpand   %ymm4, %ymm1, %ymm1     # (x >> 2) & 0x3333...
        vpand   %ymm4, %ymm0, %ymm2     #  x        & 0x3333...
        vpaddq  %ymm1, %ymm2, %ymm0

        # step 3: byte popcounts
        vpsrlq  $4, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vpand   %ymm5, %ymm0, %ymm0     # & 0x0f0f...

        # step 4: fold the 8 bytes of each 64-bit lane into its low byte
        vpsrlq  $8, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vpsrlq  $16, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vpsrlq  $32, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0

        # step 5: keep only the low byte of each lane (value 0..64)
        vpand   %ymm6, %ymm0, %ymm0

        vmovdqu %ymm0, (%rdx,%rax)      # store 4 long results

        addq    $32, %rax
        decq    %rcx
        jnz     .Lvloop

.Ltail:
        testq   %r8, %r8
        jz      .Ldone

        .p2align 4,,15
.Lsloop:
        movq    (%rsi,%rax), %rdi       # x = a[i]

        # x = x - ((x >> 1) & 0x5555...)
        movq    %rdi, %rcx
        shrq    $1, %rcx
        andq    %r11, %rcx
        subq    %rcx, %rdi

        # x = ((x >> 2) & 0x3333...) + (x & 0x3333...)
        movq    %rdi, %rcx
        shrq    $2, %rcx
        andq    %r10, %rcx
        andq    %r10, %rdi
        addq    %rcx, %rdi

        # x = (x + (x >> 4)) & 0x0f0f...
        movq    %rdi, %rcx
        shrq    $4, %rcx
        addq    %rcx, %rdi
        andq    %r9, %rdi

        # fold the 8 bytes of the 64-bit word into its low byte
        movq    %rdi, %rcx
        shrq    $8, %rcx
        addq    %rcx, %rdi
        movq    %rdi, %rcx
        shrq    $16, %rcx
        addq    %rcx, %rdi
        movq    %rdi, %rcx
        shrq    $32, %rcx
        addq    %rcx, %rdi

        # value is 0..64, drop any echoed bytes above the low one
        andq    $0x7f, %rdi
        movq    %rdi, (%rdx,%rax)

        addq    $8, %rax
        decq    %r8
        jnz     .Lsloop

.Ldone:
        vzeroupper
        ret
        .size   popcount,.-popcount

        .section .rodata
        .align  8
.LC0:   .quad   0x5555555555555555
.LC1:   .quad   0x3333333333333333
.LC2:   .quad   0x0f0f0f0f0f0f0f0f
.LC3:   .quad   0x000000000000007f

        .section .note.GNU-stack,"",@progbits
