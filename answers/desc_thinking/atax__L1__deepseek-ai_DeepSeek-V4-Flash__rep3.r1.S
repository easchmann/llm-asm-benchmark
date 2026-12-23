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
5:
    movq    $0, (%rdi)
    addq    $8, %rdi
    decq    %rsi
    jnz     5b
.Lzero_done:

    /* Initialize pointers */
    movq    %rdx, %r12           # A pointer
    movq    %r9, %r13            # tmp pointer

    xorl    %ebx, %ebx           # i = 0
.Lrow_loop:
    cmpq    %r10, %rbx
    jge     .Ldone

    /* Compute row offset = i * n * 8 */
    movq    %rbx, %rax
    imulq   %r11, %rax
    shlq    $3, %rax
    movq    %rdx, %r15           # r15 = A + row_offset
    addq    %rax, %r15

    /* tmp[i] = sum_j A[i*n+j] * x[j] */
    vxorpd  %ymm0, %ymm0, %ymm0  # accumulator
    xorl    %ecx, %ecx           # j = 0

    /* Vectorized dot product loop (4 elements at a time) */
    movq    %r11, %r14
    shrq    $2, %r14             # count of 4-element chunks
    testq   %r14, %r14
    jz      .Lscalar_dot
    movq    %r15, %rsi           # row ptr for dot
    movq    %rcx, %rdi           # x ptr

7:
    vmovupd (%rsi), %ymm1        # A[i][j..j+3]
    vmovupd (%rdi), %ymm2        # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %r14
    jnz     7b

    /* Horizontal sum of ymm0 into scalar */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovq   %xmm0, %rax
    movq    %rax, %r13           # tmp[i] = sum

    /* Scalar tail */
.Lscalar_dot:
    movq    %r11, %r14
    andq    $3, %r14
    testq   %r14, %r14
    jz      .Ldot_done
    movq    %r15, %rsi
    movq    %rcx, %rdi
8:
    movsd   (%rsi), %xmm1
    mulsd   (%rdi), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r14
    jnz     8b

    /* Extract final double from xmm0 */
    vmovq   %xmm0, %rax
    movq    %rax, (%r13)         # tmp[i] = sum
.Ldot_done:

    /* Now y[j] += A[i][j] * tmp[i] */
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm1   # ymm1 = tmp[i] replicated

    /* Vectorized update over columns */
    movq    %r11, %r14
    shrq    $2, %r14
    testq   %r14, %r14
    jz      .Lscalar_update
    movq    %r15, %rsi           # A row
    movq    %r8, %rdi            # y pointer

9:
    vmovupd (%rsi), %ymm2        # A[i][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2  # * tmp[i]
    vmovupd (%rdi), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %r14
    jnz     9b

.Lscalar_update:
    movq    %r11, %r14
    andq    $3, %r14
    testq   %r14, %r14
    jz      .Lupdate_done
    movq    %r15, %rsi           # current row
    movq    %r8, %rdi            # current y
10:
    movsd   (%rsi), %xmm2
    mulsd   %xmm0, %xmm2
    vaddsd  (%rdi), %xmm2, %xmm2
    movsd   %xmm2, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r14
    jnz     10b

.Lupdate_done:
    /* Move to next row */
    addq    $8, %r13             # tmp++
    incq    %rbx
    jmp     .Lrow_loop

.Ldone:
    /* restore regs and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
