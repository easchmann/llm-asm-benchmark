/* call-id: 083918 */
/* void popcount(long n, const unsigned long *a, long *counts)
 *   counts[i] = population count of a[i]
 *
 * rdi = n, rsi = a, rdx = counts
 *
 * Uses AVX2 PSHUFB nibble-table lookup for 4 elements at a time,
 * and a scalar SWAR popcount for the remainder.
 * No POPCNT instruction is used (only SSE2/AVX/AVX2).
 */

        .text
        .globl  popcount
        .type   popcount, @function

popcount:
        testq   %rdi, %rdi
        jle     .Ldone

        /* ---- check for AVX2 support (CPUID leaf 7, EBX bit 5) ---- */
        pushq   %rbx
        movq    %rdi, %r11              /* save n  */
        movq    %rsi, %r9               /* save a  */
        movq    %rdx, %r10              /* save counts */

        movl    $0, %eax
        cpuid                           /* clobbers eax, ebx, ecx, edx */
        cmpl    $7, %eax
        jb      .Lno_avx2

        movl    $7, %eax
        movl    $0, %ecx
        cpuid
        btl     $5, %ebx                /* AVX2 */
        jnc     .Lno_avx2

        /* also require OS XSAVE/AVX state enabled */
        movl    $1, %eax
        cpuid
        btl     $27, %ecx               /* OSXSAVE */
        jnc     .Lno_avx2
        btl     $28, %ecx               /* AVX */
        jnc     .Lno_avx2
        xorl    %ecx, %ecx
        xgetbv                          /* eax = XCR0 low */
        andl    $0x6, %eax
        cmpl    $0x6, %eax
        jne     .Lno_avx2

        movq    %r11, %rdi
        movq    %r9,  %rsi
        movq    %r10, %rdx
        popq    %rbx
        jmp     .Lavx2_path

.Lno_avx2:
        movq    %r11, %rdi
        movq    %r9,  %rsi
        movq    %r10, %rdx
        popq    %rbx
        jmp     .Lscalar_all

/* ------------------------------------------------------------------ */
/*                           AVX2 main path                            */
/* ------------------------------------------------------------------ */
.Lavx2_path:
        vmovdqu .Lnibble_tab(%rip), %ymm4   /* 4-bit popcount LUT (dup'd) */
        vmovdqu .Lmask_0f(%rip),    %ymm5   /* 0x0f bytes */
        vpxor   %xmm6, %xmm6, %xmm6         /* zero */

        movq    %rdi, %rcx
        shrq    $4, %rcx                    /* number of 16-element blocks */
        jz      .Lavx2_blk4_setup

        xorq    %rax, %rax                  /* element index */

        .p2align 4
.Lavx2_loop16:
        /* ---- group 0: elements rax .. rax+3 ---- */
        vmovdqu (%rsi,%rax,8), %ymm0
        vpand   %ymm0, %ymm5, %ymm1         /* low nibbles  */
        vpsrlw  $4, %ymm0, %ymm2
        vpand   %ymm2, %ymm5, %ymm2         /* high nibbles */
        vpshufb %ymm1, %ymm4, %ymm1
        vpshufb %ymm2, %ymm4, %ymm2
        vpaddb  %ymm2, %ymm1, %ymm1         /* byte counts */
        vpsadbw %ymm6, %ymm1, %ymm1         /* sum bytes per 64-bit lane */
        vmovdqu %ymm1, (%rdx,%rax,8)

        /* ---- group 1 ---- */
        vmovdqu 32(%rsi,%rax,8), %ymm0
        vpand   %ymm0, %ymm5, %ymm1
        vpsrlw  $4, %ymm0, %ymm2
        vpand   %ymm2, %ymm5, %ymm2
        vpshufb %ymm1, %ymm4, %ymm1
        vpshufb %ymm2, %ymm4, %ymm2
        vpaddb  %ymm2, %ymm1, %ymm1
        vpsadbw %ymm6, %ymm1, %ymm1
        vmovdqu %ymm1, 32(%rdx,%rax,8)

        /* ---- group 2 ---- */
        vmovdqu 64(%rsi,%rax,8), %ymm0
        vpand   %ymm0, %ymm5, %ymm1
        vpsrlw  $4, %ymm0, %ymm2
        vpand   %ymm2, %ymm5, %ymm2
        vpshufb %ymm1, %ymm4, %ymm1
        vpshufb %ymm2, %ymm4, %ymm2
        vpaddb  %ymm2, %ymm1, %ymm1
        vpsadbw %ymm6, %ymm1, %ymm1
        vmovdqu %ymm1, 64(%rdx,%rax,8)

        /* ---- group 3 ---- */
        vmovdqu 96(%rsi,%rax,8), %ymm0
        vpand   %ymm0, %ymm5, %ymm1
        vpsrlw  $4, %ymm0, %ymm2
        vpand   %ymm2, %ymm5, %ymm2
        vpshufb %ymm1, %ymm4, %ymm1
        vpshufb %ymm2, %ymm4, %ymm2
        vpaddb  %ymm2, %ymm1, %ymm1
        vpsadbw %ymm6, %ymm1, %ymm1
        vmovdqu %ymm1, 96(%rdx,%rax,8)

        addq    $16, %rax
        decq    %rcx
        jnz     .Lavx2_loop16

        jmp     .Lavx2_blk4_entry

.Lavx2_blk4_setup:
        xorq    %rax, %rax

.Lavx2_blk4_entry:
        /* remaining elements: rdi - rax */
        movq    %rdi, %rcx
        subq    %rax, %rcx
        shrq    $2, %rcx                    /* number of 4-element groups */
        jz      .Lavx2_tail

        .p2align 4
.Lavx2_loop4:
        vmovdqu (%rsi,%rax,8), %ymm0
        vpand   %ymm0, %ymm5, %ymm1
        vpsrlw  $4, %ymm0, %ymm2
        vpand   %ymm2, %ymm5, %ymm2
        vpshufb %ymm1, %ymm4, %ymm1
        vpshufb %ymm2, %ymm4, %ymm2
        vpaddb  %ymm2, %ymm1, %ymm1
        vpsadbw %ymm6, %ymm1, %ymm1
        vmovdqu %ymm1, (%rdx,%rax,8)

        addq    $4, %rax
        decq    %rcx
        jnz     .Lavx2_loop4

.Lavx2_tail:
        vzeroupper
        cmpq    %rdi, %rax
        jae     .Ldone
        /* fall through to scalar loop handling [rax, rdi) */
        jmp     .Lscalar_loop

/* ------------------------------------------------------------------ */
/*                       scalar SWAR path / tail                       */
/* ------------------------------------------------------------------ */
.Lscalar_all:
        xorq    %rax, %rax

.Lscalar_loop:
        movq    (%rsi,%rax,8), %r8

        /* x -= (x >> 1) & 0x5555555555555555 */
        movq    %r8, %r9
        shrq    $1, %r9
        movabsq $0x5555555555555555, %r11
        andq    %r11, %r9
        subq    %r9, %r8

        /* x = (x & 0x3333...) + ((x >> 2) & 0x3333...) */
        movabsq $0x3333333333333333, %r11
        movq    %r8, %r9
        andq    %r11, %r9
        shrq    $2, %r8
        andq    %r11, %r8
        addq    %r9, %r8

        /* x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0f */
        movq    %r8, %r9
        shrq    $4, %r9
        addq    %r9, %r8
        movabsq $0x0f0f0f0f0f0f0f0f, %r11
        andq    %r11, %r8

        /* x = (x * 0x0101010101010101) >> 56 */
        movabsq $0x0101010101010101, %r11
        imulq   %r11, %r8
        shrq    $56, %r8

        movq    %r8, (%rdx,%rax,8)

        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lscalar_loop

.Ldone:
        ret

        .size   popcount, .-popcount

/* ------------------------------------------------------------------ */
        .section .rodata
        .p2align 5
.Lnibble_tab:
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .p2align 5
.Lmask_0f:
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

        .section .note.GNU-stack,"",@progbits
