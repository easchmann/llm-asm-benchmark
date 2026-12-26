/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 * x86-64 System V: rdi = n, rsi = a, rdx = counts
 *
 * Strategy:
 *   - 8 (then 4) elements at a time with AVX2 256-bit vectors.
 *     Each 256-bit vector holds 4 unsigned longs.  Per byte we look up the
 *     popcount of its high/low nibble with vpshufb, add the two nibble counts
 *     to obtain the byte popcount (0..8), then vpsadbw sums the 8 bytes of
 *     every 64-bit lane into one 64-bit value => the popcount of that element.
 *   - the remaining 0..3 elements are finished with a SWAR integer routine.
 *
 * NOTE (AT&T):  vpshufb %indices, %table, %dst
 *               (Intel: VPSHUFB dst, table, indices)
 *
 * Uses SSE2/AVX/AVX2 only, no calls, no AVX-512.
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 4
popcount:
        testq   %rdi, %rdi
        jle     .Ldone

        cmpq    $4, %rdi
        jb      .Lscalar                     # nothing worth vectorizing

        /* constants for the SIMD path */
        vpxor   %ymm13, %ymm13, %ymm13       # zero (for psadbw)
        vmovdqu .Lmask0f(%rip), %ymm14       # 0x0f in every byte
        vmovdqu .Ltable(%rip), %ymm15        # nibble popcount table (2x16 bytes)

        .p2align 4
.Lvec8:
        cmpq    $8, %rdi
        jb      .Lvec4

        vmovdqu (%rsi), %ymm0                # 4 elements
        vmovdqu 32(%rsi), %ymm1              # 4 more elements

        vpand   %ymm14, %ymm0, %ymm2         # low  nibbles of vector 0
        vpsrlw  $4, %ymm0, %ymm3
        vpand   %ymm14, %ymm3, %ymm3         # high nibbles of vector 0
        vpand   %ymm14, %ymm1, %ymm4         # low  nibbles of vector 1
        vpsrlw  $4, %ymm1, %ymm5
        vpand   %ymm14, %ymm5, %ymm5         # high nibbles of vector 1

        vpshufb %ymm2, %ymm15, %ymm2         # popcount(low  nibbles)
        vpshufb %ymm3, %ymm15, %ymm3         # popcount(high nibbles)
        vpshufb %ymm4, %ymm15, %ymm4
        vpshufb %ymm5, %ymm15, %ymm5

        vpaddb  %ymm3, %ymm2, %ymm2          # popcount of every byte
        vpaddb  %ymm5, %ymm4, %ymm4

        vpsadbw %ymm13, %ymm2, %ymm2         # sum bytes per 64-bit lane
        vpsadbw %ymm13, %ymm4, %ymm4

        vmovdqu %ymm2, (%rdx)
        vmovdqu %ymm4, 32(%rdx)

        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %rdi
        jmp     .Lvec8

        .p2align 4
.Lvec4:
        cmpq    $4, %rdi
        jb      .Lscalar

        vmovdqu (%rsi), %ymm0

        vpand   %ymm14, %ymm0, %ymm2
        vpsrlw  $4, %ymm0, %ymm3
        vpand   %ymm14, %ymm3, %ymm3

        vpshufb %ymm2, %ymm15, %ymm2
        vpshufb %ymm3, %ymm15, %ymm3

        vpaddb  %ymm3, %ymm2, %ymm2
        vpsadbw %ymm13, %ymm2, %ymm2

        vmovdqu %ymm2, (%rdx)

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi
        /* fall through to the scalar tail (0..3 elements left) */

        .p2align 4
.Lscalar:
        testq   %rdi, %rdi
        jz      .Ldone

.Lscalar_loop:
        movq    (%rsi), %rax                 # x
        movq    %rax, %rcx
        shrq    $1, %rcx
        movabsq $0x5555555555555555, %r8
        andq    %r8, %rcx
        subq    %rcx, %rax                   # counts in 2-bit fields

        movq    %rax, %rcx
        shrq    $2, %rcx
        movabsq $0x3333333333333333, %r8
        andq    %r8, %rcx
        andq    %r8, %rax
        addq    %rcx, %rax                   # counts in 4-bit fields

        movq    %rax, %rcx
        shrq    $4, %rcx
        addq    %rcx, %rax
        movabsq $0x0f0f0f0f0f0f0f0f, %r8
        andq    %r8, %rax                    # counts in bytes

        movabsq $0x0101010101010101, %r8
        imulq   %r8, %rax                    # sum all bytes into the top byte
        shrq    $56, %rax

        movq    %rax, (%rdx)

        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lscalar_loop

.Ldone:
        vzeroupper
        ret
        .size   popcount, .-popcount

        .section .rodata
        .align 32
.Ltable:                                /* popcount of nibbles 0..15 (x2) */
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask0f:
        .fill 32,1,0x0f

        .section .note.GNU-stack,"",@progbits
