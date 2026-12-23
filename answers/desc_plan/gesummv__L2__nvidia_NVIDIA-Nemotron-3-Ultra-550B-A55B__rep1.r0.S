.section .text
.global gesummv
.type gesummv, @function
gesummv:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments in callee-saved registers */
    movq    %rdi, %rbx          # n
    movq    %rdx, %rbp          # B base
    movq    %rsi, %r12          # A base
    movq    %r8,  %r13          # x base
    movq    %rcx, %r14          # tmp base
    movq    %r9,  %r15          # y base
    vmovapd %xmm0, %xmm4        # alpha
    vmovapd %xmm1, %xmm5        # beta

    /* Precompute constants */
    leaq    (,%rbx,8), %r10     # stride = n * 8 (bytes per row)
    movq    %rbx, %r8
    shrq    $2, %r8             # n_vec = n / 4
    movq    %rbx, %r9
    andq    $3, %r9             # remainder = n % 4
    movq    %r8, %r11
    shlq    $5, %r11            # vec_limit = n_vec * 32

    /* ==================== First loop: tmp = A * x ==================== */
    movq    %rbx, %rcx          # outer loop counter = n
    movq    %r12, %rsi          # current row of A
    movq    %r14, %rdi          # current tmp element

.Louter_A:
    vxorpd  %ymm0, %ymm0, %ymm0 # zero accumulator (4 doubles)
    xorq    %rax, %rax          # byte offset within row
    testq   %r8, %r8
    jz      .Lremainder_A

.Lvec_loop_A:
    vmovupd (%rsi,%rax), %ymm1  # load 4 doubles from A
    vmovupd (%r13,%rax), %ymm2  # load 4 doubles from x
    vmulpd  %ymm2, %ymm1, %ymm1 # multiply
    vaddpd  %ymm1, %ymm0, %ymm0 # accumulate
    addq    $32, %rax
    cmpq    %r11, %rax
    jne     .Lvec_loop_A

.Lremainder_A:
    testq   %r9, %r9
    jz      .Lhsum_A
    vxorpd  %xmm3, %xmm3, %xmm3 # scalar remainder accumulator

    /* element 0 */
    vmovsd  (%rsi,%rax), %xmm1
    vmovsd  (%r13,%rax), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    addq    $8, %rax
    cmpq    $1, %r9
    je      .Lhsum_A

    /* element 1 */
    vmovsd  (%rsi,%rax), %xmm1
    vmovsd  (%r13,%rax), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    addq    $8, %rax
    cmpq    $2, %r9
    je      .Lhsum_A

    /* element 2 */
    vmovsd  (%rsi,%rax), %xmm1
    vmovsd  (%r13,%rax), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3

.Lhsum_A:
    /* Horizontal sum of YMM0 -> XMM0 (low 64 bits) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    testq   %r9, %r9
    jz      .Lstore_A
    vaddsd  %xmm3, %xmm0, %xmm0  # add remainder sum

.Lstore_A:
    vmovsd  %xmm0, (%rdi)        # store tmp[i]

    addq    %r10, %rsi           # next row of A
    addq    $8, %rdi             # next tmp element
    decq    %rcx
    jnz     .Louter_A

    /* ==================== Second loop: y = alpha*tmp + beta*(B*x) ==================== */
    movq    %rbx, %rcx          # outer loop counter = n
    movq    %rbp, %rsi          # current row of B
    movq    %r14, %rdi          # current tmp element
    movq    %r15, %rdx          # current y element

.Louter_B:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    testq   %r8, %r8
    jz      .Lremainder_B

.Lvec_loop_B:
    vmovupd (%rsi,%rax), %ymm1
    vmovupd (%r13,%rax), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rax
    cmpq    %r11, %rax
    jne     .Lvec_loop_B

.Lremainder_B:
    testq   %r9, %r9
    jz      .Lhsum_B
    vxorpd  %xmm3, %xmm3, %xmm3

    /* element 0 */
    vmovsd  (%rsi,%rax), %xmm1
    vmovsd  (%r13,%rax), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    addq    $8, %rax
    cmpq    $1, %r9
    je      .Lhsum_B

    /* element 1 */
    vmovsd  (%rsi,%rax), %xmm1
    vmovsd  (%r13,%rax), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    addq    $8, %rax
    cmpq    $2, %r9
    je      .Lhsum_B

    /* element 2 */
    vmovsd  (%rsi,%rax), %xmm1
    vmovsd  (%r13,%rax), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3

.Lhsum_B:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    testq   %r9, %r9
    jz      .Lcombine_B
    vaddsd  %xmm3, %xmm0, %xmm0

.Lcombine_B:
    vmulsd  %xmm5, %xmm0, %xmm0       # dot * beta
    vmovsd  (%rdi), %xmm1             # load tmp[i]
    vmulsd  %xmm4, %xmm1, %xmm1       # tmp[i] * alpha
    vaddsd  %xmm1, %xmm0, %xmm0       # alpha*tmp + beta*dot
    vmovsd  %xmm0, (%rdx)             # store y[i]

    addq    %r10, %rsi           # next row of B
    addq    $8, %rdi             # next tmp
    addq    $8, %rdx             # next y
    decq    %rcx
    jnz     .Louter_B

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
