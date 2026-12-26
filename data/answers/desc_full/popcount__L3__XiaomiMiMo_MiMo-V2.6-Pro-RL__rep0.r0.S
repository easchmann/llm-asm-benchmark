/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 *   counts[i] = number of set bits in a[i],  0 <= i < n,  n >= 1
 *
 * x86-64 System V:  rdi = n, rsi = a, rdx = counts
 *
 * Strategy:  SWAR bit counting (x -= (x>>1)&0x55..; x = (x&0x33..)+((x>>2)&0x33..);
 * x = (x+(x>>4))&0x0F..) so that every byte of the vector holds the population
 * count of that byte of the input.  PSADBW against zero then adds up the 8 bytes
 * of each 64-bit lane, which is exactly the popcount of that input element.
 *
 * AVX2 processes 4 elements/iteration, SSE2 processes 2 elements/iteration,
 * the tail is done with scalar 64-bit code.  AVX2 is used only if the CPU
 * really supports it (CPUID + XGETBV), otherwise the SSE2 path runs.
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 4
popcount:
        pushq   %rbx                    /* CPUID clobbers %rbx                          */
        movq    %rdi, %r8               /* %r8  = n                                     */
        movq    %rsi, %rdi              /* %rdi = a                                     */
        movq    %rdx, %rsi              /* %rsi = counts                                */

        /* ---- feature detection: is AVX2 usable? ---- */
        xorl    %eax, %eax
        cpuid                           /* %eax = highest standard leaf                 */
        cmpl    $7, %eax
        jb      .Lsse
        movl    $1, %eax
        cpuid                           /* %ecx bit28 = AVX, bit27 = OSXSAVE            */
        andl    $0x18000000, %ecx
        cmpl    $0x18000000, %ecx
        jne     .Lsse
        xorl    %ecx, %ecx
        xgetbv                          /* %eax = XCR0                                  */
        andl    $0x6, %eax
        cmpl    $0x6, %eax              /* XMM (bit 1) and YMM (bit 2) state enabled?   */
        jne     .Lsse
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid                           /* %ebx bit 5 = AVX2                            */
        testl   $0x20, %ebx
        jz      .Lsse

        /* ================= AVX2 path: 4 elements / iteration ================= */
        vpbroadcastq .Lc55(%rip), %ymm3
        vpbroadcastq .Lc33(%rip), %ymm4
        vpbroadcastq .Lc0F(%rip), %ymm5
        vpxor   %ymm7, %ymm7, %ymm7
        movq    %r8, %rax
        shrq    $2, %rax                /* number of 4-element blocks                   */
        jz      .Lavx_done
        .p2align 4
.Lavx_loop:
        vmovdqu (%rdi), %ymm0
        vpsrld  $1, %ymm0, %ymm1
        vpand   %ymm3, %ymm1, %ymm1
        vpsubd  %ymm1, %ymm0, %ymm0
        vpsrld  $2, %ymm0, %ymm1
        vpand   %ymm4, %ymm1, %ymm1
        vpand   %ymm4, %ymm0, %ymm0
        vpaddd  %ymm1, %ymm0, %ymm0
        vpsrld  $4, %ymm0, %ymm1
        vpaddd  %ymm1, %ymm0, %ymm0
        vpand   %ymm5, %ymm0, %ymm0    /* each byte = popcount of that input byte      */
        vpsadbw %ymm7, %ymm0, %ymm0    /* per 64-bit lane: sum of its 8 bytes          */
        vmovdqu %ymm0, (%rsi)           /* 4 counts, already in 64-bit slots            */
        addq    $32, %rdi
        addq    $32, %rsi
        decq    %rax
        jnz     .Lavx_loop
.Lavx_done:
        andq    $3, %r8                 /* elements left: 0..3                          */
        vzeroupper
        jmp     .Ltail

        /* ================= SSE2 path: 2 elements / iteration ================= */
        .p2align 4
.Lsse:
        movq    %r8, %rax
        shrq    $1, %rax
        jz      .Lsse_done
        movdqu  .Lc55(%rip), %xmm3
        movdqu  .Lc33(%rip), %xmm4
        movdqu  .Lc0F(%rip), %xmm5
        pxor    %xmm2, %xmm2
        .p2align 4
.Lsse_loop:
        movdqu  (%rdi), %xmm0
        movdqa  %xmm0, %xmm1
        psrld   $1, %xmm1
        pand    %xmm3, %xmm1
        psubd   %xmm1, %xmm0
        movdqa  %xmm0, %xmm1
        psrld   $2, %xmm1
        pand    %xmm4, %xmm1
        pand    %xmm4, %xmm0
        paddd   %xmm1, %xmm0
        movdqa  %xmm0, %xmm1
        psrld   $4, %xmm1
        paddd   %xmm1, %xmm0
        pand    %xmm5, %xmm0
        psadbw  %xmm2, %xmm0            /* sum of the 8 bytes of each 64-bit lane       */
        movdqu  %xmm0, (%rsi)
        addq    $16, %rdi
        addq    $16, %rsi
        decq    %rax
        jnz     .Lsse_loop
.Lsse_done:
        andq    $1, %r8                 /* elements left: 0..1                          */

        /* ================= scalar tail (0..3 elements) ================= */
        .p2align 4
.Ltail:
        testq   %r8, %r8
        jz      .Ldone
        movabsq $0x5555555555555555, %r9
        movabsq $0x3333333333333333, %r10
        movabsq $0x0F0F0F0F0F0F0F0F, %r11
        movabsq $0x0101010101010101, %rdx
        .p2align 4
.Ltail_loop:
        movq    (%rdi), %rax
        movq    %rax, %rcx
        shrq    $1, %rcx
        andq    %r9, %rcx
        subq    %rcx, %rax
        movq    %rax, %rcx
        shrq    $2, %rcx
        andq    %r10, %rcx
        andq    %r10, %rax
        addq    %rcx, %rax
        movq    %rax, %rcx
        shrq    $4, %rcx
        addq    %rcx, %rax
        andq    %r11, %rax              /* one nibble count per byte                    */
        imulq   %rdx, %rax              /* sum of the 8 bytes -> top byte               */
        shrq    $56, %rax
        movq    %rax, (%rsi)
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %r8
        jnz     .Ltail_loop
.Ldone:
        popq    %rbx
        ret
        .size   popcount, .-popcount

        .section .rodata
        .align 16
.Lc55:  .quad   0x5555555555555555, 0x5555555555555555
.Lc33:  .quad   0x3333333333333333, 0x3333333333333333
.Lc0F:  .quad   0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F

        .section .note.GNU-stack,"",@progbits
