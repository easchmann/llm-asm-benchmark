# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V AMD64: m=%rdi, n=%rsi, A=%rdx, x=%rcx, y=%r8, tmp=%r9
#
# Pass 1: tmp[i] = sum_j A[i*n+j] * x[j]
# Pass 2: y[j]   = sum_i A[i*n+j] * tmp[i]
#
# Uses SSE2 (2-wide packed doubles with a scalar tail). No FMA, no AVX-512,
# no external calls. Callee-saved registers are preserved.

    .text
    .globl atax
    .type atax, @function

atax:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12                 # r12 = m
    movq %rsi, %r13                 # r13 = n
    movq %rdx, %rbx                 # rbx = A base
    movq %rcx, %r15                 # r15 = x
    movq %rdx, %r14                 # r14 = current row pointer
    xorq %r10, %r10                 # r10 = i = 0

# ---------------- Pass 1: tmp[i] = row_i . x ----------------
.Lrow1:
    cmpq %r12, %r10
    jge .Lstep2

    xorpd %xmm0, %xmm0              # packed accumulator (2 lanes)
    xorpd %xmm2, %xmm2              # scalar accumulator for tail
    xorq %r11, %r11                 # r11 = j = 0
    movq %r13, %rax
    andq $-2, %rax                  # rax = n rounded down to even

.Lrow1_vec:
    cmpq %rax, %r11
    jge .Lrow1_tail
    movupd (%r14,%r11,8), %xmm1
    movupd (%r15,%r11,8), %xmm3
    mulpd  %xmm3, %xmm1
    addpd  %xmm1, %xmm0
    addq   $2, %r11
    jmp    .Lrow1_vec

.Lrow1_tail:
    cmpq %r13, %r11
    jge  .Lrow1_reduce
    movsd (%r14,%r11,8), %xmm1
    mulsd (%r15,%r11,8), %xmm1
    addsd %xmm1, %xmm2

.Lrow1_reduce:
    movapd   %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1           # high lane -> low lane
    addsd    %xmm1, %xmm0
    addsd    %xmm2, %xmm0
    movsd    %xmm0, (%r9,%r10,8)    # tmp[i] = result

    leaq (%r14,%r13,8), %r14        # advance to next row
    incq %r10
    jmp  .Lrow1

# ---------------- Pass 2: y = A^T * tmp ----------------
.Lstep2:
    # Zero y[0..n-1]
    xorpd %xmm0, %xmm0
    xorq %r11, %r11
.Lzero:
    cmpq %r13, %r11
    jge  .Lzero_done
    movsd %xmm0, (%r8,%r11,8)
    incq %r11
    jmp  .Lzero
.Lzero_done:

    xorq %r10, %r10                 # i = 0
    movq %rbx, %r14                 # row pointer = A base

.Lrow2:
    cmpq %r12, %r10
    jge  .Ldone

    movsd (%r9,%r10,8), %xmm4       # t = tmp[i]
    unpcklpd %xmm4, %xmm4           # broadcast t to both lanes

    xorq %r11, %r11                 # j = 0
    movq %r13, %rax
    andq $-2, %rax

.Lcol:
    cmpq %rax, %r11
    jge  .Lcol_tail
    movupd (%r14,%r11,8), %xmm1     # A[i][j..j+1]
    mulpd  %xmm4, %xmm1             # * t
    movupd (%r8,%r11,8), %xmm2      # y[j..j+1]
    addpd  %xmm1, %xmm2
    movupd %xmm2, (%r8,%r11,8)
    addq   $2, %r11
    jmp    .Lcol

.Lcol_tail:
    cmpq %r13, %r11
    jge  .Lrow2_next
    movsd (%r14,%r11,8), %xmm1
    mulsd %xmm4, %xmm1
    addsd (%r8,%r11,8), %xmm1
    movsd %xmm1, (%r8,%r11,8)

.Lrow2_next:
    leaq (%r14,%r13,8), %r14        # next row
    incq %r10
    jmp  .Lrow2

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
