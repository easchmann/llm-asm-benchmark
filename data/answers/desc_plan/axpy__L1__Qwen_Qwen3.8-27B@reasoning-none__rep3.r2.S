/* axpy: y[i] = a * x[i] + y[i] for i in [0, n) */
/* System V AMD64 ABI: n in rdi, a in xmm0, x in rsi, y in rdx */

    .text
    .globl axpy
    .type axpy, @function

axpy:
    /* 
     * Fix the argument mapping:
     * According to System V AMD64 ABI for `void axpy(long n, double a, const double *x, double *y)`:
     * - `n` (long) -> %rdi
     * - `a` (double) -> %xmm0
     * - `x` (pointer) -> %rsi
     * - `y` (pointer) -> %rdx
     *
     * The previous code had incorrect register mapping (used rsi for n, rdx for x, rcx for y).
     *
     * Strategy:
     * 1. Store scalar `a` to the red zone at (%rsp) so we can use `vbroadcastsd` from memory.
     *    We assume the red zone (128 bytes below RSP) is safe because we do not call any
     *    function and do not push anything to the stack.
     * 2. Compute remainder n % 4.
     * 3. Handle the first `rem` elements with scalar double-precision operations.
     * 4. Process the remaining elements in chunks of 4 using AVX (256-bit) vector operations.
     */

    /* Store scalar a to red zone (%rsp) */
    /* Note: We do NOT push anything, so RSP is stable. */
    movsd   %xmm0, (%rsp)

    /* n is in %rdi */
    /* Compute remainder: n % 4 */
    movq    %rdi, %r8
    andq    $3, %r8

    /* Pointers: x in %rsi, y in %rdx */

    /* Handle remainder with scalar ops */
    testq   %r8, %r8
    jz      .Lsetup_vec

.Lscalar_loop:
    /* Load x[i] */
    movsd   (%rsi), %xmm1
    /* Multiply by a */
    mulsd   (%rsp), %xmm1
    /* Load y[i] */
    movsd   (%rdx), %xmm2
    /* Add */
    addsd   %xmm1, %xmm2
    /* Store result */
    movsd   %xmm2, (%rdx)
    /* Advance pointers */
    addq    $8, %rsi
    addq    $8, %rdx
    /* Decrement */
    decq    %r8
    jnz     .Lscalar_loop

.Lsetup_vec:
    /* Adjust n by subtracting remainder */
    subq    %r8, %rdi

    /* Check if we have at least 4 elements left */
    cmpq    $4, %rdi
    jl      .Ldone

    /* Broadcast a to ymm0 */
    /* %ymm0 will hold {a, a, a, a} */
    vbroadcastsd (%rsp), %ymm0

.Lmain_loop:
    /* Load 4 doubles from x (%rsi) into ymm1 */
    vmovupd (%rsi), %ymm1
    /* Load 4 doubles from y (%rdx) into ymm2 */
    vmovupd (%rdx), %ymm2
    /* ymm1 = ymm1 * a */
    vmulpd  %ymm0, %ymm1, %ymm1
    /* ymm2 = ymm2 + ymm1 */
    vaddpd  %ymm1, %ymm2, %ymm2
    /* Store result back to y (%rdx) */
    vmovupd %ymm2, (%rdx)

    /* Advance pointers by 32 bytes (4 * 8) */
    addq    $32, %rsi
    addq    $32, %rdx

    /* Decrement count by 4 */
    subq    $4, %rdi

    /* Check if we still have at least 4 elements */
    cmpq    $4, %rdi
    jge     .Lmain_loop

.Ldone:
    /* Clean up vector registers? Not strictly required for caller-saved, 
       but good practice to ensure no AVX state issues if we used VEX. 
       The compiler caller will save/restore its state. 
       We are done. */
    ret

    .size axpy, .-axpy
