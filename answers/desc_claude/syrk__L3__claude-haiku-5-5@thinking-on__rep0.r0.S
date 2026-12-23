/* void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * Computes, for 0 <= j <= i < n:
 *     C[i][j] = beta * C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k]
 * Entries with j > i are not touched.
 *
 * SysV AT&T, GNU as. Uses only SSE2 scalar double instructions and makes no calls.
 *
 * Register use:
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *   r12 = n, r11 = m, r13 = C, r14 = A
 *   r8  = i, r9 = j, r10 = k
 *   r15 = &A[i][0], rbx = &A[j][0], rbp = &C[i][0]
 */

    .text
    .globl syrk
    .type  syrk, @function

syrk:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12              # n
    mov %rsi, %r11              # m
    mov %rdx, %r13              # C
    mov %rcx, %r14              # A

    xor %r8, %r8                # i = 0

.Li_loop:
    cmp %r12, %r8               # if i >= n: done
    jge .Ldone

    # r15 = &A[i][0] = A + i*m
    mov %r8, %rax
    imul %r11, %rax
    lea (%r14,%rax,8), %r15

    # rbp = &C[i][0] = C + i*n
    mov %r8, %rax
    imul %r12, %rax
    lea (%r13,%rax,8), %rbp

    xor %r9, %r9                # j = 0

.Lj_loop:
    cmp %r8, %r9                # if j > i: next row
    jg .Lnext_i

    # rbx = &A[j][0] = A + j*m
    mov %r9, %rax
    imul %r11, %rax
    lea (%r14,%rax,8), %rbx

    pxor %xmm2, %xmm2           # dot = 0
    xor %r10, %r10              # k = 0

.Lk_loop:
    cmp %r11, %r10              # if k >= m: done with dot
    jge .Lk_done
    movsd (%r15,%r10,8), %xmm3  # A[i][k]
    mulsd (%rbx,%r10,8), %xmm3  # * A[j][k]
    addsd %xmm3, %xmm2          # dot += product
    inc %r10
    jmp .Lk_loop

.Lk_done:
    mulsd %xmm0, %xmm2          # alpha * dot

    movsd (%rbp,%r9,8), %xmm4   # C[i][j]
    mulsd %xmm1, %xmm4          # beta * C[i][j]
    addsd %xmm2, %xmm4          # + alpha * dot
    movsd %xmm4, (%rbp,%r9,8)

    inc %r9
    jmp .Lj_loop

.Lnext_i:
    inc %r8
    jmp .Li_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
