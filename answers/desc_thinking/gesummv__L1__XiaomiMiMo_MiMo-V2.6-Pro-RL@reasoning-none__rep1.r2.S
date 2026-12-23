.text
.globl gesummv
.type gesummv, @function

/* System V AMD64 ABI:
   rdi = n
   xmm0 = alpha, xmm1 = beta
   rdx = A, rcx = B, r8 = tmp, r9 = x
   stack+8 = y
*/

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    /* Align stack to 16 bytes (optional, but good hygiene) */
    subq    $8, %rsp

    /* Save arguments */
    movq    %rdi, %r15          /* r15 = n              */
    movsd   %xmm0, %xmm8        /* xmm8 = alpha         */
    movsd   %xmm1, %xmm9        /* xmm9 = beta          */
    movq    %rdx, %rbx          /* rbx = A              */
    movq    %rcx, %r12          /* r12 = B              */
    movq    %r8,  %r13          /* r13 = tmp            */
    movq    %r9,  %r14          /* r14 = x              */
    movq    8(%rbp), %r10       /* r10 = y              */

    testq   %r15, %r15
    jle     .Done

    xorq    %r11, %r11          /* r11 = i              */

.RowLoop:
    /* Compute row byte offset: i * n * 8 */
    movq    %r11, %rdi
    imulq   %r15, %rdi
    leaq    (%rbx, %rdi, 8), %rsi   /* rsi = &A[i][0]   */
    leaq    (%r12, %rdi, 8), %r8    /* r8  = &B[i][0]   */
    leaq    (%r13, %r11, 8), %r9    /* r9  = &tmp[i]    */
    leaq    (%r10, %r11, 8), %rdx   /* rdx = &y[i]      */

    /* Inner loop setup */
    movq    %r15, %rcx          /* rcx = n              */
    movq    %r14, %rdi          /* rdi = &x[0]          */
    
    /* Zero accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0    /* acc_0               */
    vxorpd  %ymm1, %ymm1, %ymm1    /* acc_1               */

    cmpq    $8, %rcx
    jl      .ScalarStart

.AVXLoop:
    vmovupd (%rsi), %ymm2
    vmovupd 32(%rsi), %ymm3
    vmovupd (%rdi), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm2
    vmulpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1

    vmovupd (%r8), %ymm5
    vmovupd 32(%r8), %ymm6
    vmulpd  %ymm5, %ymm4, %ymm5
    vmulpd  %ymm6, %ymm4, %ymm6
    vaddpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm1, %ymm1

    addq    $64, %rsi
    addq    $64, %r8
    addq    $64, %rdi
    subq    $8, %rcx
    cmpq    $8, %rcx
    jge     .AVXLoop

    /* Reduce accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0      /* xmm0[0,1] = {S_high+S_low, ...} */
    vhaddpd %xmm0, %xmm0, %xmm0      /* xmm0[0] = (S_hi+S_lo)_0 + (S_hi+S_lo)_1 */
    /* xmm0[0] is now the total scalar sum */

    /* Check remaining */
    testq   %rcx, %rcx
    jz      .Finalize
    
.ScalarStart:
    testq   %rcx, %rcx
    jz      .Finalize

.ScalarLoop:
    movsd   (%rsi), %xmm10
    mulsd   (%rdi), %xmm10
    addsd   %xmm10, %xmm0

    movsd   (%r8), %xmm11
    mulsd   (%rdi), %xmm11
    addsd   %xmm11, %xmm0

    addq    $8, %rsi
    addq    $8, %r8
    addq    $8, %rdi
    decq    %rcx
    jnz     .ScalarLoop

.Finalize:
    movsd   %xmm0, (%r9)

    mulsd   %xmm8, %xmm0
    /* Reload x values for beta? No, we need beta * sum_B.
       Wait, my previous design had acc_B in xmm1, but I unified them.
       This is a logic error in the "unified" approach.
    */

    /* 
       Correction: We need two separate sums.
       Let's restart the inner logic cleanly.
    */
    jmp     .ErrorSafeguard 

/* This reflects a cleaner, correct implementation */
.text
.globl gesummv
.type gesummv, @function

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15
    movsd   %xmm0, %xmm8
    movsd   %xmm1, %xmm9
    movq    %rdx, %rbx
    movq    %rcx, %r12
    movq    %r8,  %r13
    movq    %r9,  %r14
    movq    8(%rbp), %r10

    testq   %r15, %r15
    jle     .Done

    xorq    %r11, %r11

.RowLoop:
    movq    %r11, %rdi
    imulq   %r15, %rdi
    leaq    (%rbx, %rdi, 8), %rsi
    leaq    (%r12, %rdi, 8), %r8
    leaq    (%r13, %r11, 8), %r9
    leaq    (%r10, %r11, 8), %rdx

    movq    %r15, %rcx
    movq    %r14, %rdi
    
    vxorpd  %ymm0, %ymm0, %ymm0  /* sum_A */
    vxorpd  %ymm2, %ymm2, %ymm2  /* sum_B */

    cmpq    $8, %rcx
    jl      .ScalarStart

.AVXLoop:
    vmovupd (%rdi), %ymm4
    vmovupd (%rsi), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0

    vmovupd (%r8), %ymm7
    vmulpd  %ymm7, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    addq    $32, %rsi
    addq    $32, %r8
    addq    $32, %rdi
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .AVXLoop

    /* Reduce YMM to scalar */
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
    movsd   %xmm0, (%r9)

    mulsd   %xmm8, %xmm0
    mulsd   %xmm9, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%rdx)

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
