/* popcount.S
 * x86-64 AT&T syntax, GNU assembler, System V ABI.
 * void popcount(long n, const unsigned long *a, long *counts);
 * Computes per-element population count using AVX2 POPCNT instructions.
 * Falls back to scalar loop when AVX2 is unavailable or tail length < 4.
 */
    .file   "popcount.S"
    .text
    .globl  popcount
    .type   popcount, @function
    .align  16
popcount:
    /* ------------------------------------------------------------
     * Register mapping (System V AMD64 ABI):
     *   rdi = n          (signed long, but n >= 1)
     *   rsi = a          (const unsigned long *)
     *   rdx = counts     (long *)
     * ---------------------------------------------------------- */
    testq   %rdi, %rdi
    jle     .Lreturn               /* n <= 0 : nothing to do (guard) */

    /* ------------------------------------------------------------
     * CPUID feature detection for AVX2 (CPUID.(EAX=7,ECX=0):EBX bit 5)
     * We cache the result in a thread-local static to avoid repeated
     * CPUID calls.  Simpler: just do it once per call – overhead is
     * negligible compared to the memory bandwidth of popcnt.
     * ---------------------------------------------------------- */
    movl    $7, %eax
    xorl    %ecx, %ecx
    cpuid
    bt      $5, %ebx               /* AVX2 bit */
    jnc     .Lscalar_loop          /* AVX2 not supported */

    /* ------------------------------------------------------------
     * AVX2 vectorized loop: process 4 x 64-bit elements per iteration
     * using VPOPCNTQ (AVX2) into 4 x 64-bit results.
     * ---------------------------------------------------------- */
    movq    %rdi, %rcx             /* rcx = remaining count */
    shrq    $2, %rcx               /* rcx = n / 4 */
    testq   %rcx, %rcx
    jz      .Lscalar_tail          /* less than 4 elements */

    /* Align pointers to 32-byte boundary for aligned loads if possible.
     * We'll just use unaligned loads (vmovdqu) – safe and fast on modern CPUs. */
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
    jz      .Lreturn

    /* Use scalar popcnt instruction (available since Nehalem/Barcelona) */
.Lscalar_loop:
    movq    (%rsi), %rax
    popcnt  %rax, %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Lreturn:
    vzeroupper                     /* clean YMM state for legacy SSE code */
    ret

    .size   popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
