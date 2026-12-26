/* long cholesky(long n, double *A)
 *   %rdi = n, %rsi = A (row-major n x n, lower triangle updated in place)
 *   returns 0 on success, j+1 if column j fails the d > 0 test
 *
 * NOTE: comments must not begin with '#' at the start of a line,
 * because the C preprocessor used for .S files would treat e.g.
 * a line starting with "# if" as a #if preprocessor directive.
 */

    .text
    .globl  cholesky
    .type   cholesky, @function
cholesky:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    xorq    %rbx, %rbx                  # j = 0

.Lcol:
    cmpq    %rdi, %rbx
    jge     .Lsuccess

    movq    %rbx, %rax                  # r12 = &A[j][0] = A + j*n
    imulq   %rdi, %rax
    leaq    (%rsi,%rax,8), %r12

    vmovsd  (%r12,%rbx,8), %xmm0        # d = A[j][j]

    xorq    %rcx, %rcx                  # k = 0
    vxorpd  %ymm1, %ymm1, %ymm1         # vector accumulator
    movq    %rbx, %rdx
    andq    $-4, %rdx                   # bound = j rounded down to multiple of 4
.Lssq_vec:
    cmpq    %rdx, %rcx
    jge     .Lssq_hsum
    vmovupd (%r12,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rcx
    jmp     .Lssq_vec
.Lssq_hsum:
    vextractf128 $1, %ymm1, %xmm2       # fold 256 -> 128
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2       # fold 128 -> scalar
    vaddsd  %xmm2, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0         # d -= vector partial sum
.Lssq_scalar:
    cmpq    %rbx, %rcx
    jge     .Lssq_done
    vmovsd  (%r12,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm0, %xmm0         # d -= A[j][k]^2
    incq    %rcx
    jmp     .Lssq_scalar
.Lssq_done:

    vxorpd  %xmm1, %xmm1, %xmm1         # compare d against 0.0
    vucomisd %xmm1, %xmm0
    jbe     .Lfail                      # !(d > 0), incl. NaN: return j+1

    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rbx,8)        # A[j][j] = sqrt(d)

    leaq    1(%rbx), %r13               # i = j+1
.Lrow:
    cmpq    %rdi, %r13
    jge     .Lnext_col

    movq    %r13, %rax                  # r14 = &A[i][0] = A + i*n
    imulq   %rdi, %rax
    leaq    (%rsi,%rax,8), %r14

    xorq    %rcx, %rcx                  # k = 0
    vxorpd  %ymm1, %ymm1, %ymm1         # vector accumulator
    movq    %rbx, %rdx
    andq    $-4, %rdx                   # bound = j rounded down to multiple of 4
.Ldot_vec:
    cmpq    %rdx, %rcx
    jge     .Ldot_hsum
    vmovupd (%r14,%rcx,8), %ymm2
    vmovupd (%r12,%rcx,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rcx
    jmp     .Ldot_vec
.Ldot_hsum:
    vextractf128 $1, %ymm1, %xmm2       # fold 256 -> 128
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2       # fold 128 -> scalar
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%r14,%rbx,8), %xmm3        # t = A[i][j]
    vsubsd  %xmm1, %xmm3, %xmm3         # t -= vector partial sum
.Ldot_scalar:
    cmpq    %rbx, %rcx
    jge     .Ldot_div
    vmovsd  (%r14,%rcx,8), %xmm2
    vmulsd  (%r12,%rcx,8), %xmm2, %xmm2
    vsubsd  %xmm2, %xmm3, %xmm3         # t -= A[i][k]*A[j][k]
    incq    %rcx
    jmp     .Ldot_scalar
.Ldot_div:
    vdivsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14,%rbx,8)        # A[i][j] = t / A[j][j]

    incq    %r13
    jmp     .Lrow

.Lnext_col:
    incq    %rbx
    jmp     .Lcol

.Lfail:
    leaq    1(%rbx), %rax               # return j+1
    jmp     .Lout
.Lsuccess:
    xorq    %rax, %rax                  # return 0
.Lout:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   cholesky, .-cholesky

    .section .note.GNU-stack,"",@progbits
