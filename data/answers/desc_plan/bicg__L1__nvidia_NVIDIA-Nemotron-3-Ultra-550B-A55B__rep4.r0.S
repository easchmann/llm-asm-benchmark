/* 
 * bicg implementation for x86-64 using AVX2
 * Computes:
 *   s[j] = 0 for all j
 *   for i = 0..n-1:
 *       q[i] = sum_j A[i][j] * p[j]
 *       for j = 0..m-1:
 *           s[j] += r[i] * A[i][j]
 */

.text
.globl bicg
.type bicg, @function
bicg:
    /* Load 7th argument (r) before pushing callee-saved registers */
    movq    8(%rsp), %r10          # r = 7th argument

    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments in callee-saved registers */
    movq    %rdi, %rbx             # m
    movq    %rsi, %rbp             # n
    movq    %rdx, %r12             # A
    movq    %rcx, %r13             # s
    movq    %r8,  %r14             # q
    movq    %r9,  %r15             # p
    /* r already in %r10 */

    /* Compute row stride in bytes: m * 8 */
    leaq    (,%rbx,8), %r11        # %r11 = m * 8

    /* Zero vector s (length m) */
    vxorpd  %ymm0, %ymm0, %ymm0    # zero vector
    xorq    %rax, %rax             # element index
    movq    %rbx, %rcx
    shrq    $2, %rcx               # vector count = m / 4
    testq   %rcx, %rcx
    jz      .Lzero_s_rem
.Lzero_s_vec:
    vmovupd %ymm0, (%r13,%rax,8)   # store 4 zeros
    addq    $4, %rax
    decq    %rcx
    jnz     .Lzero_s_vec
.Lzero_s_rem:
    movq    %rbx, %rcx
    andq    $3, %rcx               # remainder = m % 4
    testq   %rcx, %rcx
    jz      .Lzero_s_done
    vxorpd  %xmm0, %xmm0, %xmm0    # scalar zero
.Lzero_s_scalar:
    vmovsd  %xmm0, (%r13,%rax,8)
    addq    $1, %rax
    decq    %rcx
    jnz     .Lzero_s_scalar
.Lzero_s_done:

    /* Outer loop initialization */
    movq    %r12, %rdi             # current row pointer = A
    movq    %r14, %r8              # current q pointer = q base
    movq    %r10, %r9              # current r pointer = r base
    movq    %rbp, %rcx             # loop counter = n

.Louter_loop:
    /* ---- Compute q[i] = dot(row_i, p) ---- */
    vxorpd  %ymm1, %ymm1, %ymm1    # vector accumulator
    vxorpd  %xmm2, %xmm2, %xmm2    # scalar remainder accumulator
    xorq    %rax, %rax             # element index
    movq    %rbx, %rdx
    shrq    $2, %rdx               # vector count = m / 4
    testq   %rdx, %rdx
    jz      .Ldot_rem
.Ldot_vec_loop:
    vmovupd (%rdi,%rax,8), %ymm3   # load 4 elements of A row
    vmovupd (%r15,%rax,8), %ymm4   # load 4 elements of p
    vmulpd  %ymm4, %ymm3, %ymm3    # multiply
    vaddpd  %ymm3, %ymm1, %ymm1    # accumulate
    addq    $4, %rax
    decq    %rdx
    jnz     .Ldot_vec_loop
.Ldot_rem:
    movq    %rbx, %rdx
    andq    $3, %rdx               # remainder = m % 4
    testq   %rdx, %rdx
    jz      .Ldot_hsum
.Ldot_scalar_loop:
    vmovsd  (%rdi,%rax,8), %xmm3   # load A[i][j]
    vmulsd  (%r15,%rax,8), %xmm3, %xmm3  # multiply by p[j]
    vaddsd  %xmm3, %xmm2, %xmm2    # accumulate scalar remainder
    addq    $1, %rax
    decq    %rdx
    jnz     .Ldot_scalar_loop
.Ldot_hsum:
    /* Horizontal sum of ymm1 (4 partial sums) */
    vextractf128 $1, %ymm1, %xmm3  # high 128 bits
    vaddpd  %xmm3, %xmm1, %xmm1    # add high to low -> [sum0+sum2, sum1+sum3]
    vhaddpd %xmm1, %xmm1, %xmm1    # horizontal add -> [total_vec, total_vec]
    vaddsd  %xmm2, %xmm1, %xmm1    # add scalar remainder
    vmovsd  %xmm1, (%r8)           # store q[i]

    /* ---- Update s: s[j] += r[i] * A[i][j] ---- */
    vbroadcastsd (%r9), %ymm5      # broadcast r[i] to all lanes
    xorq    %rax, %rax             # element index
    movq    %rbx, %rdx
    shrq    $2, %rdx               # vector count = m / 4
    testq   %rdx, %rdx
    jz      .Ls_rem
.Ls_vec_loop:
    vmovupd (%rdi,%rax,8), %ymm3   # load 4 elements of A row
    vmulpd  %ymm5, %ymm3, %ymm3    # multiply by r[i]
    vmovupd (%r13,%rax,8), %ymm4   # load 4 elements of s
    vaddpd  %ymm3, %ymm4, %ymm4    # accumulate
    vmovupd %ymm4, (%r13,%rax,8)   # store back to s
    addq    $4, %rax
    decq    %rdx
    jnz     .Ls_vec_loop
.Ls_rem:
    movq    %rbx, %rdx
    andq    $3, %rdx               # remainder = m % 4
    testq   %rdx, %rdx
    jz      .Ls_done
.Ls_scalar_loop:
    vmovsd  (%rdi,%rax,8), %xmm3   # load A[i][j]
    vmulsd  %xmm5, %xmm3, %xmm3    # multiply by r[i] (low lane of ymm5)
    vmovsd  (%r13,%rax,8), %xmm4   # load s[j]
    vaddsd  %xmm3, %xmm4, %xmm4    # accumulate
    vmovsd  %xmm4, (%r13,%rax,8)   # store back to s
    addq    $1, %rax
    decq    %rdx
    jnz     .Ls_scalar_loop
.Ls_done:

    /* Advance pointers for next row */
    addq    %r11, %rdi             # next row (A + m*8)
    addq    $8, %r8                # next q element
    addq    $8, %r9                # next r element
    decq    %rcx
    jnz     .Louter_loop

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size bicg, .-bicg
