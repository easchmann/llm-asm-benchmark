/* gesummv: y = alpha * (A * x) + beta * (B * x)
   Uses AVX for 4-way vectorization. Tail handled with scalar.
*/

    .text
    .globl  gesummv
    .type   gesummv, @function

gesummv:
    /* Save callee-saved registers */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Preserve alpha, beta in xmm8, xmm9 */
    movapd  %xmm0, %xmm8
    movapd  %xmm1, %xmm9

    /* n = rdi */
    mov     %rdi, %r10
    test    %r10, %r10
    jz      .Lend               /* if n==0, return */

    /* step = n * 8 (bytes per row) */
    mov     %r10, %rax
    shl     $3, %rax
    mov     %rax, %rbx

    /* Pointers: A=rsi, B=rdx, x=r8, y=r9 */
    mov     %rsi, %r12          /* A_row = A */
    mov     %rdx, %r13          /* B_row = B */
    mov     %r8,  %r14          /* x (constant) */
    mov     %r9,  %r15          /* y (output) */

    xor     %r11d, %r11d        /* i = 0 */

.Lrow_loop:
    cmp     %r10, %r11
    jge     .Lend

    /* zero accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0 /* sumA_vec */
    vxorpd  %ymm1, %ymm1, %ymm1 /* sumB_vec */
    vxorpd  %xmm10, %xmm10, %xmm10 /* scalar tail sumA */
    vxorpd  %xmm11, %xmm11, %xmm11 /* scalar tail sumB */

    xor     %ecx, %ecx          /* j = 0 */

.Lj_vec_loop:
    mov     %r10, %rax
    sub     %rcx, %rax          /* remaining = n - j */
    cmp     $4, %rax
    jl      .Lj_tail_loop

    /* load 4 doubles from A, B, x */
    vmovupd (%r12,%rcx,8), %ymm2
    vmovupd (%r13,%rcx,8), %ymm3
    vmovupd (%r14,%rcx,8), %ymm4

    vmulpd  %ymm4, %ymm2, %ymm2 /* A*x */
    vaddpd  %ymm2, %ymm0, %ymm0

    vmulpd  %ymm4, %ymm3, %ymm3 /* B*x */
    vaddpd  %ymm3, %ymm1, %ymm1

    add     $4, %rcx
    jmp     .Lj_vec_loop

.Lj_tail_loop:
    cmp     %rcx, %r10
    jle     .Lj_done

    /* scalar tail for A */
    movsd   (%r12,%rcx,8), %xmm2
    movsd   (%r14,%rcx,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm10

    /* scalar tail for B */
    movsd   (%r13,%rcx,8), %xmm2
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm11

    inc     %rcx
    jmp     .Lj_tail_loop

.Lj_done:
    /* reduce sumA_vec (ymm0) to scalar in xmm2 */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm0, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd  %xmm10, %xmm2, %xmm2   /* sumA total */

    /* reduce sumB_vec (ymm1) to scalar in xmm3 */
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm1, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vaddsd  %xmm11, %xmm3, %xmm3   /* sumB total */

    /* y[i] = alpha * sumA + beta * sumB */
    vmulsd  %xmm8, %xmm2, %xmm2
    vmulsd  %xmm9, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    movsd   %xmm2, (%r15)          /* store y[i] */

    /* advance row pointers */
    add     %rbx, %r12             /* A_row += n*8 */
    add     %rbx, %r13             /* B_row += n*8 */
    add     $8, %r15               /* y_row++ */

    inc     %r11                   /* i++ */
    jmp     .Lrow_loop

.Lend:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   gesummv, .-gesummv
