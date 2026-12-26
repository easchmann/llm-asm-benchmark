    .text
    .p2align 4
    .globl fwd_bwd_apply
    .type fwd_bwd_apply, @function

fwd_bwd_apply:
    movq    8(%rsp), %r10

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /*
     * rdi = w
     * rsi = g
     * rdx = M
     * rcx = cols
     * r8  = h
     * r9  = z
     * r10 = rows
     * r15 = rows * 8
     */
    movq    %r10, %r15
    shlq    $3, %r15

    /* Zero g. */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r11d, %r11d
    movq    %r10, %rax
    andq    $-4, %rax

    cmpq    %rax, %r11
    jae     .Lzero_tail_test

.Lzero_vector:
    vmovupd %ymm0, (%rsi,%r11,8)
    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .Lzero_vector

.Lzero_tail_test:
    cmpq    %r10, %r11
    jae     .Lzero_done

.Lzero_tail:
    vmovsd  %xmm0, (%rsi,%r11,8)
    incq    %r11
    cmpq    %r10, %r11
    jb      .Lzero_tail

.Lzero_done:
    cmpq    $4, %rcx
    jb      .Lremainder_test

    /*
     * Four-column kernel.  This walks four contiguous matrix columns
     * simultaneously, reusing each z row for all four dot products.
     *
     * rbx/r12/r13/r14 are the current pointers to columns j..j+3.
     * ymm0..ymm3 accumulate the corresponding h values.
     * ymm8..ymm11 contain w[j]..w[j+3], broadcast to four lanes.
     */
    .p2align 4
.Lfour_cols:
    movq    %rdx, %rbx
    leaq    (%rdx,%r15), %r12
    leaq    (%r12,%r15), %r13
    leaq    (%r13,%r15), %r14

    vmovsd  0(%rdi), %xmm8
    vmovsd  8(%rdi), %xmm9
    vmovsd  16(%rdi), %xmm10
    vmovsd  24(%rdi), %xmm11
    vbroadcastsd %xmm8,  %ymm8
    vbroadcastsd %xmm9,  %ymm9
    vbroadcastsd %xmm10, %ymm10
    vbroadcastsd %xmm11, %ymm11

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorl    %r11d, %r11d
    movq    %r10, %rax
    andq    $-4, %rax

    cmpq    %rax, %r11
    jae     .Lfour_reduce

    .p2align 4
.Lfour_vector:
    vmovupd (%rbx), %ymm4
    vmovupd (%r12), %ymm5
    vmovupd (%r13), %ymm6
    vmovupd (%r14), %ymm7

    vmovupd (%rsi,%r11,8), %ymm12
    vmovupd (%r9,%r11,8),  %ymm13

    vmulpd  %ymm8, %ymm4, %ymm14
    vaddpd  %ymm14, %ymm12, %ymm12
    vmulpd  %ymm13, %ymm4, %ymm15
    vaddpd  %ymm15, %ymm0, %ymm0

    vmulpd  %ymm9, %ymm5, %ymm14
    vaddpd  %ymm14, %ymm12, %ymm12
    vmulpd  %ymm13, %ymm5, %ymm15
    vaddpd  %ymm15, %ymm1, %ymm1

    vmulpd  %ymm10, %ymm6, %ymm14
    vaddpd  %ymm14, %ymm12, %ymm12
    vmulpd  %ymm13, %ymm6, %ymm15
    vaddpd  %ymm15, %ymm2, %ymm2

    vmulpd  %ymm11, %ymm7, %ymm14
    vaddpd  %ymm14, %ymm12, %ymm12
    vmulpd  %ymm13, %ymm7, %ymm15
    vaddpd  %ymm15, %ymm3, %ymm3

    vmovupd %ymm12, (%rsi,%r11,8)

    addq    $32, %rbx
    addq    $32, %r12
    addq    $32, %r13
    addq    $32, %r14
    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .Lfour_vector

.Lfour_reduce:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    cmpq    %r10, %r11
    jae     .Lfour_store_h

.Lfour_scalar_tail:
    vmovsd  (%rsi,%r11,8), %xmm12
    vmovsd  (%r9,%r11,8),  %xmm13

    vmovsd  (%rbx), %xmm4
    vmovapd %xmm4, %xmm5
    vmulsd  %xmm8, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm12, %xmm12
    vmulsd  %xmm13, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    vmovsd  (%r12), %xmm4
    vmovapd %xmm4, %xmm5
    vmulsd  %xmm9, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm12, %xmm12
    vmulsd  %xmm13, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    vmovsd  (%r13), %xmm4
    vmovapd %xmm4, %xmm5
    vmulsd  %xmm10, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm12, %xmm12
    vmulsd  %xmm13, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vmovsd  (%r14), %xmm4
    vmovapd %xmm4, %xmm5
    vmulsd  %xmm11, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm12, %xmm12
    vmulsd  %xmm13, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    vmovsd  %xmm12, (%rsi,%r11,8)

    addq    $8, %rbx
    addq    $8, %r12
    addq    $8, %r13
    addq    $8, %r14
    incq    %r11
    cmpq    %r10, %r11
    jb      .Lfour_scalar_tail

.Lfour_store_h:
    vmovsd  %xmm0, 0(%r8)
    vmovsd  %xmm1, 8(%r8)
    vmovsd  %xmm2, 16(%r8)
    vmovsd  %xmm3, 24(%r8)

    addq    $32, %rdi
    addq    $32, %r8
    movq    %r14, %rdx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lfour_cols

.Lremainder_test:
    testq   %rcx, %rcx
    je      .Ldone

    /* One-column kernel for the remaining one to three columns. */
    .p2align 4
.Lone_col:
    movq    %rdx, %rbx

    vmovsd  (%rdi), %xmm8
    vbroadcastsd %xmm8, %ymm8
    vxorpd  %ymm0, %ymm0, %ymm0

    xorl    %r11d, %r11d
    movq    %r10, %rax
    andq    $-4, %rax

    cmpq    %rax, %r11
    jae     .Lone_reduce

    .p2align 4
.Lone_vector:
    vmovupd (%rbx), %ymm4
    vmovupd (%rsi,%r11,8), %ymm5
    vmulpd  %ymm8, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rsi,%r11,8)

    vmulpd  (%r9,%r11,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0

    addq    $32, %rbx
    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .Lone_vector

.Lone_reduce:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    cmpq    %r10, %r11
    jae     .Lone_store

.Lone_scalar:
    vmovsd  (%rsi,%r11,8), %xmm5
    vmovsd  (%rbx), %xmm4
    vmovapd %xmm4, %xmm6
    vmulsd  %xmm8, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%rsi,%r11,8)

    vmulsd  (%r9,%r11,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    addq    $8, %rbx
    incq    %r11
    cmpq    %r10, %r11
    jb      .Lone_scalar

.Lone_store:
    vmovsd  %xmm0, (%r8)
    movq    %rbx, %rdx
    addq    $8, %rdi
    addq    $8, %r8
    decq    %rcx
    jne     .Lone_col

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size fwd_bwd_apply, .-fwd_bwd_apply
    .section .note.GNU-stack,"",@progbits
