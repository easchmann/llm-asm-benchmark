/* axpy: y[i] = a * x[i] + y[i], for 0 <= i < n
 *
 * GNU as (AT&T syntax), x86-64 Linux, System V calling convention.
 * Arguments: n  (long)        -> RDI
 *            a  (double)      -> XMM0
 *            x  (const double*) -> RSI
 *            y  (double*)     -> RDX
 *
 * Uses AVX for the 4-double vector loop and SSE2 for the scalar tail.
 * Only runnable YMM state means VZEROUPPER before returning.
 */

    .text
    .globl axpy
    .type  axpy, @function
axpy:
    /* Load x and y bases into working pointer registers.
       RSI = x pointer, RDX = y pointer (already there);
       RBX not used; all clobbered regs are caller-saved. */

    /* whole = n & ~3  (number of elements handled by full vectors) */
    movq    %rdi, %rcx
    andq    $-4, %rcx
    shrq    $2, %rcx            /* RCX = number of full 4-double chunks */

    /* Broadcast scalar a into all 4 lanes of YMM1.
       (VBROADCASTSD is an AVX2 instruction, which is permitted.) */
    vbroadcastsd %xmm0, %ymm1

    /* If there are no full chunks, skip straight to the scalar tail. */
    testq   %rcx, %rcx
    je      .Lscalar

.Lloop:
    /* Load 4 doubles of x, multiply by a */
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    /* Load 4 doubles of y, add product */
    vmovupd (%rdx), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    /* Store result back to y */
    vmovupd %ymm3, (%rdx)
    /* Advance pointers by 32 bytes, count down */
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lloop

.Lscalar:
    /* Handle the remaining n mod 4 elements with scalar SSE2.
       RAX = element index starting at whole = n & ~3. */
    movq    %rdi, %rax
    andq    $-4, %rax

.Ltail:
    cmpq    %rdi, %rax
    jae     .Ldone
    movsd   (%rsi,%rax,8), %xmm2    /* x[i]        */
    mulsd   %xmm0, %xmm2            /* a * x[i]    */
    addsd   (%rdx,%rax,8), %xmm2    /* + y[i]      */
    movsd   %xmm2, (%rdx,%rax,8)    /* store y[i]  */
    incq    %rax
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
