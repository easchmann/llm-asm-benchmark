/* popcount.S
 * x86-64 AT&T syntax, GNU assembler, System V ABI.
 * void popcount(long n, const unsigned long *a, long *counts);
 * Computes per-element population count.
 * Uses AVX2 vpopcntq (4x u64 per iter) if available, else scalar popcnt.
 */
    .file   "popcount.S"
    .text
    .globl  popcount
    .type   popcount, @function
    .align  16
popcount:
    /* ------------------------------------------------------------
     * Register mapping (System V AMD64 ABI):
     *   rdi = n          (long, n >= 1)
     *   rsi = a          (const unsigned long *)
     *   rdx = counts     (long *)
     * ---------------------------------------------------------- */
    testq   %rdi, %rdi
    jle     .Lreturn               /* n <= 0 : nothing to do (guard) */

    /* ------------------------------------------------------------
     * CPUID feature detection for AVX2 (CPUID.(EAX=7,ECX=0):EBX bit 5)
     * clobbers eax, ebx, ecx, edx
     * ---------------------------------------------------------- */
    pushq   %rbx                   /* save callee-saved rbx */
    movl    $7, %eax
    xorl    %ecx, %ecx
    cpuid
    bt      $5, %ebx               /* AVX2 bit */
    popq    %rbx                   /* restore rbx */
    jnc     .Lscalar_loop          /* AVX2 not supported -> scalar */

    /* ------------------------------------------------------------
     * AVX2 vectorized loop: process 4 x 64-bit elements per iteration
     * using VPOPCNTQ (AVX2) into 4 x 64-bit results.
     * ---------------------------------------------------------- */
    movq    %rdi, %rcx             /* rcx = remaining count */
    shrq    $2, %rcx               /* rcx = n / 4 */
    testq   %rcx, %rcx
    jz      .Lscalar_tail          /* less than 4 elements */

    /* Use unaligned loads/stores (vmovdqu) – safe and fast on modern CPUs */
.Lvec_loop:
    vmovdqu (%rsi), %ymm0          /* load 4 x uint64 */
    vpopcntq %ymm0, %ymm1          /* population count per qword */
    vmovdqu %ymm1, (%rdx)          /* store 4 x int64 counts */
    addq    $32, %rsi              /* a += 4 */
    addq    $32, %rdx              /* counts += 4 */
    decq    %rcx
    jnz     .Lvec_loop

    /* ------------------------------------------------------------
     * Tail handling (remaining 0..3 elements)
     * ---------------------------------------------------------- */
.Lscalar_tail:
    andq    $3, %rdi               /* rdi = n % 4 */
    jz      .Lreturn_cleanup

    /* Use scalar popcnt instruction (available since Nehalem/Barcelona) */
.Lscalar_loop:
    movq    (%rsi), %rax
    popcnt  %rax, %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Lreturn_cleanup:
    vzeroupper                     /* clean YMM state for legacy SSE code */
.Lreturn:
    ret

    .size   popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
