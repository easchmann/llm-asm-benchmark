/* void prefix_sum(long n, const long *a, long *out)
 *
 * n   : %rdi
 * a   : %rsi
 * out : %rdx
 *
 * Computes out[i] = a[0] + a[1] + ... + a[i].
 * Main loop processes 4 elements per iteration with AVX2,
 * remaining n % 4 elements are handled by a scalar loop.
 */
        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        movq    %rdi, %rcx
        shrq    $2, %rcx                # rcx = n / 4 (number of 4-element blocks)
        je      .Lscalar_start
        vpxor   %xmm0, %xmm0, %xmm0     # ymm0 = running sum broadcast to all lanes
        .p2align 4
.Lvec_loop:
        vmovdqu (%rsi), %ymm1           # [x0, x1, x2, x3]
        vpslldq $8, %ymm1, %ymm2        # [0, x0 | 0, x2]   (per 128-bit lane)
        vpaddq  %ymm2, %ymm1, %ymm1     # [x0, x0+x1 | x2, x2+x3]
        vpermq  $0x50, %ymm1, %ymm2     # [p0, p0, p1, p1]  (p1 = x0+x1)
        vpaddq  %ymm1, %ymm2, %ymm2
        vpblendd $0xF0, %ymm2, %ymm1, %ymm1
                                        # [p0, p1, p1+x2, p1+x2+x3]
        vpaddq  %ymm0, %ymm1, %ymm1     # add running sum of previous blocks
        vmovdqu %ymm1, (%rdx)
        vpermq  $0xFF, %ymm1, %ymm0     # broadcast new running sum (lane 3)
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jne     .Lvec_loop
        vzeroupper
        vmovq   %xmm0, %rax             # scalar running sum
        jmp     .Ltail
.Lscalar_start:
        xorl    %eax, %eax              # running sum = 0
.Ltail:
        andl    $3, %edi                # rdi = n % 4  (write to edi zero-extends)
        je      .Ldone
.Lscalar_loop:
        addq    (%rsi), %rax
        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jne     .Lscalar_loop
.Ldone:
        ret
        .size   prefix_sum, .-prefix_sum
        .section .note.GNU-stack,"",@progbits
