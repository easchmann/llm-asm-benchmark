/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64 register map on entry:
 *   rdi  = n
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rsi  = A        (n x n, row-major)
 *   rdx  = B        (n x n, row-major)
 *   rcx  = tmp      (n doubles, scratch/output)
 *   r8   = x        (n doubles)
 *   r9   = y        (n doubles, output)
 *
 * For each row i:
 *   tmp[i] = sum_j A[i][j] * x[j]
 *   y[i]   = sum_j B[i][j] * x[j]
 *   y[i]   = alpha * tmp[i] + beta * y[i]
 *
 * The row dot products are computed with 4-wide AVX (256-bit) vectors,
 * reducing each vector accumulator horizontally; remaining elements
 * are handled in a scalar loop.  Only SSE2/AVX instructions are used.
 */
    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    push %rbx
    push %r13
    push %r14
    push %r15
    sub  $8, %rsp                    # keep stack 16-byte aligned

    mov  %rdi, %rbx                  # rows left to process
    mov  %rdi, %r14
    shr  $2, %r14                    # full 4-element vector blocks per row
    mov  %rdi, %r15
    and  $3, %r15                    # leftover (tail) elements per row
    mov  %rdi, %r13
    shl  $3, %r13                    # row stride in bytes = n * 8

    test %rbx, %rbx
    jz   .Ldone

    .p2align 4
.Lrow:
    vpxor %ymm5, %ymm5, %ymm5        # accumulator for dot(A[i,:], x)
    vpxor %ymm6, %ymm6, %ymm6        # accumulator for dot(B[i,:], x)
    xor   %r10, %r10                 # byte offset of current column j

    mov  %r14, %r11                  # number of 4-wide blocks
    test %r11, %r11
    jz   .Lreduce

    .p2align 4
.Lvec:
    vmovupd (%rsi,%r10), %ymm3       # A[i][j .. j+3]
    vmovupd (%rdx,%r10), %ymm4       # B[i][j .. j+3]
    vmovupd (%r8,%r10),  %ymm2       # x[j .. j+3]
    vmulpd %ymm2, %ymm3, %ymm3       # A row chunk * x chunk
    vmulpd %ymm2, %ymm4, %ymm4       # B row chunk * x chunk
    vaddpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm4, %ymm6, %ymm6
    add    $32, %r10
    dec    %r11
    jnz    .Lvec

.Lreduce:
    # horizontal sum of the four lane sums -> scalar in low lane
    vextractf128 $1, %ymm5, %xmm7
    vaddpd  %xmm7, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5      # xmm5 = vector-part dot(A[i,:], x)
    vextractf128 $1, %ymm6, %xmm7
    vaddpd  %xmm7, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6      # xmm6 = vector-part dot(B[i,:], x)

    mov  %r15, %r11                  # tail element count
    test %r11, %r11
    jz   .Lcombine

    .p2align 4
.Ltail:
    vmovsd (%rsi,%r10), %xmm7        # A[i][j]
    vmulsd (%r8,%r10), %xmm7, %xmm7  #   * x[j]
    vaddsd %xmm7, %xmm5, %xmm5
    vmovsd (%rdx,%r10), %xmm7        # B[i][j]
    vmulsd (%r8,%r10), %xmm7, %xmm7  #   * x[j]
    vaddsd %xmm7, %xmm6, %xmm6
    add    $8, %r10
    dec    %r11
    jnz    .Ltail

.Lcombine:
    vmulsd %xmm5, %xmm0, %xmm7       # alpha * (A dot x)
    vmulsd %xmm6, %xmm1, %xmm6       # beta  * (B dot x)
    vaddsd %xmm6, %xmm7, %xmm7       # alpha*t + beta*s
    vmovsd %xmm5, (%rcx)             # tmp[i] = dot(A[i,:], x)
    vmovsd %xmm7, (%r9)              # y[i]   = alpha*tmp[i] + beta*dot(B[i,:], x)

    add  %r13, %rsi                  # advance to next row of A
    add  %r13, %rdx                  # advance to next row of B
    add  $8, %rcx                    # next tmp element
    add  $8, %r9                     # next y element
    dec  %rbx
    jnz  .Lrow

.Ldone:
    vzeroupper
    add  $8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %rbx
    ret

    .size gesummv, .-gesummv
