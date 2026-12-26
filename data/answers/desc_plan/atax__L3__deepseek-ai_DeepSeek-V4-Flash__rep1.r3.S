    .text
    .globl atax
    .type atax, @function

atax:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          /* m */
    movq    %rsi, %rbp          /* n */
    movq    %rdx, %r12          /* A */
    movq    %rcx, %r13          /* x */
    movq    %r8,  %r14          /* y */
    movq    %r9,  %r15          /* tmp */

    /* ========= Phase 1: tmp[i] = sum_j A[i*n+j] * x[j] ========= */
    xorl    %r8d, %r8d          /* i = 0 */
.L1_outer:
    cmpq    %rbx, %r8
    jge     .L1_done

    /* Use xmm0 for vector accumulator, xmm5 for scalar accumulator */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm5, %xmm5, %xmm5

    /* row base: A + i*n*8 */
    movq    %rbp, %rax
    shlq    $3, %rax
    imulq   %r8, %rax
    addq    %r12, %rax
    movq    %rax, %rcx          /* row_ptr */

    /* inner loop over j step 4 */
    xorl    %esi, %esi
    movq    %rbp, %rdi
    andq    $-4, %rdi
    testq   %rdi, %rdi
    jz      .L1_tail

.L1_vec:
    vmovupd (%rcx,%rsi,8), %ymm1
    vmovupd (%r13,%rsi,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %rsi
    cmpq    %rdi, %rsi
    jl      .L1_vec

    /* Reduce ymm0 to scalar and add to xmm5 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5

    /* Reset ymm0 for potential tail vector ops */
    vxorpd  %ymm0, %ymm0, %ymm0

.L1_tail:
    movq    %rbp, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .L1_store

    cmpq    $2, %rax
    jl      .L1_scalar1

    vmovupd (%rcx,%rsi,8), %xmm1
    vmovupd (%r13,%rsi,8), %xmm2
    vfmadd231pd %xmm1, %xmm2, %xmm0
    addq    $2, %rsi
    subq    $2, %rax

.L1_scalar1:
    testq   %rax, %rax
    jz      .L1_tail_done

    vmovsd  (%rcx,%rsi,8), %xmm1
    vmovsd  (%r13,%rsi,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.L1_tail_done:
    /* Reduce xmm0 (tail accumulator) and add to xmm5 */
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5

.L1_store:
    vmovsd  %xmm5, (%r15,%r8,8)

    incq    %r8
    jmp     .L1_outer
.L1_done:

    /* ========= Phase 2: y[j] = sum_i A[i*n+j] * tmp[i] ========= */
    /* Zero out y */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
.L2_zero:
    cmpq    %rbp, %rax
    jge     .L2_zero_done
    vmovsd  %xmm0, (%r14,%rax,8)
    incq    %rax
    jmp     .L2_zero
.L2_zero_done:

    /* outer loop over i */
    xorl    %r8d, %r8d
.L2_outer:
    cmpq    %rbx, %r8
    jge     .L2_done

    /* load tmp[i], broadcast to ymm2 */
    vmovsd  (%r15,%r8,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* row base: A + i*n*8 */
    movq    %rbp, %rax
    shlq    $3, %rax
    imulq   %r8, %rax
    addq    %r12, %rax
    movq    %rax, %rcx

    /* inner loop over j step 4 */
    xorl    %esi, %esi
    movq    %rbp, %rdi
    andq    $-4, %rdi
    testq   %rdi, %rdi
    jz      .L2_tail

.L2_vec:
    vmovupd (%rcx,%rsi,8), %ymm1
    vmovupd (%r14,%rsi,8), %ymm0
    vfmadd231pd %ymm1, %ymm2, %ymm0
    vmovupd %ymm0, (%r14,%rsi,8)
    addq    $4, %rsi
    cmpq    %rdi, %rsi
    jl      .L2_vec

.L2_tail:
    movq    %rbp, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .L2_next

    cmpq    $2, %rax
    jl      .L2_scalar1

    vmovupd (%rcx,%rsi,8), %xmm1
    vmovupd (%r14,%rsi,8), %xmm0
    vfmadd231pd %xmm1, %xmm2, %xmm0
    vmovupd %xmm0, (%r14,%rsi,8)
    addq    $2, %rsi
    subq    $2, %rax

.L2_scalar1:
    testq   %rax, %rax
    jz      .L2_next

    vmovsd  (%rcx,%rsi,8), %xmm1
    vmovsd  (%r14,%rsi,8), %xmm0
    vfmadd231sd %xmm1, %xmm2, %xmm0
    vmovsd  %xmm0, (%r14,%rsi,8)

.L2_next:
    incq    %r8
    jmp     .L2_outer
.L2_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size atax, .-atax
