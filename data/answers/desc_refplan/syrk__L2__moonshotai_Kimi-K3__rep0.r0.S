    .text
    .globl  syrk
    .type   syrk, @function

/* void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * Arguments (System V AMD64):
 *   rdi = n, rsi = m, rdx = C, rcx = A
 *   xmm0 = alpha, xmm1 = beta
 *
 * Register use:
 *   rbx = m & -4          (vector trip count, callee-saved)
 *   rdx = i               (row index, after C is moved to r9)
 *   r9  = &C[i][0]        (advances by 8*n per row)
 *   r8  = &A[i][0]        (advances by 8*m per row)
 *   r10 = &A[j][0]        (reset to A each row, advances by 8*m per j)
 *   r11 = j, rax = k
 *   ymm2 = accumulator, ymm3 = temporary
 *   xmm0 = alpha, xmm1 = beta (never modified)
 */
syrk:
    pushq   %rbx
    movq    %rsi, %rbx
    andq    $-4, %rbx                   # rbx = m rounded down to multiple of 4
    movq    %rdx, %r9                   # r9 = &C[0][0]
    movq    %rcx, %r8                   # r8 = &A[0][0]
    xorq    %rdx, %rdx                  # i = 0 (C pointer no longer needed in rdx)

.Lrow_loop:
    cmpq    %rdi, %rdx
    jge     .Ldone                      # while (i < n)
    movq    %rcx, %r10                  # r10 = &A[0][0]
    xorq    %r11, %r11                  # j = 0

.Lcol_loop:                             # do { ... } while (++j <= i)
    vxorpd  %ymm2, %ymm2, %ymm2         # accumulator = 0
    xorq    %rax, %rax                  # k = 0

.Lk_vec:                                # vector part: k < (m & -4), step 4
    cmpq    %rbx, %rax
    jge     .Lk_vec_end
    vmovupd (%r8,%rax,8), %ymm3         # A[i][k..k+3]
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3 # * A[j][k..k+3] (unaligned load)
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .Lk_vec
.Lk_vec_end:

    vextractf128 $1, %ymm2, %xmm3       # horizontal sum of the 4 lanes
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2         # xmm2[0] = full vector sum

.Lk_scalar:                             # scalar tail: k < m
    cmpq    %rsi, %rax
    jge     .Ldot_end
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .Lk_scalar
.Ldot_end:                              # xmm2[0] = dot(A[i][:], A[j][:])

    vmulsd  %xmm2, %xmm0, %xmm2         # alpha * dot
    vmulsd  (%r9,%r11,8), %xmm1, %xmm3  # beta * C[i][j]
    vaddsd  %xmm3, %xmm2, %xmm2         # alpha*dot + beta*C[i][j]
    vmovsd  %xmm2, (%r9,%r11,8)         # store lower-triangle element

    leaq    (%r10,%rsi,8), %r10         # advance to A row j+1
    incq    %r11
    cmpq    %rdx, %r11
    jle     .Lcol_loop                  # repeat while j <= i

    leaq    (%r9,%rdi,8), %r9           # advance to C row i+1
    leaq    (%r8,%rsi,8), %r8           # advance to A row i+1
    incq    %rdx
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
