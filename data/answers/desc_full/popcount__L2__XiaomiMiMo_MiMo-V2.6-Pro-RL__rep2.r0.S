/* =====================================================================
 *  void popcount(long n, const unsigned long *a, long *counts);
 *
 *  counts[i] = number of set bits of a[i]   for 0 <= i < n
 *
 *  System V AMD64 ABI:  rdi = n, rsi = a, rdx = counts
 *
 *  Fast path (AVX2), 4 words per iteration:
 *      - split every byte into its two nibbles
 *      - VPSHUFB look-up: popcount of each nibble
 *      - VPADDB          : popcount of each byte        (0..8)
 *      - VPSADBW with 0  : sum of the 8 bytes of each 64-bit lane
 *        = popcount of the word, stored as a 64-bit result (0..64)
 *
 *  A portable 64-bit SWAR loop is used for the 1..3 trailing words and as
 *  a fallback if AVX2 (or OS support for the YMM register state) is not
 *  available, so the code never executes an illegal instruction.
 *
 *  GNU assembler, AT&T syntax.  No calls, no AVX-512.
 * ===================================================================== */

        .text
        .p2align 4
        .globl  popcount
        .type   popcount, @function
popcount:
        /* contract says n >= 1; be safe anyway (no stack touched yet) */
        testq   %rdi, %rdi
        jle     .Lret

        pushq   %rbx                    /* CPUID clobbers EBX      */
        pushq   %rdx                    /* CPUID clobbers EDX (=counts) */

        /* ---- feature test: AVX2 + OSXSAVE + OS YMM state ---- */
        movl    $1, %eax
        xorl    %ecx, %ecx
        cpuid                           /* clobbers RAX,RBX,RCX,RDX        */
        andl    $0x18000000, %ecx       /* ECX[27]=OSXSAVE, ECX[28]=AVX    */
        cmpl    $0x18000000, %ecx
        jne     .Lscalar

        xorl    %ecx, %ecx
        xgetbv                          /* XCR0 -> EDX:EAX                 */
        andl    $6, %eax                /* XMM (bit 1) and YMM (bit 2)     */
        cmpl    $6, %eax
        jne     .Lscalar

        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx             /* EBX[5] = AVX2                   */
        jz      .Lscalar

        /* =================== AVX2 fast path =================== */
.Lavx:
        popq    %rdx
        popq    %rbx

        cmpq    $4, %rdi
        jb      .Lsmall                 /* n < 4: scalar is simplest       */

        vmovdqu .Ltable(%rip), %ymm5    /* nibble popcount, both lanes     */
        vpxor   %ymm6, %ymm6, %ymm6     /* zero for VPSADBW                */
        vpcmpeqd %ymm4, %ymm4, %ymm4    /* all ones                        */
        vpsrlq  $4, %ymm4, %ymm4        /* 0x0f0f...0f                     */

        movq    %rdi, %rcx
        shrq    $2, %rcx                /* rcx = n/4  ( >= 1 )             */

        .p2align 4
.Lvec_loop:
        vmovdqu  (%rsi), %ymm0          /* 4 x uint64 from a[]             */
        vpand    %ymm4, %ymm0, %ymm1    /* low  nibbles of every byte      */
        vpsrlq   $4, %ymm0, %ymm2
        vpand    %ymm4, %ymm2, %ymm2    /* high nibbles of every byte      */
        vpshufb  %ymm1, %ymm5, %ymm1    /* popcount of the low nibbles     */
        vpshufb  %ymm2, %ymm5, %ymm2    /* popcount of the high nibbles    */
        vpaddb   %ymm2, %ymm1, %ymm1    /* popcount of every byte (0..8)   */
        vpsadbw  %ymm6, %ymm1, %ymm1    /* sum of 8 bytes -> word popcount */
        vmovdqu  %ymm1, (%rdx)          /* counts[i] = 0..64 (zero ext'd)  */
        addq     $32, %rsi
        addq     $32, %rdx
        decq     %rcx
        jnz      .Lvec_loop

        vzeroupper                      /* clean up before returning       */

        movq    %rdi, %rcx
        andq    $3, %rcx                /* 0..3 words left                 */
        jz      .Lret
        jmp     .Lscalar_loop           /* rsi/rdx already point at them   */

.Lsmall:                                /* 1 <= n < 4 on an AVX2 machine   */
        movq    %rdi, %rcx
        jmp     .Lscalar_loop

        /* =============== portable SWAR fallback =============== */
.Lscalar:
        popq    %rdx
        popq    %rbx
        movq    %rdi, %rcx              /* rcx = n (>= 1)                  */

        .p2align 4
.Lscalar_loop:                          /* rcx = words left                */
        movq    (%rsi), %rax            /* x = a[i]                        */

        movq    %rax, %r8
        shrq    $1, %r8
        movabsq $0x5555555555555555, %r9
        andq    %r9, %r8
        subq    %r8, %rax               /* x = x - ((x>>1) & 0x55..)       */

        movabsq $0x3333333333333333, %r9
        movq    %rax, %r8
        shrq    $2, %r8
        andq    %r9, %r8                /* (x>>2) & 0x33..                 */
        andq    %r9, %rax               /* x & 0x33..                      */
        addq    %r8, %rax               /* x = x + y                       */

        movq    %rax, %r8
        shrq    $4, %r8
        addq    %r8, %rax               /* x + (x>>4)                      */
        movabsq $0x0f0f0f0f0f0f0f0f, %r9
        andq    %r9, %rax               /* byte counts, 0..8 per byte      */

        movabsq $0x0101010101010101, %r9
        imulq   %r9, %rax               /* sum of the 8 bytes -> MSB       */
        shrq    $56, %rax               /* popcount(a[i]), 0..64           */

        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lscalar_loop

.Lret:
        ret

        .size   popcount, .-popcount

        .section .rodata
        .p2align 5
.Ltable:                                /* popcount of a nibble, twice     */
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

        .section .note.GNU-stack,"",@progbits
