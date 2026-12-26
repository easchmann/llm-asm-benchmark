    .text
    .globl  trmm
    .type   trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Computes B := alpha * A^T * B, where A is unit lower triangular.
# Row i of the result is alpha*(B[i][:] + sum_{k=i+1}^{m-1} A[k][i]*B[k][:]).
# Processing rows i = 0 .. m-1 in order is safe in-place because row i of
# the result only reads original rows k > i, which are not yet overwritten.

trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm0, %ymm15      # all lanes of ymm15 = alpha

    movq    %rsi, %r10
    shlq    $3, %r10                # r10 = n*8 (B row stride in bytes)
    movq    %rdi, %r11
    shlq    $3, %r11                # r11 = m*8 (A row stride in bytes)

    xorq    %r8, %r8                # r8  = i = 0
    xorq    %r9, %r9                # r9  = i*n*8 (byte offset of B row i)
    movq    %rdx, %r13              # r13 = &A[0][0]; stepped to &A[i][i]

.Li_loop:
    cmpq    %rdi, %r8
    jge     .Ldone
    leaq    (%rcx,%r9), %r12        # r12 = &B[i][0]
    xorq    %rax, %rax              # rax = j = 0

.Ljvec:                             # vector loop: 4 columns at a time
    leaq    4(%rax), %r14
    cmpq    %rsi, %r14
    jg      .Ljtail                 # fewer than 4 columns remain
    vmovupd (%r12,%rax,8), %ymm0    # acc = B[i][j..j+3]
    movq    %rdi, %r14
    subq    %r8, %r14
    decq    %r14                    # count = m - i - 1
    jz      .Lvec_store
    leaq    (%r13,%r11), %r15       # r15 = &A[i+1][i], steps by m
    leaq    (%r12,%r10), %rbx       # rbx = &B[i+1][0], steps by n
.Lkvec:
    vbroadcastsd (%r15), %ymm1      # A[k][i]
    vmovupd (%rbx,%rax,8), %ymm2    # B[k][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0     # acc += A[k][i] * B[k][j..j+3]
    addq    %r11, %r15
    addq    %r10, %rbx
    decq    %r14
    jnz     .Lkvec
.Lvec_store:
    vmulpd  %ymm15, %ymm0, %ymm0    # acc *= alpha
    vmovupd %ymm0, (%r12,%rax,8)
    addq    $4, %rax
    jmp     .Ljvec

.Ljtail:                            # scalar loop for remaining columns
    cmpq    %rsi, %rax
    jge     .Lnext_i
    vmovsd  (%r12,%rax,8), %xmm0    # acc = B[i][j]
    movq    %rdi, %r14
    subq    %r8, %r14
    decq    %r14                    # count = m - i - 1
    jz      .Lscal_store
    leaq    (%r13,%r11), %r15       # r15 = &A[i+1][i]
    leaq    (%r12,%r10), %rbx       # rbx = &B[i+1][0]
.Lkscal:
    vmovsd  (%rbx,%rax,8), %xmm1    # B[k][j]
    vmulsd  (%r15), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # acc += A[k][i] * B[k][j]
    addq    %r11, %r15
    addq    %r10, %rbx
    decq    %r14
    jnz     .Lkscal
.Lscal_store:
    vmulsd  %xmm15, %xmm0, %xmm0    # acc *= alpha
    vmovsd  %xmm0, (%r12,%rax,8)
    incq    %rax
    jmp     .Ljtail

.Lnext_i:
    incq    %r8                     # i++
    addq    %r10, %r9               # B row offset  += n*8
    addq    %r11, %r13              # A diag pointer += m*8
    addq    $8, %r13                #                 + 8   => &A[i][i]
    jmp     .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
