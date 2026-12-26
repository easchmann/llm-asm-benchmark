    .text
    .globl  cross_accumulate
    .type   cross_accumulate, @function
cross_accumulate:
    pushq   %r13

    /* r11 = number of columns remaining, r10 = column stride in bytes. */
    movq    %rdx, %r11
    leaq    (,%rdx,8), %r10

    /* r13 = byte offset just past the last complete four-double group. */
    movq    %rdx, %rax
    andq    $-4, %rax
    leaq    (,%rax,8), %r13

    .p2align 4
.Lcolumn_loop:
    /* Broadcast b[j]; accumulate dot(K column j, c) in ymm1/ymm5. */
    vbroadcastsd (%rdi), %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm5, %ymm5, %ymm5
    xorl    %eax, %eax

    /* rdx = end of the part processed eight doubles at a time. */
    movq    %r13, %rdx
    andq    $-64, %rdx
    testq   %rdx, %rdx
    jz      .Lafter_eight

    .p2align 4
.Leight_rows:
    vmovupd (%rcx,%rax), %ymm2
    vmovupd (%r8,%rax), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rax)
    vmulpd  (%r9,%rax), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 32(%rcx,%rax), %ymm6
    vmovupd 32(%r8,%rax), %ymm7
    vmulpd  %ymm0, %ymm6, %ymm8
    vaddpd  %ymm8, %ymm7, %ymm7
    vmovupd %ymm7, 32(%r8,%rax)
    vmulpd  32(%r9,%rax), %ymm6, %ymm8
    vaddpd  %ymm8, %ymm5, %ymm5

    addq    $64, %rax
    cmpq    %rdx, %rax
    jb      .Leight_rows

.Lafter_eight:
    /* At most one complete four-double group remains. */
    cmpq    %r13, %rax
    je      .Lreduce_dot

    vmovupd (%rcx,%rax), %ymm2
    vmovupd (%r8,%rax), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rax)
    vmulpd  (%r9,%rax), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $32, %rax

.Lreduce_dot:
    vaddpd  %ymm5, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    /* Handle the remaining zero to three rows scalarly. */
    cmpq    %r10, %rax
    jae     .Ladd_to_v

    .p2align 4
.Lscalar_rows:
    vmovsd  (%rcx,%rax), %xmm2
    vmovsd  (%r8,%rax), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rax)

    vmulsd  (%r9,%rax), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    addq    $8, %rax
    cmpq    %r10, %rax
    jb      .Lscalar_rows

.Ladd_to_v:
    vaddsd  (%rsi), %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)

    /* Advance to the next matrix column and its b and v elements. */
    addq    %r10, %rcx
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %r11
    jnz     .Lcolumn_loop

    vzeroupper
    popq    %r13
    ret

    .size   cross_accumulate, .-cross_accumulate
    .section .note.GNU-stack,"",@progbits
