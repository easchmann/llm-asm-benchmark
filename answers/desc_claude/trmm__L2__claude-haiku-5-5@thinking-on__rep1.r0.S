/* void trmm(long m, long n, double alpha, const double *A, double *B)
 * B = alpha * A^T * B, A unit lower triangular (strict lower part used).
 *
 * Row i of the result is  alpha * (B[i,:] + sum_{k>i} A[k,i] * B[k,:]).
 * Rows are processed in increasing i, so every row k > i still holds its
 * original value when row i is computed, which makes the update in place.
 *
 * Register use:
 *   r8  = m            r9  = n*8 (B row stride, bytes)
 *   r10 = m*8 (A row stride, bytes)
 *   rbp = n            r11 = n & ~3 (vector limit)
 *   r12 = pointer to row i of B
 *   r13 = i            rbx = k
 *   r14 = pointer to row k of B
 *   r15 = pointer to A[k][i]
 *   rax = j (element index)
 *   ymm1 = broadcast A[k][i]    ymm3 = broadcast alpha
 */

    .text
    .globl trmm
    .type trmm, @function

trmm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    test %rdi, %rdi
    jle .Ldone
    test %rsi, %rsi
    jle .Ldone

    mov %rdi, %r8                  # m
    mov %rsi, %rbp                 # n
    lea (,%rsi,8), %r9             # B row stride in bytes
    lea (,%rdi,8), %r10            # A row stride in bytes
    mov %rsi, %r11
    and $-4, %r11                  # vector limit for j

    vbroadcastsd %xmm0, %ymm3      # alpha broadcast (AVX2 register form)

    xor %r13, %r13                 # i = 0
    mov %rcx, %r12                 # row i of B
.Li:
    cmp %r8, %r13
    jge .Ldone

    # k = i+1, rowk = rowi + stride, aptr = &A[(i+1)*m + i]
    lea 1(%r13), %rbx
    lea (%r12,%r9), %r14
    mov %r13, %r15
    imul %r8, %r15                 # i*m
    add %r8, %r15                  # (i+1)*m
    add %r13, %r15                 # (i+1)*m + i
    lea (%rdx,%r15,8), %r15

.Lk:
    cmp %r8, %rbx
    jge .Lkdone

    vbroadcastsd (%r15), %ymm1     # a = A[k][i]

    xor %rax, %rax
.Lv:                               # rowi[j] += a * rowk[j], 4 at a time
    cmp %r11, %rax
    jge .Lvdone
    vmovupd (%r14,%rax,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd (%r12,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%rax,8)
    add $4, %rax
    jmp .Lv
.Lvdone:
.Ls:                               # scalar tail
    cmp %rbp, %rax
    jge .Lsdone
    vmovsd (%r14,%rax,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (%r12,%rax,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r12,%rax,8)
    inc %rax
    jmp .Ls
.Lsdone:
    inc %rbx
    add %r10, %r15                 # next A[k][i] (next row of A)
    add %r9, %r14                  # next row of B
    jmp .Lk

.Lkdone:
    # rowi *= alpha
    xor %rax, %rax
.Lsv:
    cmp %r11, %rax
    jge .Lsvdone
    vmovupd (%r12,%rax,8), %ymm2
    vmulpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%rax,8)
    add $4, %rax
    jmp .Lsv
.Lsvdone:
.Lss:
    cmp %rbp, %rax
    jge .Lssdone
    vmovsd (%r12,%rax,8), %xmm2
    vmulsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r12,%rax,8)
    inc %rax
    jmp .Lss
.Lssdone:

    add %r9, %r12                  # next row of B
    inc %r13
    jmp .Li

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
