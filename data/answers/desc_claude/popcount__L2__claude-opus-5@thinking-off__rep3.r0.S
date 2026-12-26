/* call-id: 745192 */
/* void popcount(long n, const unsigned long *a, long *counts)
 *   counts[i] = popcount(a[i])
 *
 * rdi = n, rsi = a, rdx = counts
 *
 * AVX2 path: nibble lookup via vpshufb, then vpsadbw against zero to sum
 * the 8 byte-counts within each qword lane.
 * Scalar fallback: SWAR popcount (no POPCNT instruction used).
 */

        .section .rodata
        .align 32
.Lnib_table:
        /* popcount of each nibble value 0..15, duplicated per 128-bit lane */
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .align 32
.Llow_mask:
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

        .text
        .globl popcount
        .type  popcount, @function
popcount:
        testq   %rdi, %rdi
        jle     .Ldone

        /* Detect AVX2 support: CPUID leaf 7, EBX bit 5, plus OSXSAVE/XGETBV */
        movq    %rbx, -8(%rsp)          /* scratch below red-zone usage */
        movq    %rdi, -16(%rsp)
        movq    %rsi, -24(%rsp)
        movq    %rdx, -32(%rsp)

        movl    $0, %eax
        cpuid
        cmpl    $7, %eax
        jb      .Lno_avx2_restore

        movl    $1, %eax
        movl    $0, %ecx
        cpuid
        testl   $0x08000000, %ecx       /* OSXSAVE */
        jz      .Lno_avx2_restore
        testl   $0x10000000, %ecx       /* AVX */
        jz      .Lno_avx2_restore

        xorl    %ecx, %ecx
        xgetbv
        andl    $6, %eax                /* XMM and YMM state enabled */
        cmpl    $6, %eax
        jne     .Lno_avx2_restore

        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx             /* AVX2 */
        jz      .Lno_avx2_restore

        /* restore args, go vector */
        movq    -8(%rsp), %rbx
        movq    -16(%rsp), %rdi
        movq    -24(%rsp), %rsi
        movq    -32(%rsp), %rdx
        jmp     .Lavx2

.Lno_avx2_restore:
        movq    -8(%rsp), %rbx
        movq    -16(%rsp), %rdi
        movq    -24(%rsp), %rsi
        movq    -32(%rsp), %rdx
        jmp     .Lscalar

/* ---------------- AVX2 vector path ---------------- */
.Lavx2:
        vmovdqa .Lnib_table(%rip), %ymm3
        vmovdqa .Llow_mask(%rip), %ymm4
        vpxor   %xmm5, %xmm5, %xmm5     /* zero */

        xorq    %rcx, %rcx              /* i = 0 */

        movq    %rdi, %rax
        andq    $-16, %rax              /* n rounded down to multiple of 16 */
        jz      .Lv4_head

.Lloop16:
        vmovdqu (%rsi,%rcx,8),   %ymm0
        vmovdqu 32(%rsi,%rcx,8), %ymm1
        vmovdqu 64(%rsi,%rcx,8), %ymm2
        vmovdqu 96(%rsi,%rcx,8), %ymm6

        /* block 0 */
        vpsrlw  $4, %ymm0, %ymm7
        vpand   %ymm4, %ymm0, %ymm8
        vpand   %ymm4, %ymm7, %ymm7
        vpshufb %ymm8, %ymm3, %ymm8
        vpshufb %ymm7, %ymm3, %ymm7
        vpaddb  %ymm7, %ymm8, %ymm8
        vpsadbw %ymm5, %ymm8, %ymm0

        /* block 1 */
        vpsrlw  $4, %ymm1, %ymm7
        vpand   %ymm4, %ymm1, %ymm8
        vpand   %ymm4, %ymm7, %ymm7
        vpshufb %ymm8, %ymm3, %ymm8
        vpshufb %ymm7, %ymm3, %ymm7
        vpaddb  %ymm7, %ymm8, %ymm8
        vpsadbw %ymm5, %ymm8, %ymm1

        /* block 2 */
        vpsrlw  $4, %ymm2, %ymm7
        vpand   %ymm4, %ymm2, %ymm8
        vpand   %ymm4, %ymm7, %ymm7
        vpshufb %ymm8, %ymm3, %ymm8
        vpshufb %ymm7, %ymm3, %ymm7
        vpaddb  %ymm7, %ymm8, %ymm8
        vpsadbw %ymm5, %ymm8, %ymm2

        /* block 3 */
        vpsrlw  $4, %ymm6, %ymm7
        vpand   %ymm4, %ymm6, %ymm8
        vpand   %ymm4, %ymm7, %ymm7
        vpshufb %ymm8, %ymm3, %ymm8
        vpshufb %ymm7, %ymm3, %ymm7
        vpaddb  %ymm7, %ymm8, %ymm8
        vpsadbw %ymm5, %ymm8, %ymm6

        vmovdqu %ymm0, (%rdx,%rcx,8)
        vmovdqu %ymm1, 32(%rdx,%rcx,8)
        vmovdqu %ymm2, 64(%rdx,%rcx,8)
        vmovdqu %ymm6, 96(%rdx,%rcx,8)

        addq    $16, %rcx
        cmpq    %rax, %rcx
        jb      .Lloop16

.Lv4_head:
        movq    %rdi, %rax
        andq    $-4, %rax
        cmpq    %rax, %rcx
        jae     .Lv_tail

.Lloop4:
        vmovdqu (%rsi,%rcx,8), %ymm0
        vpsrlw  $4, %ymm0, %ymm7
        vpand   %ymm4, %ymm0, %ymm8
        vpand   %ymm4, %ymm7, %ymm7
        vpshufb %ymm8, %ymm3, %ymm8
        vpshufb %ymm7, %ymm3, %ymm7
        vpaddb  %ymm7, %ymm8, %ymm8
        vpsadbw %ymm5, %ymm8, %ymm0
        vmovdqu %ymm0, (%rdx,%rcx,8)
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jb      .Lloop4

.Lv_tail:
        cmpq    %rdi, %rcx
        jae     .Lv_end

.Lloop1v:
        vmovq   (%rsi,%rcx,8), %xmm0
        vpsrlw  $4, %xmm0, %xmm7
        vpand   %xmm4, %xmm0, %xmm8
        vpand   %xmm4, %xmm7, %xmm7
        vpshufb %xmm8, %xmm3, %xmm8
        vpshufb %xmm7, %xmm3, %xmm7
        vpaddb  %xmm7, %xmm8, %xmm8
        vpsadbw %xmm5, %xmm8, %xmm0
        vmovq   %xmm0, (%rdx,%rcx,8)
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Lloop1v

.Lv_end:
        vzeroupper
        ret

/* ---------------- Scalar SWAR fallback ---------------- */
.Lscalar:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movabsq $0x5555555555555555, %r9
        movabsq $0x3333333333333333, %r10
        movabsq $0x0f0f0f0f0f0f0f0f, %r11
        movabsq $0x0101010101010101, %r12

        xorq    %rcx, %rcx
.Lsloop:
        movq    (%rsi,%rcx,8), %rax
        movq    %rax, %r8
        shrq    $1, %r8
        andq    %r9, %r8
        subq    %r8, %rax               /* x - ((x>>1)&0x55..) */

        movq    %rax, %r8
        shrq    $2, %r8
        andq    %r10, %r8
        andq    %r10, %rax
        addq    %r8, %rax               /* (x&0x33)+( (x>>2)&0x33 ) */

        movq    %rax, %r8
        shrq    $4, %r8
        addq    %r8, %rax
        andq    %r11, %rax              /* byte-wise counts */

        imulq   %r12, %rax
        shrq    $56, %rax

        movq    %rax, (%rdx,%rcx,8)
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Lsloop

        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
.Ldone:
        ret

        .size   popcount, .-popcount
        .section .note.GNU-stack,"",@progbits
