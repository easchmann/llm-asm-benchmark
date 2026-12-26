# prefix_sum: void prefix_sum(long n, const long *a, long *out)
#
# System V AMD64 ABI:
#   rdi = n  (>= 1)
#   rsi = a  (n longs, read-only)
#   rdx = out (n longs, write-only, does not overlap a)
#
# Strategy: AVX2 main loop scanning 4 longs (32 bytes) per iteration with an
# in-register inclusive scan plus a broadcast running total; scalar loop for
# the final n % 4 elements. 64-bit wraparound addition is associative, so the
# reassociated in-block sums are bit-identical to the sequential definition.
# Uses only caller-saved registers; nothing is pushed or popped.

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    # rcx = vector bound = n rounded down to a multiple of 4
    movq    %rdi, %rcx
    andq    $-4, %rcx

    xorl    %eax, %eax              # rax = i = 0 (element index)
    vpxor   %ymm2, %ymm2, %ymm2     # ymm2 = running total s, broadcast (0)
    vpxor   %ymm3, %ymm3, %ymm3     # ymm3 = zero constant for blend mask

    # ---------------- main AVX2 loop: 4 elements per iteration ----------------
.Lvec_loop:
    cmpq    %rcx, %rax
    jae     .Lvec_done

    vmovdqu (%rsi,%rax,8), %ymm0    # ymm0 = [a0, a1, a2, a3]

    # Inclusive scan within the 4-element block.
    vpslldq $8, %ymm0, %ymm1        # ymm1 = [0, a0, 0, a2]
    vpaddq  %ymm1, %ymm0, %ymm0     # ymm0 = [a0, a0+a1, a2, a2+a3]

    vpermq  $0x55, %ymm0, %ymm1     # ymm1 = [x, x, x, x], x = a0+a1
    vpblendd $0xF0, %ymm1, %ymm3, %ymm1   # ymm1 = [0, 0, x, x]
    vpaddq  %ymm1, %ymm0, %ymm0     # ymm0 = full inclusive scan of block

    # Add running total from all previous blocks and store.
    vpaddq  %ymm2, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx,%rax,8)

    # New running total = last lane, broadcast to all lanes.
    vpermq  $0xFF, %ymm0, %ymm2

    addq    $4, %rax
    jmp     .Lvec_loop

    # ---------------- scalar remainder: n % 4 elements ----------------
.Lvec_done:
    vmovq   %xmm2, %r8              # r8 = s (running sum; 0 if loop ran 0 times)

.Ltail_loop:
    cmpq    %rdi, %rax
    jae     .Ldone
    movq    (%rsi,%rax,8), %r9      # r9 = a[i]
    addq    %r9, %r8                # s += a[i]
    movq    %r8, (%rdx,%rax,8)      # out[i] = s
    incq    %rax
    jmp     .Ltail_loop

.Ldone:
    vzeroupper                      # avoid AVX/SSE transition penalty in caller
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
