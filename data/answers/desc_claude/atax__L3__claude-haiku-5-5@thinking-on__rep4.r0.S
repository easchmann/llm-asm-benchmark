/* void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 * Phase 1: tmp[i] = sum_j A[i*n + j] * x[j]          (tmp = A * x)
 * Phase 2: y[j]   = sum_i A[i*n + j] * tmp[i]        (y = A^T * tmp)
 *
 * Inner loops use SSE2 packed double operations with a scalar tail.
 * Arguments: rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp.
 */

    .text
    .globl atax
    .type  atax, @function

atax:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12          # r12 = m
    mov %rsi, %rbx          # rbx = n
    mov %rdx, %r13          # r13 = A (base)
    mov %rcx, %r14          # r14 = x
    mov %r8,  %r15          # r15 = y
                            # r9  = tmp

    /* ---------- Phase 1: tmp = A * x ---------- */
    xor %r10d, %r10d        # i = 0
    mov %r13, %r11          # r11 = pointer to row i of A
.Lp1_i:
    cmp %r12, %r10
    jge .Lp1_done

    pxor %xmm0, %xmm0       # packed accumulator
    xor %eax, %eax          # j = 0
    lea -1(%rbx), %rsi      # rsi = n - 1  (vector loop while j < n-1, i.e. j+2 <= n)
.Lp1_vec:
    cmp %rsi, %rax
    jge .Lp1_vec_done
    movupd (%r11,%rax,8), %xmm2
    movupd (%r14,%rax,8), %xmm3
    mulpd  %xmm3, %xmm2
    addpd  %xmm2, %xmm0
    add    $2, %rax
    jmp    .Lp1_vec
.Lp1_vec_done:
    movapd  %xmm0, %xmm2
    unpckhpd %xmm2, %xmm2   # xmm2 low = high lane of xmm0
    addsd   %xmm2, %xmm0    # xmm0 low = sum of both lanes
.Lp1_tail:
    cmp %rbx, %rax
    jge .Lp1_store
    movsd (%r11,%rax,8), %xmm2
    mulsd (%r14,%rax,8), %xmm2
    addsd %xmm2, %xmm0
    inc   %rax
    jmp   .Lp1_tail
.Lp1_store:
    movsd %xmm0, (%r9,%r10,8)   # tmp[i] = result
    lea   (%r11,%rbx,8), %r11   # next row
    inc   %r10
    jmp   .Lp1_i
.Lp1_done:

    /* ---------- Zero y ---------- */
    pxor %xmm0, %xmm0
    xor  %eax, %eax
    lea  -1(%rbx), %rsi
.Lz_vec:
    cmp  %rsi, %rax
    jge  .Lz_tail
    movupd %xmm0, (%r15,%rax,8)
    add    $2, %rax
    jmp    .Lz_vec
.Lz_tail:
    cmp  %rbx, %rax
    jge  .Lp2_start
    movsd %xmm0, (%r15,%rax,8)
    inc   %rax
    jmp   .Lz_tail

    /* ---------- Phase 2: y += A^T * tmp ---------- */
.Lp2_start:
    xor %r10d, %r10d        # i = 0
    mov %r13, %r11          # r11 = pointer to row i of A
.Lp2_i:
    cmp %r12, %r10
    jge .Ldone

    movsd   (%r9,%r10,8), %xmm0   # t = tmp[i]
    unpcklpd %xmm0, %xmm0         # broadcast t to both lanes

    xor %eax, %eax
    lea -1(%rbx), %rsi
.Lp2_vec:
    cmp  %rsi, %rax
    jge  .Lp2_tail
    movupd (%r11,%rax,8), %xmm1   # A[i][j..j+1]
    mulpd  %xmm0, %xmm1           # * t
    movupd (%r15,%rax,8), %xmm2   # y[j..j+1]
    addpd  %xmm1, %xmm2
    movupd %xmm2, (%r15,%rax,8)
    add    $2, %rax
    jmp    .Lp2_vec
.Lp2_tail:
    cmp  %rbx, %rax
    jge  .Lp2_next
    movsd (%r11,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r15,%rax,8), %xmm1
    movsd %xmm1, (%r15,%rax,8)
    inc   %rax
    jmp   .Lp2_tail
.Lp2_next:
    lea  (%r11,%rbx,8), %r11
    inc  %r10
    jmp  .Lp2_i

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
