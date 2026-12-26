    .text
    .globl tri_left_apply
    .type tri_left_apply, @function
    .p2align 4
tri_left_apply:
    # Arguments:
    #   rdi  = X
    #   rsi  = cols
    #   rdx  = L
    #   xmm0 = factor
    #   rcx  = dim
    #
    # For output row i:
    #   X(i,j) = factor * (X(i,j) +
    #              sum_{k=i+1}^{dim-1} L(k,i) * X(k,j))
    #
    # Rows are produced from top to bottom within each column, so every
    # source row is still unmodified when it is used.

    pushq   %rbx
    movq    %rdi, %r8               # r8 = current X column base

.Lcolumn_loop:
    leaq    8(%rdx), %r9            # L(1,0), the first possible dot input
    movq    %r8, %r10               # current output element X(i,j)
    movq    %rcx, %r11              # rows remaining, including row i

.Lrow_loop:
    leaq    -1(%r11), %rbx          # dot length = dim - i - 1
    movq    %r9, %rax               # dot pointer into L
    leaq    8(%r10), %rdi           # dot pointer into X, starting at row i+1

    testq   %rbx, %rbx
    jz      .Lno_dot

    cmpq    $4, %rbx
    jae     .Llong_dot

    # One to three dot products: use the scalar tail loop directly.
    vxorpd  %xmm1, %xmm1, %xmm1
    jmp     .Lscalar_tail_test

.Llong_dot:
    vxorpd  %ymm1, %ymm1, %ymm1     # vector partial sums
    vxorpd  %ymm2, %ymm2, %ymm2

    cmpq    $8, %rbx
    jb      .Ldot_8_done

    # Eight products per iteration, with two independent accumulators.
.Ldot_8_loop:
    vmovupd (%rax), %ymm3
    vmulpd  (%rdi), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    vmovupd 32(%rax), %ymm3
    vmulpd  32(%rdi), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $64, %rax
    addq    $64, %rdi
    subq    $8, %rbx
    cmpq    $8, %rbx
    jae     .Ldot_8_loop

.Ldot_8_done:
    vaddpd  %ymm2, %ymm1, %ymm1

    cmpq    $4, %rbx
    jb      .Ldot_reduce

    vmovupd (%rax), %ymm3
    vmulpd  (%rdi), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $32, %rax
    addq    $32, %rdi
    subq    $4, %rbx

.Ldot_reduce:
    # Reduce the four lanes of ymm1 to a scalar in xmm1.
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

.Lscalar_tail_test:
    testq   %rbx, %rbx
    jz      .Ldot_add_diagonal

.Lscalar_tail_loop:
    vmovq   (%rax), %xmm2
    vmulsd  (%rdi), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $8, %rax
    addq    $8, %rdi
    decq    %rbx
    jnz     .Lscalar_tail_loop

.Ldot_add_diagonal:
    # The implicit diagonal entry of L is one.
    vaddsd  (%r10), %xmm1, %xmm1
    jmp     .Lscale_store

.Lno_dot:
    # Bottom row: product is simply factor * X(i,j).
    vmovq   (%r10), %xmm1

.Lscale_store:
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10)

    addq    $8, %r10                # next output row
    # Advance from L(i+1,i) to L(i+2,i+1): dim+1 doubles.
    leaq    8(%r9,%rcx,8), %r9
    decq    %r11
    jnz     .Lrow_loop

    leaq    (%r8,%rcx,8), %r8       # next column of X
    decq    %rsi
    jnz     .Lcolumn_loop

    vzeroupper
    popq    %rbx
    ret

    .size tri_left_apply, .-tri_left_apply
    .section .note.GNU-stack,"",@progbits
