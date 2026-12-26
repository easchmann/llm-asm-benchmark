.text
.globl mvt
.type mvt, @function
.p2align 4
mvt:
    /*
     * Arguments:
     *   rdi = n, rsi = x1, rdx = x2
     *   rcx = y_1, r8 = y_2, r9 = A
     *
     * The two computations are fused by rows of A.  For row i:
     *   - accumulate x1[i]'s dot product;
     *   - add A[i,j] * y_2[i] to x2[j] for every j.
     */
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r12
    shlq    $3, %r12              /* r12 = n * 8, row size in bytes */

    movq    %rdi, %r13
    andq    $-4, %r13
    shlq    $3, %r13              /* r13 = bytes covered by 4-wide vectors */

    movq    %rdi, %r14
    andq    $-15, %r14
    shlq    $3, %r14              /* r14 = bytes covered by 16-wide blocks */

    xorl    %r10d, %r10d          /* r10 = i */

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    vbroadcastsd (%r8,%r10,8), %ymm4
    xorl    %eax, %eax            /* byte offset within the current row */

    /* Process 16 doubles per iteration, using four independent sums. */
.Lrow_vec16_loop:
    cmpq    %r14, %rax
    jae     .Lrow_vec16_done

    vmovupd 0(%r9,%rax), %ymm5
    vmulpd  0(%rcx,%rax), %ymm5, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmovupd 0(%rdx,%rax), %ymm7
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm7, %ymm7
    vmovupd %ymm7, 0(%rdx,%rax)

    vmovupd 32(%r9,%rax), %ymm5
    vmulpd  32(%rcx,%rax), %ymm5, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmovupd 32(%rdx,%rax), %ymm7
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm7, %ymm7
    vmovupd %ymm7, 32(%rdx,%rax)

    vmovupd 64(%r9,%rax), %ymm5
    vmulpd  64(%rcx,%rax), %ymm5, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmovupd 64(%rdx,%rax), %ymm7
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm7, %ymm7
    vmovupd %ymm7, 64(%rdx,%rax)

    vmovupd 96(%r9,%rax), %ymm5
    vmulpd  96(%rcx,%rax), %ymm5, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    vmovupd 96(%rdx,%rax), %ymm7
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm7, %ymm7
    vmovupd %ymm7, 96(%rdx,%rax)

    addq    $128, %rax
    jmp     .Lrow_vec16_loop

.Lrow_vec16_done:
    cmpq    %r13, %rax
    jae     .Lrow_reduce

    /* Process remaining complete groups of four doubles. */
.Lrow_vec4_loop:
    vmovupd (%r9,%rax), %ymm5
    vmulpd  (%rcx,%rax), %ymm5, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0

    vmovupd (%rdx,%rax), %ymm7
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm7, %ymm7
    vmovupd %ymm7, (%rdx,%rax)

    addq    $32, %rax
    cmpq    %r13, %rax
    jb      .Lrow_vec4_loop

.Lrow_reduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmpq    %r12, %rax
    jae     .Lrow_store_x1

    /* Scalar tail for the final zero to three elements. */
.Lrow_scalar_loop:
    vmovsd  (%r9,%rax), %xmm1
    vmulsd  (%rcx,%rax), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vmovsd  (%rdx,%rax), %xmm3
    vmulsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx,%rax)

    addq    $8, %rax
    cmpq    %r12, %rax
    jb      .Lrow_scalar_loop

.Lrow_store_x1:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)

    addq    %r12, %r9             /* advance to the next row of A */
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size mvt, .-mvt
.section .note.GNU-stack,"",@progbits
