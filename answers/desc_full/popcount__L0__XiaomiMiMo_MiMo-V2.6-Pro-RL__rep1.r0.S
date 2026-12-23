/*
 *  void popcount(long n, const unsigned long *a, long *counts);
 *
 *  System V AMD64:  rdi = n,  rsi = a,  rdx = counts
 *
 *  counts[i] = number of 1-bits in a[i]   (counts never overlaps a)
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 4
popcount:
        pushq   %rbx                    /* CPUID destroys EBX        */
        movq    %rdx, %r11              /* counts, safe from CPUID   */

        /* ---------- feature detection ----------
         * fast path needs AVX2 and OS support for the ymm state;
         * otherwise every element is done with scalar SWAR code.     */
        movl    $1, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $(1 << 27), %ecx        /* OSXSAVE                   */
        jz      .Lscalar
        testl   $(1 << 28), %ecx        /* AVX                       */
        jz      .Lscalar
        xorl    %ecx, %ecx
        xgetbv
        andl    $6, %eax                /* XMM|YMM state enabled?    */
        cmpl    $6, %eax
        jne     .Lscalar
        xorl    %eax, %eax
        xorl    %ecx, %ecx
        cpuid
        cmpl    $7, %eax                /* leaf 7 present?           */
        jb      .Lscalar
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $(1 << 5), %ebx         /* AVX2                      */
        jz      .Lscalar

        /* ---------- fast path: 4 words (32 bytes) per iteration ---------- */
        movq    %rsi, %rax              /* a                         */
        movq    %rdi, %r8               /* n                         */
        shrq    $2, %r8                 /* n / 4                     */
        je      .Ltail

        vmovdqu .Llut(%rip), %ymm4      /* nibble popcount table     */
        vpxor   %ymm5, %ymm5, %ymm5
        .p2align 4
.Lloop4:
        vmovdqu (%rax), %ymm0
        vpshufb %ymm0, %ymm4, %ymm1     /* popcount of low nibbles   */
        vpsrlq  $4, %ymm0, %ymm2
        vpshufb %ymm2, %ymm4, %ymm2     /* popcount of high nibbles  */
        vpaddb  %ymm2, %ymm1, %ymm1     /* popcount of each byte     */
        vpsadbw %ymm5, %ymm1, %ymm1     /* sum 8 bytes -> one word   */
        vmovdqu %ymm1, (%r11)
        addq    $32, %rax
        addq    $32, %r11
        decq    %r8
        jnz     .Lloop4

        andq    $3, %rdi                /* elements left over        */

        /* ---------- scalar tail (and fallback): SWAR popcount ---------- */
.Ltail:
        testq   %rdi, %rdi
        je      .Lreturn
        movabsq $0x5555555555555555, %rcx
        movabsq $0x3333333333333333, %rdx
        movabsq $0x0F0F0F0F0F0F0F0F, %rsi
        movabsq $0x0101010101010101, %rbx
        .p2align 4
.Lswar:
        movq    (%rax), %r8             /* v                         */
        movq    %r8, %r9
        shrq    $1, %r9
        andq    %rcx, %r9
        subq    %r9, %r8                /* 2-bit groups              */
        movq    %r8, %r9
        shrq    $2, %r9
        andq    %rdx, %r9
        andq    %rdx, %r8
        addq    %r9, %r8                /* 4-bit groups              */
        movq    %r8, %r9
        shrq    $4, %r9
        addq    %r9, %r8
        andq    %rsi, %r8               /* byte sums                 */
        imulq   %rbx, %r8
        shrq    $56, %r8
        movq    %r8, (%r11)
        addq    $8, %rax
        addq    $8, %r11
        decq    %rdi
        jnz     .Lswar

.Lreturn:
        popq    %rbx
        ret

.Lscalar:
        movq    %rsi, %rax
        jmp     .Ltail

        .size   popcount, .-popcount

        .section .rodata
        .p2align 5
.Llut:
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

        .section .note.GNU-stack,"",@progbits
