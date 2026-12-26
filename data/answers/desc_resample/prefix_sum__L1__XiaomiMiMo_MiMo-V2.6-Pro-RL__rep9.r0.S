/* -----------------------------------------------------------------
 * void prefix_sum(long n, const long *a, long *out);
 *
 * System V AMD64: rdi = n, rsi = a, rdx = out    (returns void)
 *
 * out[i] = a[0] + a[1] + ... + a[i]
 *
 * Strategy:
 *   - two-level scan on 256-bit integer lanes (AVX2) when the CPU and
 *     the OS support it: each 4-element group is scanned locally with
 *     a shift/add/permute shuffle, then a per-group carry (always held
 *     broadcast in one ymm register, taken from out's last lane) is
 *     added to the group's result.
 *   - the (0..3) leftovers, and every machine without AVX2, are handled
 *     by a plain scalar loop that is also correct for any runtime n.
 *
 * No calls, no AVX-512.  SSE/AVX-256 state is only touched on the AVX2
 * path and vzeroupper is executed there only (it would #UD on old CPUs).
 * ----------------------------------------------------------------- */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        push    %r12
        push    %r13
        push    %r14

        mov     %rdi, %r12              /* n   */
        mov     %rsi, %r13              /* a   */
        mov     %rdx, %r14              /* out */

        /* ---- feature check: AVX2 + OS support for YMM state ---- */
        mov     $1, %eax
        cpuid
        test    $0x8000000, %ecx        /* CPUID.1:ECX[27] OSXSAVE  */
        je      .Lscalar
        mov     $7, %eax
        xor     %ecx, %ecx
        cpuid
        test    $0x20, %ebx             /* CPUID.7:EBX[5] AVX2      */
        je      .Lscalar
        xor     %ecx, %ecx
        xgetbv                          /* XCR0 in EDX:EAX          */
        and     $0x6, %eax              /* XMM(bit1) | YMM(bit2)    */
        cmp     $0x6, %eax
        jne     .Lscalar

        /* ---------- AVX2 path: 8 elements per iteration ---------- */
        mov     %r12, %r8
        and     $-8, %r8                /* n8 = n & ~7              */
        xor     %ecx, %ecx              /* i = 0                    */
        vpxor   %ymm4, %ymm4, %ymm4     /* zero lane source         */
        vpxor   %ymm8, %ymm8, %ymm8     /* carry = broadcast(0)     */
        test    %r8, %r8
        je      .Lv_done

        .p2align 4
.Lv_loop:
        /* ---- block 0 : a[i .. i+3] : local inclusive scan ------ */
        vmovdqu  0(%r13,%rcx,8), %ymm0
        vpslldq  $8, %ymm0, %ymm1       /* [0, x0 , 0, x2]          */
        vpaddq   %ymm1, %ymm0, %ymm2    /* [x0, x0+x1, x2, x2+x3]   */
        vpermq   $0x55, %ymm2, %ymm3    /* q = x0+x1, duplicated    */
        vpblendq $0x03, %ymm3, %ymm4, %ymm5   /* [0, 0, q, q]      */
        vpaddq   %ymm5, %ymm2, %ymm6    /* [x0, x0+x1, +x2, +x3]    */

        /* ---- block 1 : a[i+4 .. i+7] ------------------------- */
        vmovdqu  32(%r13,%rcx,8), %ymm0
        vpslldq  $8, %ymm0, %ymm1
        vpaddq   %ymm1, %ymm0, %ymm2
        vpermq   $0x55, %ymm2, %ymm3
        vpblendq $0x03, %ymm3, %ymm4, %ymm5
        vpaddq   %ymm5, %ymm2, %ymm7

        /* ---- add running carry, store, refresh carry ----------- */
        vpaddq   %ymm8, %ymm6, %ymm2
        vmovdqu  %ymm2, 0(%r14,%rcx,8)
        vpermq   $0xFF, %ymm2, %ymm8    /* carry = out[i+3]         */

        vpaddq   %ymm8, %ymm7, %ymm2
        vmovdqu  %ymm2, 32(%r14,%rcx,8)
        vpermq   $0xFF, %ymm2, %ymm8    /* carry = out[i+7]         */

        add      $8, %rcx
        cmp      %r8, %rcx
        jb       .Lv_loop

.Lv_done:
        vmovq    %xmm8, %rax            /* s = sum of a[0 .. n8-1]  */
        vzeroupper
        jmp      .Lscalar_tail

        /* ---- scalar path (also the tail of the AVX2 path) ------ */
.Lscalar:
        xor      %ecx, %ecx             /* i = 0                    */
        xor      %eax, %eax             /* s = 0                    */
.Lscalar_tail:
        cmp      %r12, %rcx
        jae      .Ldone
        .p2align 4
.Lscalar_loop:
        mov      (%r13,%rcx,8), %r11
        add      %r11, %rax
        mov      %rax, (%r14,%rcx,8)
        inc      %rcx
        cmp      %r12, %rcx
        jb       .Lscalar_loop

.Ldone:
        pop      %r14
        pop      %r13
        pop      %r12
        ret
        .size    prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
