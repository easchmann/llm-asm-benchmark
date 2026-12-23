.text
.p2align 4
.globl blend_product
.type blend_product, @function

# void blend_product(double *P, const double *U, double s,
#                    const double *V, long rows, double t,
#                    long cols, long inner)
#
# Integer arguments:
#   rdi = P, rsi = U, rdx = V, rcx = rows, r8 = cols, r9 = inner
# Floating-point arguments:
#   xmm0 = s, xmm1 = t

blend_product:
    pushq   %r12
    pushq   %r13

    # Byte strides between successive columns of U/P and V.
    movq    %rcx, %r12
    salq    $3, %r12                # rows * sizeof(double)
    movq    %r9, %r13
    salq    $3, %r13                # inner * sizeof(double)

    # Vector copies of s and t. The scalar originals remain in xmm0/xmm1.
    vbroadcastsd %xmm0, %ymm2
    vbroadcastsd %xmm1, %ymm3

.Lcolumn_loop:
    xorl    %eax, %eax              # i = 0

    # Process four rows at a time. Each vector holds four partial DOT products.
.Lrow4_test:
    leaq    4(%rax), %r10
    cmpq    %rcx, %r10
    jg      .Lscalar_test

    leaq    (%rsi,%rax,8), %r11     # &U[i + 0*rows]

    # Initialize the accumulator with k = 0 (inner is at least one).
    vbroadcastsd (%rdx), %ymm5
    vmulpd  (%r11), %ymm5, %ymm4

    movl    $1, %r10d               # k = 1
    addq    %r12, %r11              # advance to the next U column

.Lrow4_inner_loop:
    cmpq    %r9, %r10
    jge     .Lrow4_finish

    vbroadcastsd (%rdx,%r10,8), %ymm5
    vmulpd  (%r11), %ymm5, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    addq    %r12, %r11
    incq    %r10
    jmp     .Lrow4_inner_loop

.Lrow4_finish:
    # P[i:i+4] = s * accumulator + t * P[i:i+4]
    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  (%rdi,%rax,8), %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%rax,8)

    addq    $4, %rax
    jmp     .Lrow4_test

    # Handle the remaining zero to three rows scalarly.
.Lscalar_test:
    cmpq    %rcx, %rax
    jge     .Lcolumn_done

    leaq    (%rsi,%rax,8), %r11     # &U[i + 0*rows]

    vmovsd  (%r11), %xmm4
    vmulsd  (%rdx), %xmm4, %xmm4    # U(i,0) * V(0,j)

    movl    $1, %r10d
    addq    %r12, %r11

.Lscalar_inner_loop:
    cmpq    %r9, %r10
    jge     .Lscalar_finish

    vmovsd  (%r11), %xmm5
    vmulsd  (%rdx,%r10,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    addq    %r12, %r11
    incq    %r10
    jmp     .Lscalar_inner_loop

.Lscalar_finish:
    vmulsd  %xmm0, %xmm4, %xmm4
    vmulsd  (%rdi,%rax,8), %xmm1, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi,%rax,8)

    incq    %rax
    jmp     .Lscalar_test

.Lcolumn_done:
    addq    %r12, %rdi              # next P column
    addq    %r13, %rdx              # next V column
    decq    %r8
    jnz     .Lcolumn_loop

    vzeroupper
    popq    %r13
    popq    %r12
    ret

.size blend_product, .-blend_product
.section .note.GNU-stack,"",@progbits
