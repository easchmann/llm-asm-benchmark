    .text
    .globl  popcount
    .type   popcount, @function

/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 *   rdi = n        (>= 1)
 *   rsi = a        (const unsigned long *)
 *   rdx = counts   (long *, output only, no overlap with a)
 *
 * counts[i] = number of set bits in a[i]
 *
 * Implementation: AVX2 pshufb nibble-lookup popcount, 16 qwords per
 * iteration, then 4 qwords per iteration, then a scalar SWAR tail.
 * A CPUID check selects between the AVX2 path, an SSSE3 path, and a
 * portable scalar SWAR path so the code is correct on any x86-64 CPU.
 * No AVX-512 instructions are used and no external functions are called.
 */

popcount:
    testq   %rdi, %rdi
    jle     .Lret_early

    pushq   %rbx
    pushq   %r12
    pushq   %r13

    movq    %rdi, %r12                  /* r12 = n    (preserved over cpuid) */
    movq    %rsi, %r13                  /* r13 = a                           */
    movq    %rdx, %r11                  /* r11 = counts                      */

    /* ---------- feature detection ---------- */
    movl    $1, %eax
    xorl    %ecx, %ecx
    cpuid                               /* clobbers eax ebx ecx edx */
    movl    %ecx, %r10d                 /* r10d = CPUID.1:ECX */

    btl     $9,  %r10d                  /* SSSE3 */
    jnc     .Lgo_swar

    btl     $27, %r10d                  /* OSXSAVE */
    jnc     .Lgo_ssse3
    btl     $28, %r10d                  /* AVX */
    jnc     .Lgo_ssse3

    xorl    %ecx, %ecx
    xgetbv                              /* eax = XCR0[31:0] */
    andl    $0x6, %eax
    cmpl    $0x6, %eax                  /* XMM and YMM state enabled? */
    jne     .Lgo_ssse3

    movl    $7, %eax
    xorl    %ecx, %ecx
    cpuid
    btl     $5, %ebx                    /* AVX2 */
    jnc     .Lgo_ssse3

    movq    %r12, %rdi
    movq    %r13, %rsi
    movq    %r11, %rdx
    jmp     .Lavx2_path

.Lgo_ssse3:
    movq    %r12, %rdi
    movq    %r13, %rsi
    movq    %r11, %rdx
    jmp     .Lssse3_path

.Lgo_swar:
    movq    %r12, %rdi
    movq    %r13, %rsi
    movq    %r11, %rdx
    jmp     .Lswar_path

.Lret_early:
    ret

/* ===================================================================== */
/*  AVX2 path                                                            */
/*    ymm5 = nibble popcount table (duplicated per 128-bit lane)          */
/*    ymm6 = 0x0f byte mask                                               */
/*    ymm7 = zero                                                         */
/* ===================================================================== */
.Lavx2_path:
    vmovdqa .Lnib_table(%rip), %ymm5
    vmovdqa .Lmask_0f(%rip),   %ymm6
    vpxor   %xmm7, %xmm7, %xmm7

    movq    %rdi, %rcx                  /* remaining */
    xorl    %eax, %eax                  /* element index */

    cmpq    $16, %rcx
    jb      .Lavx_lt16

.Lavx_loop16:
    vmovdqu   (%rsi,%rax,8), %ymm0
    vmovdqu 32(%rsi,%rax,8), %ymm1
    vmovdqu 64(%rsi,%rax,8), %ymm2
    vmovdqu 96(%rsi,%rax,8), %ymm3

    /* block 0 */
    vpand   %ymm0, %ymm6, %ymm8
    vpsrlw  $4, %ymm0, %ymm9
    vpand   %ymm9, %ymm6, %ymm9
    vpshufb %ymm8, %ymm5, %ymm8
    vpshufb %ymm9, %ymm5, %ymm9
    vpaddb  %ymm9, %ymm8, %ymm8
    vpsadbw %ymm7, %ymm8, %ymm8

    /* block 1 */
    vpand   %ymm1, %ymm6, %ymm10
    vpsrlw  $4, %ymm1, %ymm11
    vpand   %ymm11, %ymm6, %ymm11
    vpshufb %ymm10, %ymm5, %ymm10
    vpshufb %ymm11, %ymm5, %ymm11
    vpaddb  %ymm11, %ymm10, %ymm10
    vpsadbw %ymm7, %ymm10, %ymm10

    /* block 2 */
    vpand   %ymm2, %ymm6, %ymm12
    vpsrlw  $4, %ymm2, %ymm13
    vpand   %ymm13, %ymm6, %ymm13
    vpshufb %ymm12, %ymm5, %ymm12
    vpshufb %ymm13, %ymm5, %ymm13
    vpaddb  %ymm13, %ymm12, %ymm12
    vpsadbw %ymm7, %ymm12, %ymm12

    /* block 3 */
    vpand   %ymm3, %ymm6, %ymm14
    vpsrlw  $4, %ymm3, %ymm15
    vpand   %ymm15, %ymm6, %ymm15
    vpshufb %ymm14, %ymm5, %ymm14
    vpshufb %ymm15, %ymm5, %ymm15
    vpaddb  %ymm15, %ymm14, %ymm14
    vpsadbw %ymm7, %ymm14, %ymm14

    vmovdqu %ymm8,    (%rdx,%rax,8)
    vmovdqu %ymm10, 32(%rdx,%rax,8)
    vmovdqu %ymm12, 64(%rdx,%rax,8)
    vmovdqu %ymm14, 96(%rdx,%rax,8)

    addq    $16, %rax
    subq    $16, %rcx
    cmpq    $16, %rcx
    jae     .Lavx_loop16

.Lavx_lt16:
    cmpq    $4, %rcx
    jb      .Lavx_tail

.Lavx_loop4:
    vmovdqu (%rsi,%rax,8), %ymm0
    vpand   %ymm0, %ymm6, %ymm8
    vpsrlw  $4, %ymm0, %ymm9
    vpand   %ymm9, %ymm6, %ymm9
    vpshufb %ymm8, %ymm5, %ymm8
    vpshufb %ymm9, %ymm5, %ymm9
    vpaddb  %ymm9, %ymm8, %ymm8
    vpsadbw %ymm7, %ymm8, %ymm8
    vmovdqu %ymm8, (%rdx,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lavx_loop4

.Lavx_tail:
    testq   %rcx, %rcx
    jz      .Lavx_done
.Lavx_tail_loop:
    vmovq   (%rsi,%rax,8), %xmm0
    vpand   %xmm0, %xmm6, %xmm8
    vpsrlw  $4, %xmm0, %xmm9
    vpand   %xmm9, %xmm6, %xmm9
    vpshufb %xmm8, %xmm5, %xmm8
    vpshufb %xmm9, %xmm5, %xmm9
    vpaddb  %xmm9, %xmm8, %xmm8
    vpsadbw %xmm7, %xmm8, %xmm8
    vmovq   %xmm8, (%rdx,%rax,8)
    addq    $1, %rax
    subq    $1, %rcx
    jnz     .Lavx_tail_loop

.Lavx_done:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

/* ===================================================================== */
/*  SSSE3 path: 2 qwords per iteration                                   */
/* ===================================================================== */
.Lssse3_path:
    movdqa  .Lnib_table(%rip), %xmm5
    movdqa  .Lmask_0f(%rip),   %xmm6
    pxor    %xmm7, %xmm7

    movq    %rdi, %rcx
    xorl    %eax, %eax

    cmpq    $2, %rcx
    jb      .Lss_tail

.Lss_loop:
    movdqu  (%rsi,%rax,8), %xmm0
    movdqa  %xmm0, %xmm1
    pand    %xmm6, %xmm1                /* low nibbles  */
    psrlw   $4, %xmm0
    pand    %xmm6, %xmm0                /* high nibbles */
    movdqa  %xmm5, %xmm2
    pshufb  %xmm1, %xmm2
    movdqa  %xmm5, %xmm3
    pshufb  %xmm0, %xmm3
    paddb   %xmm3, %xmm2                /* byte popcounts */
    psadbw  %xmm7, %xmm2                /* qword sums     */
    movdqu  %xmm2, (%rdx,%rax,8)
    addq    $2, %rax
    subq    $2, %rcx
    cmpq    $2, %rcx
    jae     .Lss_loop

.Lss_tail:
    testq   %rcx, %rcx
    jz      .Lss_done
    movq    (%rsi,%rax,8), %xmm0
    movdqa  %xmm0, %xmm1
    pand    %xmm6, %xmm1
    psrlw   $4, %xmm0
    pand    %xmm6, %xmm0
    movdqa  %xmm5, %xmm2
    pshufb  %xmm1, %xmm2
    movdqa  %xmm5, %xmm3
    pshufb  %xmm0, %xmm3
    paddb   %xmm3, %xmm2
    psadbw  %xmm7, %xmm2
    movq    %xmm2, (%rdx,%rax,8)

.Lss_done:
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

/* ===================================================================== */
/*  Scalar SWAR fallback (baseline x86-64, always correct)               */
/*                                                                       */
/*    v -= (v >> 1) & 0x5555...                                          */
/*    v  = (v & 0x3333...) + ((v >> 2) & 0x3333...)                      */
/*    v  = (v + (v >> 4)) & 0x0f0f...                                    */
/*    c  = (v * 0x0101...) >> 56                                         */
/* ===================================================================== */
.Lswar_path:
    movq    %rdi, %rcx                  /* remaining */
    xorl    %eax, %eax                  /* index */

    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movabsq $0x0101010101010101, %r11

.Lsw_loop:
    movq    (%rsi,%rax,8), %rdi

    movq    %rdi, %rbx
    shrq    $1, %rbx
    andq    %r8, %rbx
    subq    %rbx, %rdi                  /* v -= (v>>1) & 0x5555... */

    movq    %rdi, %rbx
    shrq    $2, %rdi
    andq    %r9, %rbx
    andq    %r9, %rdi
    addq    %rbx, %rdi                  /* v = (v&0x3333)+( (v>>2)&0x3333 ) */

    movq    %rdi, %rbx
    shrq    $4, %rbx
    addq    %rbx, %rdi
    andq    %r10, %rdi                  /* v = (v + (v>>4)) & 0x0f0f... */

    imulq   %r11, %rdi
    shrq    $56, %rdi

    movq    %rdi, (%rdx,%rax,8)

    addq    $1, %rax
    subq    $1, %rcx
    jnz     .Lsw_loop

    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   popcount, .-popcount

/* ---------------------------- read-only data ------------------------- */
    .section .rodata
    .align 32
.Lnib_table:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .align 32
.Lmask_0f:
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

    .section .note.GNU-stack,"",@progbits
