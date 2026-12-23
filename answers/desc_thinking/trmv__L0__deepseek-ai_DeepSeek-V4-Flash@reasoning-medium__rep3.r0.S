/* trmv: computes y = L * x for lower-triangular L (row-major, only j <= i) */
    .text
    .globl  trmv
    .type   trmv, @function

trmv:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load function arguments into stable registers */
    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* L (row pointer, updated each iteration) */
    movq    %rdx, %r14          /* x */
    movq    %rcx, %r15          /* y (output pointer, updated each iteration) */

    /* Compute row stride: n * 8 bytes */
    movq    %r12, %rax
    shlq    $3, %rax            /* %rax = n * 8 */
    movq    %rax, %rbp          /* use %rbp for row stride */

    /* i = 0 */
    xorl    %ebx, %ebx

.Lrow_loop:
    /* while (i < n) */
    cmpq    %r12, %rbx
    jge     .Ldone

    /* length = i+1 */
    movq    %rbx, %r10
    incq    %r10                /* %r10 = i+1 */

    /* Initialize scalar accumulator to 0.0 */
    vxorpd  %xmm1, %xmm1, %xmm1

    /* Initialize j = 0 and prepare for either scalar or vector path */
    xorl    %r11d, %r11d
    cmpq    $4, %r10
    jl      .Lscalar_loop       /* if length < 4, go directly to scalar loop */

    /* Vector accumulator for 4 doubles */
    vxorpd  %ymm0, %ymm0, %ymm0

.Lvector_loop:
    /* While j+4 <= length, process 4 elements */
    leaq    4(%r11), %rcx
    cmpq    %r10, %rcx
    jg      .Lvector_done

    /* Load 4 doubles from L[i][j..j+3] and x[j..j+3] */
    vmovupd (%r13, %r11, 8), %ymm2
    vmovupd (%r14, %r11, 8), %ymm3

    /* Accumulate product into vector accumulator */
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $4, %r11
    jmp     .Lvector_loop

.Lvector_done:
    /* Horizontal sum of ymm0 -> xmm1 (scalar) */
    vextractf128 $1, %ymm0, %xmm2   /* high 2 doubles */
    vaddpd  %xmm2, %xmm0, %xmm0     /* xmm0 = [a0+a2, a1+a3] */

    vpermilpd $1, %xmm0, %xmm2      /* swap -> [a1+a3, a0+a2] */
    vaddpd  %xmm2, %xmm0, %xmm0     /* xmm0[0] = total sum */

    vaddsd  %xmm0, %xmm1, %xmm1     /* add to scalar accumulator */

    /* Fall through to scalar tail (if any) */

.Lscalar_loop:
    /* while (j < length) process scalar */
    cmpq    %r10, %r11
    jge     .Lstore_sum

    vmovsd  (%r13, %r11, 8), %xmm2
    vmovsd  (%r14, %r11, 8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    incq    %r11
    jmp     .Lscalar_loop

.Lstore_sum:
    /* y[i] = scalar accumulator */
    vmovsd  %xmm1, (%r15)

    /* Advance to next row: L += n*8, y += 8, i++ */
    addq    %rbp, %r13
    addq    $8, %r15
    incq    %rbx
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
