/*
 * double nrm2(long n, const double *x)
 *
 * Computes sqrt(sum_{i=0}^{n-1} x[i]*x[i])
 *
 * System V ABI:
 *   n in rdi, x in rsi
 *   result in xmm0
 */

    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    /* n in rdi, x in rsi */
    /* rcx = i (element index) */
    /* rax = n & ~3 (multiple of 4) */

    xorl    %ecx, %ecx          /* i = 0 */
    andq    $-4, %rdi           /* rdi = n & ~3 (we'll use this as the loop bound for vector part) */
    vpxor   %ymm0, %ymm0, %ymm0 /* ymm0 = 0 (accumulator) */

    /* Save original n in a register we need later for scalar tail */
    /* We'll use r8 or just reload from memory? Let's save original n */
    movq    %rsi, %r8           /* save x pointer temporarily? No, let's be careful */
    /* Actually, let's keep it simpler:
       - Use rdx for the vector loop limit (n & ~3)
       - Keep rdi as original n
       - Use rsi as x pointer throughout
    */

    /* Let me redo the register plan:
       rdi = n (original, needed for scalar loop limit)
       rsi = x pointer (base)
       rdx = n & ~3 (vector loop limit)
       rcx = current index i
       ymm0 = vector accumulator
       ymm1/xmm1 = temp
    */

    /* Reset: we already modified rdi, so let's start over properly */
    /* Actually, let me just rewrite cleanly */
    /* The code above has an issue. Let me restart the function body properly. */

    /* I'll just provide the corrected version directly below */
    .previous

/* Corrected implementation */
    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    /* rdi = n, rsi = x */
    /* Preserve n in rdi, save x in rsi */
    
    /* rdx = n & ~3 */
    movq    %rdi, %rdx
    andq    $-4, %rdx           /* rdx = n & ~3 */
    
    xorl    %ecx, %ecx          /* i = 0 */
    vpxor   %ymm0, %ymm0, %ymm0 /* ymm0 = 0 (accumulator) */

    /* Vector loop: process 4 doubles at a time while i < rdx */
    /* rdx is the limit (multiple of 4) */
1:
    cmpq    %rdx, %rcx
    jge     2f

    /* Load 4 doubles from x + i*8 */
    vmovupd (%rsi, %rcx, 8), %ymm1

    /* Square: ymm1 * ymm1 */
    vmulpd  %ymm1, %ymm1, %ymm1

    /* Add to accumulator */
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     1b

2:
    /* Reduce ymm0: sum all 4 lanes into low 64 bits of xmm0 */
    /* ymm0: [a0, a1, a2, a3] */
    
    /* Add upper 128 bits to lower 128 bits */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd    %xmm1, %xmm0, %xmm0
    /* Now xmm0: [a0+a2, a1+a3] */
    
    /* Sum the two doubles in xmm0 */
    /* Extract the upper 64-bit double from xmm0 */
    /* Use vextractf128 won't work for 64-bit. Use vpermilpd or shuffle */
    /* Better: use vshufpd or just use 128-bit approach */
    
    /* Use vextractf128 is for 128-bit. For 64-bit, we can use:
       vpermilpd or haddpd
    */
    /* Let's use vaddpd with itself after permuting, or simpler:
       vshufpd $0x1, %xmm0, %xmm0, %xmm1  -- swap halves
       vaddsd %xmm1, %xmm0, %xmm0
    */
    vshufpd $1, %xmm0, %xmm0, %xmm1   /* xmm1 = [a1+a3, a0+a2] */
    vaddsd  %xmm1, %xmm0, %xmm0       /* xmm0 = [a0+a1+a2+a3, ...] */

    /* Now xmm0 holds the sum of the vector-processed elements */

    /* Scalar loop for remaining elements: from i = rdx to n-1 */
    /* rcx is already at rdx (the first index not processed by vector loop) */
    /* n is in rdi */
3:
    cmpq    %rdi, %rcx
    jge     4f

    /* Load x[i], square, add to xmm0 */
    vmovsd  (%rsi, %rcx, 8), %xmm1
    vmulpd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rcx
    jmp     3b

4:
    /* Take square root of the sum */
    vsqrtsd %xmm0, %xmm0, %xmm0

    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
