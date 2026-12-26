/* atax.S - AT&T syntax, x86-64, AVX2 */

    .text
    .globl atax
    .type atax, @function

/*
 * void atax(long m, long n,
 *           const double *A, const double *x,
 *           double *y, double *tmp)
 */
atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $0x20, %rsp          # align stack (no calls, but for safety)

    /* Parameters:
     *   rdi = m
     *   rsi = n
     *   rdx = A
     *   rcx = x
     *   r8  = y
     *   r9  = tmp
     */

    movq    %rdi, %r10           # m
    movq    %rsi, %r11           # n

    /* Zero y[0..n-1] */
    xorl    %eax, %eax
    testq   %r11, %r11
    jz      .Lzero_done
    movq    %r8, %rdi
    movq    %r11, %rsi
    xorl    %edx, %edx
    /* Since we can't call memset, do it manually */
    movq    %rdi, %rdx
    movq    %rsi, %rcx
5:
    movq    $0, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     5b
.Lzero_done:

    /* Initialize row pointer and tmp pointer */
    movq    %rdx, %r12           # A row pointer (starts at A)
    movq    %r9, %r13            # tmp pointer

    xorl    %ebx, %ebx           # i = 0
.Lrow_loop:
    cmpq    %r10, %rbx
    jge     .Ldone

    /* tmp[i] = sum_j A[i*n+j] * x[j] */
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0  # accumulator
    xorl    %ecx, %ecx           # j = 0

    /* Vectorized dot product loop (n maybe not multiple of 4) */
    movq    %r11, %r14
    shrq    $2, %r14             # count of 4-element chunks
    testq   %r14, %r14
    jz      .Lscalar_dot
    movq    %r12, %r15           # row ptr for dot
    movq    %rcx, %rdi           # x ptr (but we'll use rcx anyway)

7:
    vmovupd (%r15), %ymm1        # A[i][j..j+3]
    vmovupd (%rcx), %ymm2        # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r15
    addq    $32, %rcx
    decq    %r14
    jnz     7b

    /* Horizontal sum of ymm0 into scalar */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovq   %xmm0, %rax

    /* Scalar tail */
.Lscalar_dot:
    movq    %r11, %r14
    andq    $3, %r14
    testq   %r14, %r14
    jz      .Ldot_done
    movq    %r12, %r15
8:
    movsd   (%r15), %xmm1
    mulsd   (%rcx), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r15
    addq    $8, %rcx
    decq    %r14
    jnz     8b

    /* Extract final double from xmm0 */
    vmovq   %xmm0, %rax
.Ldot_done:
    movq    %rax, (%r13)         # tmp[i] = sum

    /* Now y[j] += A[i][j] * tmp[i] */
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm1   # ymm1 = tmp[i] replicated

    /* Vectorized update over columns */
    movq    %r11, %r14
    shrq    $2, %r14
    testq   %r14, %r14
    jz      .Lscalar_update
    movq    %r12, %r15           # A row
    movq    %r8, %rdi            # y pointer

9:
    vmovupd (%r15), %ymm2        # A[i][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2  # * tmp[i]
    vmovupd (%rdi), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    addq    $32, %r15
    addq    $32, %rdi
    decq    %r14
    jnz     9b
    movq    %rdi, %r8            # update y pointer (was advanced)

.Lscalar_update:
    movq    %r11, %r14
    andq    $3, %r14
    movq    %r12, %r15           # current row
    movq    %r8, %rdi            # current y
10:
    movsd   (%r15), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   (%rdi), %xmm2
    movsd   %xmm2, (%rdi)
    addq    $8, %r15
    addq    $8, %rdi
    decq    %r14
    jnz     10b
    movq    %rdi, %r8            # save y pointer

    /* Move to next row */
    imulq   %r11, %rbx           # (unused here) but update row pointer:
    movq    %r11, %rax
    shlq    $3, %rax             # n * 8
    addq    %rax, %r12           # A += n*8
    addq    $8, %r13             # tmp++
    incq    %rbx
    jmp     .Lrow_loop

.Ldone:
    /* restore regs and return */
    addq    $0x20, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
