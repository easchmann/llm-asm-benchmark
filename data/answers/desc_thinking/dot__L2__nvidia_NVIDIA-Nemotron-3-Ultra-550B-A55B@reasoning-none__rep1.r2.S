.section .text
.globl dot
.type dot, @function

dot:
    /* System V AMD64 ABI calling convention:
     *   n  -> rdi (64-bit)
     *   x  -> rsi
     *   y  -> rdx
     * Return value (double) -> xmm0
     *
     * Registers used:
     *   rax: loop counter / index (bytes)
     *   rcx: loop counter for vectorized loops (elements)
     *   rsi: pointer to x (preserved across loops)
     *   rdx: pointer to y (preserved across loops)
     *   xmm0: accumulator (low part)
     *   xmm1: accumulator (high part for AVX2 4-wide)
     *   xmm2, xmm3: temporary load registers
     *   ymm0-ymm3: AVX2 256-bit registers
     */

    /* Save original pointers for remainder loops */
    movq    %rsi, %r8        /* r8 = x */
    movq    %rdx, %r9        /* r9 = y */

    /* Check for AVX2 support via CPUID (leaf 7, subleaf 0, EBX bit 5) */
    /* CPUID clobbers rbx, save it */
    pushq   %rbx
    movl    $7, %eax
    xorl    %ecx, %ecx
    cpuid
    bt      $5, %ebx         /* AVX2 bit */
    popq    %rbx             /* restore rbx */
    jnc     .L_sse2_path     /* Jump if AVX2 not supported */

    /* AVX2 path: process 4 doubles per iteration (256-bit = 4 x 64-bit) */
    testq   %rdi, %rdi
    jle     .L_avx2_done
    movq    %rdi, %rcx
    shrq    $2, %rcx         /* rcx = n / 4 */
    je      .L_avx2_remainder

    vxorpd  %ymm0, %ymm0, %ymm0   /* sum0 = 0 */
    vxorpd  %ymm1, %ymm1, %ymm1   /* sum1 = 0 */
    xorl    %eax, %eax            /* byte index = 0 */

.L_avx2_loop:
    vmovupd (%r8,%rax), %ymm2     /* load 4 doubles from x */
    vmovupd (%r9,%rax), %ymm3     /* load 4 doubles from y */
    vfmadd231pd %ymm2, %ymm3, %ymm0   /* sum0 += x * y */
    addq    $32, %rax             /* advance by 32 bytes (4 doubles) */

    vmovupd (%r8,%rax), %ymm2
    vmovupd (%r9,%rax), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm1   /* sum1 += x * y */
    addq    $32, %rax

    decq    %rcx
    jne     .L_avx2_loop

    /* Horizontal add: sum0 += sum1 */
    vaddpd  %ymm1, %ymm0, %ymm0

    /* Reduce ymm0 to scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1   /* high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0     /* add high to low */
    vhaddpd %xmm0, %xmm0, %xmm0     /* horizontal add within low 128 */

.L_avx2_remainder:
    /* Handle remaining 0-3 elements */
    movq    %rdi, %rcx
    andq    $3, %rcx                /* rcx = n % 4 */
    je      .L_avx2_done

    /* Scalar cleanup for remainder */
    movq    %rdi, %rax
    subq    %rcx, %rax              /* rax = n - (n%4) = index of first remainder element */
    salq    $3, %rax                /* byte offset */

.L_avx2_rem_loop:
    vmovsd  (%r8,%rax), %xmm1
    vmulsd  (%r9,%rax), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rax
    decq    %rcx
    jne     .L_avx2_rem_loop

.L_avx2_done:
    vzeroupper
    ret

.L_sse2_path:
    /* SSE2 path: process 2 doubles per iteration (128-bit = 2 x 64-bit) */
    testq   %rdi, %rdi
    jle     .L_sse2_done
    movq    %rdi, %rcx
    shrq    $1, %rcx                /* rcx = n / 2 */
    je      .L_sse2_remainder

    vxorpd  %xmm0, %xmm0, %xmm0     /* accumulator = 0 */
    xorl    %eax, %eax              /* byte index = 0 */

.L_sse2_loop:
    vmovupd (%r8,%rax), %xmm1       /* load 2 doubles from x */
    vmulpd  (%r9,%rax), %xmm1, %xmm1 /* x * y */
    vaddpd  %xmm1, %xmm0, %xmm0     /* accumulate */
    addq    $16, %rax               /* advance by 16 bytes (2 doubles) */
    decq    %rcx
    jne     .L_sse2_loop

    /* Horizontal add the two doubles in xmm0 */
    vhaddpd %xmm0, %xmm0, %xmm0

.L_sse2_remainder:
    /* Handle remaining 0 or 1 element */
    testq   $1, %rdi
    je      .L_sse2_done

    /* One remaining element at index n-1 */
    movq    %rdi, %rax
    decq    %rax                    /* rax = n - 1 */
    salq    $3, %rax                /* byte offset */
    vmovsd  (%r8,%rax), %xmm1
    vmulsd  (%r9,%rax), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.L_sse2_done:
    ret

.size dot, .-dot

