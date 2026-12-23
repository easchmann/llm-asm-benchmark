.text
.globl gesummv
.type gesummv, @function

/* System V AMD64 ABI:
   rdi = n, xmm0 = alpha, xmm1 = beta
   rdx = A, rcx = B, r8 = tmp, r9 = x
   8(%rsp) on entry -> 16(%rbp) after pushq %rbp = y
*/
gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            /* align stack to 16 bytes */

    movq    %rdi, %r15          /* r15 = n */
    movsd   %xmm0, %xmm8        /* xmm8 = alpha */
    movsd   %xmm1, %xmm9        /* xmm9 = beta */
    movq    %rdx, %rbx          /* rbx = A */
    movq    %rcx, %r12          /* r12 = B */
    movq    %r8,  %r13          /* r13 = tmp */
    movq    %r9,  %r14          /* r14 = x */
    movq    16(%rbp), %r10      /* r10 = y */

    testq   %r15, %r15
    jle     .Done

    xorq    %r11, %r11          /* r11 = i */

.RowLoop:
    movq    %r11, %rdi
    imulq   %r15, %rdi          /* rdi = i*n */
    leaq    (%rbx, %rdi, 8), %rsi   /* rsi = &A[i][0] */
    leaq    (%r12, %rdi, 8), %r8    /* r8  = &B[i][0] */
    leaq    (%r13, %r11, 8), %rdx   /* rdx = &tmp[i] */

    movq    %r14, %rdi          /* rdi = x cursor starting at x[0] */

    vxorpd  %ymm0, %ymm0, %ymm0    /* acc_A */
    vxorpd  %ymm2, %ymm2, %ymm2    /* acc_B */

    movq    %r15, %rcx              /* rcx = remaining elements */
    cmpq    $4, %rcx
    jl      .ScalarStart

.AVXLoop:
    vmovupd (%rdi), %ymm4           /* x[j..j+3] */
    vmovupd (%rsi), %ymm5           /* A[i][j..j+3] */
    vmulpd  %ymm5, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0

    vmovupd (%r8), %ymm7            /* B[i][j..j+3] */
    vmulpd  %ymm7, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    addq    $32, %rsi
    addq    $32, %r8
    addq    $32, %rdi
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .AVXLoop

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    jmp     .RemainderCheck

.ScalarStart:
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm2, %xmm2, %xmm2

.RemainderCheck:
    testq   %rcx, %rcx
    jz      .Finalize

.ScalarLoop:
    movsd   (%rdi), %xmm10
    movsd   (%rsi), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   %xmm11, %xmm0

    movsd   (%r8), %xmm12
    mulsd   %xmm10, %xmm12
    addsd   %xmm12, %xmm2

    addq    $8, %rsi
    addq    $8, %r8
    addq    $8, %rdi
    decq    %rcx
    jnz     .ScalarLoop

.Finalize:
    movsd   %xmm0, (%rdx)       /* tmp[i] = sum_A */

    mulsd   %xmm8, %xmm0        /* alpha * sum_A */
    mulsd   %xmm9, %xmm2        /* beta * sum_B */
    addsd   %xmm2, %xmm0
    leaq    (%r10, %r11, 8), %rsi   /* rsi = &y[i] */
    movsd   %xmm0, (%rsi)

    incq    %r11
    cmpq    %r15, %r11
    jl      .RowLoop

.Done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .note.GNU-stack,"",@progbits
