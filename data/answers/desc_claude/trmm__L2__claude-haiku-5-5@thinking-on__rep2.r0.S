    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes B = alpha * A^T * B, with A m x m unit lower triangular
# (strictly-lower part used, diagonal = 1) and B m x n, both row-major.
#
# Row i of the result:  B[i][:] = alpha * (B[i][:] + sum_{k>i} A[k][i] * B[k][:])
# Processing i in increasing order keeps B[k][:] (k > i) unmodified
# until it is needed, so the update is done in place.
#
# Register use:
#   rdi = m          rsi = n
#   xmm0 = alpha     rdx = A        rcx = B (initially)
#   r8  = i          r9  = &B[i][0]
#   r10 = n*8 (B row stride in bytes)
#   r12 = m*8 (A row stride in bytes)
#   r11 = &A[k][i] for current k
#   r13 = k          r15 = &B[k][0]
#   rbx = j (inner index)
#   rbp = n-4 (vector loop bound)
#   ymm14 = broadcast(alpha)
#   ymm2  = broadcast(a), where a = alpha*A[k][i]

trmm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r15

    leaq (,%rdi,8), %r12          # r12 = m*8
    leaq (,%rsi,8), %r10          # r10 = n*8
    leaq -4(%rsi), %rbp           # rbp = n-4
    vbroadcastsd %xmm0, %ymm14    # ymm14 = alpha (all lanes)
    xorl %r8d, %r8d               # i = 0
    movq %rcx, %r9                # rowi = B

.Louter:
    cmpq %rdi, %r8
    jge .Ldone

    # ---- scale row i by alpha ----
    xorl %ebx, %ebx
.Lscale_vec:
    cmpq %rbp, %rbx
    jg .Lscale_tail
    vmovupd (%r9,%rbx,8), %ymm1
    vmulpd %ymm14, %ymm1, %ymm1
    vmovupd %ymm1, (%r9,%rbx,8)
    addq $4, %rbx
    jmp .Lscale_vec
.Lscale_tail:
    cmpq %rsi, %rbx
    jge .Lscale_done
    vmovsd (%r9,%rbx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r9,%rbx,8)
    incq %rbx
    jmp .Lscale_tail
.Lscale_done:

    # ---- setup for k loop: k = i+1 ----
    leaq 1(%r8), %r13             # k = i+1
    movq %r9, %r15
    addq %r10, %r15               # r15 = &B[k][0]
    movq %r13, %rax
    imulq %rdi, %rax              # rax = k*m
    addq %r8, %rax                # rax = k*m + i
    leaq (%rdx,%rax,8), %r11      # r11 = &A[k][i]

.Lkloop:
    cmpq %rdi, %r13
    jge .Lkdone

    # a = alpha * A[k][i]
    vmovsd (%r11), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vbroadcastsd %xmm1, %ymm2

    # rowi[j] += a * rowk[j]
    xorl %ebx, %ebx
.Lacc_vec:
    cmpq %rbp, %rbx
    jg .Lacc_tail
    vmovupd (%r15,%rbx,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd (%r9,%rbx,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r9,%rbx,8)
    addq $4, %rbx
    jmp .Lacc_vec
.Lacc_tail:
    cmpq %rsi, %rbx
    jge .Lacc_done
    vmovsd (%r15,%rbx,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd (%r9,%rbx,8), %xmm3, %xmm3
    vmovsd %xmm3, (%r9,%rbx,8)
    incq %rbx
    jmp .Lacc_tail
.Lacc_done:

    incq %r13
    addq %r12, %r11               # next row of A (k+1, i)
    addq %r10, %r15               # next row of B (k+1)
    jmp .Lkloop
.Lkdone:

    incq %r8
    addq %r10, %r9                # next row of B
    jmp .Louter

.Ldone:
    vzeroupper
    popq %r15
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
