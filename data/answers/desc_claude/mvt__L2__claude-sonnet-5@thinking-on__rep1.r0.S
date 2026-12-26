/* call-id: 223142 */
    .text
    .globl mvt
    .type mvt,@function
mvt:
    /* rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A */
    push    %r12

    /* ---------------- Loop 1: x1 = x1 + A * y_1 ---------------- */
    movq    %r9, %r11          /* r11 = row pointer, starts at A */
    movq    %rdi, %r10         /* r10 = outer loop counter = n  */

.L1_outer:
    testq   %r10, %r10
    jz      .L1_done

    movq    %rdi, %rax         /* rax = inner counter = n       */
    movq    %rcx, %r12         /* r12 = y_1 pointer (reset)      */
    vxorpd  %ymm0, %ymm0, %ymm0 /* accumulator = 0               */

.L1_vec:
    cmpq    $4, %rax
    jl      .L1_tail
    vmovupd (%r11), %ymm1       /* A row chunk                   */
    vmovupd (%r12), %ymm2       /* y_1 chunk                     */
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r11
    addq    $32, %r12
    subq    $4, %rax
    jmp     .L1_vec

.L1_tail:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.L1_tail_loop:
    testq   %rax, %rax
    jz      .L1_store
    vmovsd  (%r11), %xmm1
    vmovsd  (%r12), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r11
    addq    $8, %r12
    decq    %rax
    jmp     .L1_tail_loop

.L1_store:
    vmovsd  (%rsi), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %r10
    jmp     .L1_outer

.L1_done:

    /* ---------------- Loop 2: x2 = x2 + A^T * y_2 ---------------- */
    movq    %r9, %r11          /* r11 = row pointer, reset to A  */
    movq    %rdi, %r10         /* r10 = outer loop counter = n   */

.L2_outer:
    testq   %r10, %r10
    jz      .L2_done

    movq    %rdi, %rax         /* rax = inner counter = n        */
    movq    %rdx, %r12         /* r12 = x2 pointer (reset)        */
    vbroadcastsd (%r8), %ymm0  /* broadcast scalar y_2[i]         */
    addq    $8, %r8

.L2_vec:
    cmpq    $4, %rax
    jl      .L2_tail
    vmovupd (%r11), %ymm1       /* A row chunk                    */
    vmovupd (%r12), %ymm2       /* x2 chunk                       */
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r12)
    addq    $32, %r11
    addq    $32, %r12
    subq    $4, %rax
    jmp     .L2_vec

.L2_tail:
    testq   %rax, %rax
    jz      .L2_next

.L2_tail_loop:
    vmovsd  (%r11), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r12), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12)
    addq    $8, %r11
    addq    $8, %r12
    decq    %rax
    jnz     .L2_tail_loop

.L2_next:
    decq    %r10
    jmp     .L2_outer

.L2_done:
    vzeroupper
    pop     %r12
    ret
    .size mvt, .-mvt
