/*  void popcount(long n, const unsigned long *a, long *counts)
 *
 *  SysV AMD64: rdi = n (>= 1), rsi = a, rdx = counts
 *
 *  counts[i] = number of set bits of a[i]   (0 .. 64)
 *
 *  Vectorised: for each byte the popcount is computed with
 *      x - ((x>>1) & 0x55)  +  ...  (classic SWAR, byte lanes)
 *  then "psadbw" against zero sums the 8 bytes of every 64 bit lane,
 *  which directly yields the popcount of each unsigned long element;
 *  the result is stored as a 64 bit long (upper bits are zero).
 *
 *  AVX2 is used when available (4 elements / iteration), otherwise a
 *  SSE2 loop (2 elements / iteration) is used; the tail (0..3 or 0..1
 *  remaining elements) is done with plain integer code.
 */

        .text
        .p2align 4

        .globl  popcount
        .type   popcount, @function
popcount:
        pushq   %rbx

        movq    %rsi, %r8               /* r8  = &a[0]            */
        leaq    (%rsi,%rdi,8), %rsi     /* rsi = &a[n]  (end)     */
        movq    %rdx, %r9               /* r9  = &counts[0]       */
        movq    %rdi, %r10              /* r10 = n                */

        /* ---- CPUID / OS check: is AVX2 usable? ---- */
        movl    $1, %eax
        cpuid
        testl   $0x08000000, %ecx       /* ECX.27 OSXSAVE  */
        jz      .Lsse2
        testl   $0x10000000, %ecx       /* ECX.28 AVX      */
        jz      .Lsse2
        xorl    %ecx, %ecx
        xgetbv
        andl    $6, %eax                /* XMM (bit1) + YMM (bit2) state */
        cmpl    $6, %eax
        jne     .Lsse2
        movl    $0, %eax
        cpuid
        cmpl    $7, %eax                /* leaf 7 available? */
        jb      .Lsse2
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx             /* EBX.5 AVX2      */
        jz      .Lsse2

        /* ==================== AVX2: 4 elements / iter ==================== */
        movq    %r10, %rcx
        shrq    $2, %rcx                /* n / 4 */
        jz      .Ltail
        vmovdqa m55(%rip), %ymm3        /* 0x55 per byte */
        vmovdqa m33(%rip), %ymm4        /* 0x33 per byte */
        vmovdqa m0f(%rip), %ymm5        /* 0x0f per byte */
        vpxor   %ymm6, %ymm6, %ymm6
        .p2align 4
.Lavx2:
        vmovdqu (%r8), %ymm0

        vpsrlw  $1, %ymm0, %ymm1
        vpand   %ymm3, %ymm1, %ymm1
        vpsubb  %ymm1, %ymm0, %ymm0     /* 2 bit field sums (0..2)  */

        vpsrlw  $2, %ymm0, %ymm1
        vpand   %ymm4, %ymm1, %ymm1
        vpand   %ymm4, %ymm0, %ymm0
        vpaddb  %ymm1, %ymm0, %ymm0     /* nibble sums   (0..4)     */

        vpsrlw  $4, %ymm0, %ymm1
        vpaddb  %ymm1, %ymm0, %ymm0
        vpand   %ymm5, %ymm0, %ymm0     /* byte popcounts (0..8)    */

        vpsadbw %ymm6, %ymm0, %ymm0     /* sum 8 bytes -> qword popcount */

        vmovdqu %ymm0, (%r9)            /* counts[i] as 64 bit longs */
        addq    $32, %r8
        addq    $32, %r9
        decq    %rcx
        jnz     .Lavx2
        vzeroupper
        jmp     .Ltail

        /* ==================== SSE2: 2 elements / iter ==================== */
.Lsse2:
        movq    %r10, %rcx
        shrq    $1, %rcx                /* n / 2 */
        jz      .Ltail
        movdqa  m55(%rip), %xmm3
        movdqa  m33(%rip), %xmm4
        movdqa  m0f(%rip), %xmm5
        pxor    %xmm6, %xmm6
        .p2align 4
.Lsse2loop:
        movdqu  (%r8), %xmm0

        movdqa  %xmm0, %xmm1
        psrlw   $1, %xmm1
        pand    %xmm3, %xmm1
        psubb   %xmm1, %xmm0            /* 2 bit field sums (0..2)  */

        movdqa  %xmm0, %xmm1
        psrlw   $2, %xmm1
        pand    %xmm4, %xmm1
        pand    %xmm4, %xmm0
        paddb   %xmm1, %xmm0            /* nibble sums   (0..4)     */

        movdqa  %xmm0, %xmm1
        psrlw   $4, %xmm1
        paddb   %xmm1, %xmm0
        pand    %xmm5, %xmm0            /* byte popcounts (0..8)    */

        psadbw  %xmm6, %xmm0            /* sum 8 bytes -> qword popcount */

        movdqu  %xmm0, (%r9)
        addq    $16, %r8
        addq    $16, %r9
        decq    %rcx
        jnz     .Lsse2loop

        /* ==================== scalar tail (0..3 or 0..1 elements) ======= */
.Ltail:
        cmpq    %rsi, %r8               /* input exhausted? */
        je      .Ldone

        movq    (%r8), %rax             /* x */
        movq    %rax, %rdx
        shrq    $1, %rdx
        movq    $0x5555555555555555, %rcx
        andq    %rcx, %rdx
        subq    %rdx, %rax              /* x - ((x>>1) & 0x55..) */

        movq    %rax, %rdx
        shrq    $2, %rdx
        movq    $0x3333333333333333, %rcx
        andq    %rcx, %rdx
        andq    %rcx, %rax
        addq    %rdx, %rax

        movq    %rax, %rdx
        shrq    $4, %rdx
        addq    %rdx, %rax
        movq    $0x0F0F0F0F0F0F0F0F, %rdx
        andq    %rdx, %rax              /* 8 byte lanes hold counts */

        movq    $0x0101010101010101, %rdx
        imulq   %rdx, %rax
        shrq    $56, %rax               /* popcount of the element  */

        movq    %rax, (%r9)
        addq    $8, %r8
        addq    $8, %r9
        jmp     .Ltail

.Ldone:
        popq    %rbx
        ret
        .size   popcount, .-popcount

        .section .rodata
        .balign 32
m55:
        .quad   0x5555555555555555
        .quad   0x5555555555555555
        .quad   0x5555555555555555
        .quad   0x5555555555555555
m33:
        .quad   0x3333333333333333
        .quad   0x3333333333333333
        .quad   0x3333333333333333
        .quad   0x3333333333333333
m0f:
        .quad   0x0F0F0F0F0F0F0F0F
        .quad   0x0F0F0F0F0F0F0F0F
        .quad   0x0F0F0F0F0F0F0F0F
        .quad   0x0F0F0F0F0F0F0F0F

        .section .note.GNU-stack,"",@progbits
