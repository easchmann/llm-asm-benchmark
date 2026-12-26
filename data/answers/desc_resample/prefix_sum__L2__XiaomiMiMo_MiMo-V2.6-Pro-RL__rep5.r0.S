# prefix_sum(long n, const long *a, long *out)  -- System V AMD64
#   rdi = n, rsi = a, rdx = out
#   out[i] = sum_{j=0..i} a[j]   (inclusive prefix sum, signed 64-bit)
#
#   Uses SSE2/AVX/AVX2 only (never AVX-512), calls nothing,
#   touches no callee-saved registers.

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        testq   %rdi, %rdi
        jle     .Ldone                      # nothing to do for n <= 0

        vpxor   %ymm8, %ymm8, %ymm8         # broadcast running carry = 0

        cmpq    $8, %rdi
        jl      .Ltail                      # short input -> scalar path

        .p2align 4
.Lvloop:
        # ---------- block 0 : a[0..3] ----------
        vmovdqu (%rsi), %ymm0               # a0 a1 a2 a3
        vpslldq $8, %ymm0, %ymm1            # per 128-bit lane: (0,a0) (0,a2)
        vpaddq  %ymm1, %ymm0, %ymm2         # a0, a0+a1, a2, a2+a3
        vpermq  $0x55, %ymm2, %ymm3         # (a0+a1) in every lane
        vperm2i128 $0x08, %ymm3, %ymm3, %ymm3   # 0, 0, (a0+a1), (a0+a1)
        vpaddq  %ymm3, %ymm2, %ymm2         # inclusive scan of these 4
        vpaddq  %ymm8, %ymm2, %ymm2         # add previous running carry
        vpermq  $0xFF, %ymm2, %ymm8         # carry = total after these 4
        vmovdqu %ymm2, (%rdx)

        # ---------- block 1 : a[4..7] ----------
        vmovdqu 32(%rsi), %ymm4
        vpslldq $8, %ymm4, %ymm5
        vpaddq  %ymm5, %ymm4, %ymm6
        vpermq  $0x55, %ymm6, %ymm7
        vperm2i128 $0x08, %ymm7, %ymm7, %ymm7
        vpaddq  %ymm7, %ymm6, %ymm6
        vpaddq  %ymm8, %ymm6, %ymm6
        vpermq  $0xFF, %ymm6, %ymm8
        vmovdqu %ymm6, 32(%rdx)

        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %rdi
        cmpq    $8, %rdi
        jge     .Lvloop

.Ltail:
        vmovq   %xmm8, %rax                 # scalar carry
        testq   %rdi, %rdi
        jle     .Ldone
.Lsc:
        addq    (%rsi), %rax
        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lsc

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section        .note.GNU-stack,"",@progbits
