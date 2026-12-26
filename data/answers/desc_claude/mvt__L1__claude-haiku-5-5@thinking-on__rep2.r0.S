# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# System V AMD64 arguments:
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Part 1 (row-wise dot products, contiguous access to A):
#   x1[i] += sum_j A[i][j] * y_1[j]
# Part 2 (row-wise AXPY, contiguous access to A):
#   for j: t = y_2[j]; for k: x2[k] += A[j][k] * t
#   which gives x2[k] += sum_j A[j][k] * y_2[j]
#
# Uses SSE2 packed double operations with unaligned loads/stores and a scalar tail.
# Callee-saved registers rbx and r12 are preserved.

    .text
    .globl mvt
    .type  mvt, @function

mvt:
    push    %rbx
    push    %r12

    test    %rdi, %rdi
    jle     .Ldone

    mov     %rdi, %r10
    shl     $3, %r10                # r10 = row stride in bytes (n*8)

    mov     %rdi, %rbx
    and     $-2, %rbx               # rbx = n rounded down to even

    # ---------------- Part 1: x1[i] += dot(A[i], y_1) ----------------
    mov     %r9, %r12               # r12 = pointer to row i of A
    xor     %r11, %r11              # r11 = i

.Lrow:
    cmp     %rdi, %r11
    jge     .Lrow_end

    xorpd   %xmm0, %xmm0            # two-lane accumulator
    xor     %rax, %rax              # rax = j

.Ldot_vec:
    cmp     %rbx, %rax
    jge     .Ldot_tail
    movupd  (%r12, %rax, 8), %xmm1  # A[i][j], A[i][j+1]
    movupd  (%rcx, %rax, 8), %xmm2  # y_1[j], y_1[j+1]
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    add     $2, %rax
    jmp     .Ldot_vec

.Ldot_tail:
    cmp     %rdi, %rax
    jge     .Ldot_done
    movsd   (%r12, %rax, 8), %xmm1
    mulsd   (%rcx, %rax, 8), %xmm1
    addsd   %xmm1, %xmm0

.Ldot_done:
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1           # bring high lane down
    addsd   %xmm1, %xmm0            # xmm0[0] = full dot product
    addsd   (%rsi, %r11, 8), %xmm0  # + x1[i]
    movsd   %xmm0, (%rsi, %r11, 8)

    add     %r10, %r12              # next row
    inc     %r11
    jmp     .Lrow

.Lrow_end:

    # ---------------- Part 2: x2[k] += sum_j A[j][k] * y_2[j] ----------------
    mov     %r9, %r12               # r12 = pointer to row j of A
    xor     %r11, %r11              # r11 = j

.Lcol_j:
    cmp     %rdi, %r11
    jge     .Lcol_end

    movsd   (%r8, %r11, 8), %xmm3   # t = y_2[j]
    unpcklpd %xmm3, %xmm3           # broadcast t to both lanes

    xor     %rax, %rax              # rax = k

.Laxpy_vec:
    cmp     %rbx, %rax
    jge     .Laxpy_tail
    movupd  (%r12, %rax, 8), %xmm1  # A[j][k], A[j][k+1]
    mulpd   %xmm3, %xmm1
    movupd  (%rdx, %rax, 8), %xmm2  # x2[k], x2[k+1]
    addpd   %xmm1, %xmm2
    movupd  %xmm2, (%rdx, %rax, 8)
    add     $2, %rax
    jmp     .Laxpy_vec

.Laxpy_tail:
    cmp     %rdi, %rax
    jge     .Laxpy_done
    movsd   (%r12, %rax, 8), %xmm1
    mulsd   %xmm3, %xmm1
    addsd   (%rdx, %rax, 8), %xmm1
    movsd   %xmm1, (%rdx, %rax, 8)

.Laxpy_done:
    add     %r10, %r12              # next row of A
    inc     %r11
    jmp     .Lcol_j

.Lcol_end:

.Ldone:
    pop     %r12
    pop     %rbx
    ret

    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
