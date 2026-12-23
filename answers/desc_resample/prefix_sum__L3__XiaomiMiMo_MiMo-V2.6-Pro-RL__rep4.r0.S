        .file   "prefix_sum.S"
        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4

/*
 * void prefix_sum(long n, const long *a, long *out);
 *   %rdi = n, %rsi = a, %rdx = out
 */
prefix_sum:
        pushq   %rbx                       # cpuid clobbers %rbx (non-volatile)

        testq   %rdi, %rdi
        jle     .Lreturn

        # ---- AVX2 available (and YMM state enabled by the OS)? ----
        movl    $1, %eax
        cpuid
        andl    $0x18000000, %ecx          # OSXSAVE (bit 27) | AVX (bit 28)
        cmpl    $0x18000000, %ecx
        jne     .Lsse2
        xorl    %ecx, %ecx
        xgetbv
        andl    $0x06, %eax                # XMM + YMM state enabled
        cmpl    $0x06, %eax
        jne     .Lsse2
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        btl     $5, %ebx                   # AVX2
        jnc     .Lsse2

        # ================ AVX2 path: 4 longs per iteration ================
        movq    %rdi, %r8
        shrq    $2, %r8                    # number of 4-element blocks
        vpxor   %ymm5, %ymm5, %ymm5        # zero vector for the blends
        vpxor   %ymm10, %ymm10, %ymm10     # running total in every lane
        testq   %r8, %r8
        je      .Lavx_tail

        .p2align 4
.Lavx_loop:
        vmovdqu (%rsi), %ymm0              # v = [x0 x1 x2 x3]

        # --- intra-block inclusive prefix sums ---
        vpermq  $0x93, %ymm0, %ymm1        # [x3 x0 x1 x2]
        vpblendd $3, %ymm5, %ymm1, %ymm1   # [ 0 x0 x1 x2]
        vpaddq  %ymm1, %ymm0, %ymm0        # [x0 x0+x1 x1+x2 x2+x3]
        vpermq  $0x4e, %ymm0, %ymm1        # [.. ..  x0  x0+x1]
        vpblendd $15, %ymm5, %ymm1, %ymm1  # [ 0  0  x0  x0+x1]
        vpaddq  %ymm1, %ymm0, %ymm0        # p = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]

        # --- apply the running total and store ---
        vpaddq  %ymm10, %ymm0, %ymm2       # out[i..i+3] = p + acc
        vmovdqu %ymm2, (%rdx)

        # --- advance the scalar chain: acc += block total ---
        vpermq  $0xff, %ymm0, %ymm1        # p[3] in every lane
        vpaddq  %ymm1, %ymm10, %ymm10

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %r8
        jnz     .Lavx_loop

.Lavx_tail:
        vpextrq $0, %xmm10, %r9            # scalar accumulator
        vzeroupper
        movq    %rdi, %r8
        andq    $3, %r8                    # tail length n & 3
        jmp     .Ltail

        # ================ SSE2 path: 2 longs per iteration ================
.Lsse2:
        movq    %rdi, %r8
        shrq    $1, %r8                    # number of 2-element blocks
        pxor    %xmm1, %xmm1               # running total [acc acc]
        testq   %r8, %r8
        je      .Lsse2_tail

        .p2align 4
.Lsse2_loop:
        movdqu  (%rsi), %xmm0              # [x0 x1]
        movdqa  %xmm0, %xmm2
        pslldq  $8, %xmm2                  # [ 0 x0]
        paddq   %xmm2, %xmm0               # p = [x0 x0+x1]
        pshufd  $0xee, %xmm0, %xmm2        # [x0+x1 x0+x1]
        paddq   %xmm1, %xmm0               # add accumulator (old value)
        movdqu  %xmm0, (%rdx)
        paddq   %xmm2, %xmm1               # acc += block total
        addq    $16, %rsi
        addq    $16, %rdx
        decq    %r8
        jnz     .Lsse2_loop

.Lsse2_tail:
        movq    %xmm1, %r9                 # scalar accumulator
        movq    %rdi, %r8
        andq    $1, %r8                    # tail length n & 1

        # ===================== scalar tail =====================
.Ltail:
        testq   %r8, %r8
        jz      .Lreturn
.Ltail_loop:
        movq    (%rsi), %rax
        addq    %r9, %rax
        movq    %rax, (%rdx)
        movq    %rax, %r9
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r8
        jnz     .Ltail_loop

.Lreturn:
        popq    %rbx
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
