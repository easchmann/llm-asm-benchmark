.text
.globl atax
.type atax, @function

atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

    # Zero y[0:n].
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax              # byte offset
    movq    %rsi, %r11              # elements remaining

    cmpq    $16, %r11
    jb      .Lzero_check4
    .p2align 4
.Lzero_loop16:
    vmovupd %ymm0,   0(%r8,%rax)
    vmovupd %ymm0,  32(%r8,%rax)
    vmovupd %ymm0,  64(%r8,%rax)
    vmovupd %ymm0,  96(%r8,%rax)
    addq    $128, %rax
    subq    $16, %r11
    cmpq    $16, %r11
    jae     .Lzero_loop16

.Lzero_check4:
    cmpq    $4, %r11
    jb      .Lzero_check_scalar
    .p2align 4
.Lzero_loop4:
    vmovupd %ymm0, (%r8,%rax)
    addq    $32, %rax
    subq    $4, %r11
    cmpq    $4, %r11
    jae     .Lzero_loop4

.Lzero_check_scalar:
    testq   %r11, %r11
    je      .Lrows_init
.Lzero_scalar_loop:
    vmovsd  %xmm0, (%r8,%rax)
    addq    $8, %rax
    decq    %r11
    jne     .Lzero_scalar_loop

.Lrows_init:
    movq    %rdi, %r10              # rows remaining
    .p2align 4
.Lrow_loop:
    # Compute tmp[i] = dot(A[i,:], x), using four vector accumulators.
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xorl    %eax, %eax
    movq    %rsi, %r11

    cmpq    $16, %r11
    jb      .Ldot_check4
    .p2align 4
.Ldot_loop16:
    vmovupd   0(%rdx,%rax), %ymm4
    vmovupd  32(%rdx,%rax), %ymm5
    vmovupd  64(%rdx,%rax), %ymm6
    vmovupd  96(%rdx,%rax), %ymm7

    vmulpd   0(%rcx,%rax), %ymm4, %ymm4
    vmulpd  32(%rcx,%rax), %ymm5, %ymm5
    vmulpd  64(%rcx,%rax), %ymm6, %ymm6
    vmulpd  96(%rcx,%rax), %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %rax
    subq    $16, %r11
    cmpq    $16, %r11
    jae     .Ldot_loop16

.Ldot_check4:
    cmpq    $4, %r11
    jb      .Ldot_reduce
    .p2align 4
.Ldot_loop4:
    vmovupd (%rdx,%rax), %ymm4
    vmulpd  (%rcx,%rax), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rax
    subq    $4, %r11
    cmpq    $4, %r11
    jae     .Ldot_loop4

.Ldot_reduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %r11, %r11
    je      .Ldot_finished
.Ldot_scalar_loop:
    vmovsd  (%rdx,%rax), %xmm1
    vmulsd  (%rcx,%rax), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rax
    decq    %r11
    jne     .Ldot_scalar_loop

.Ldot_finished:
    vmovsd  %xmm0, (%r9)
    vbroadcastsd %xmm0, %ymm0

    # y[j] += A[i,j] * tmp[i].
    xorl    %eax, %eax
    movq    %rsi, %r11

    cmpq    $16, %r11
    jb      .Ly_check4
    .p2align 4
.Ly_loop16:
    vmovupd   0(%rdx,%rax), %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd   0(%r8,%rax), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5,   0(%r8,%rax)

    vmovupd  32(%rdx,%rax), %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6
    vmovupd  32(%r8,%rax), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7,  32(%r8,%rax)

    vmovupd  64(%rdx,%rax), %ymm8
    vmulpd  %ymm0, %ymm8, %ymm8
    vmovupd  64(%r8,%rax), %ymm9
    vaddpd  %ymm8, %ymm9, %ymm9
    vmovupd %ymm9,  64(%r8,%rax)

    vmovupd  96(%rdx,%rax), %ymm10
    vmulpd  %ymm0, %ymm10, %ymm10
    vmovupd  96(%r8,%rax), %ymm11
    vaddpd  %ymm10, %ymm11, %ymm11
    vmovupd %ymm11, 96(%r8,%rax)

    addq    $128, %rax
    subq    $16, %r11
    cmpq    $16, %r11
    jae     .Ly_loop16

.Ly_check4:
    cmpq    $4, %r11
    jb      .Ly_check_scalar
    .p2align 4
.Ly_loop4:
    vmovupd (%rdx,%rax), %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd (%r8,%rax), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r8,%rax)
    addq    $32, %rax
    subq    $4, %r11
    cmpq    $4, %r11
    jae     .Ly_loop4

.Ly_check_scalar:
    testq   %r11, %r11
    je      .Lnext_row
.Ly_scalar_loop:
    vmovsd  (%rdx,%rax), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r8,%rax), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rax)
    addq    $8, %rax
    decq    %r11
    jne     .Ly_scalar_loop

.Lnext_row:
    addq    %rax, %rdx              # advance A by n doubles
    addq    $8, %r9                 # advance tmp by one element
    decq    %r10
    jne     .Lrow_loop

    vzeroupper
    ret

.size atax, .-atax
.section .note.GNU-stack,"",@progbits
