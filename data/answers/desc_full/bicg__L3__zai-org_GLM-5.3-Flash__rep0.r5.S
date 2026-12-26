# bicg: s = A^T * r,  q = A * p
# A is n x m row-major (element (i,j) at A[i*m + j]).
# s, p: m elements; q, r: n elements. s and q are outputs.
#
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# System V x86-64:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
#   r (7th arg) at [rsp+8] on entry.
#
# This version deliberately uses simple, strictly sequential scalar
# arithmetic (same add order as the naive C reference), with no
# reassociation, so the results are bit-for-bit identical to the
# reference loop. GNU assembler, AT&T syntax, no external calls.

    .text
    .globl bicg
    .type  bicg, @function
    .p2align 4
bicg:
    mov  8(%rsp), %r11          # %r11 = r  (first stack argument)
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %rbx             # %rbx = m
    mov  %rsi, %r12             # %r12 = n
    mov  %rdx, %r13             # %r13 = A (current row pointer)
    mov  %rcx, %r14             # %r14 = s
    mov  %r8,  %r15             # %r15 = q
    mov  %r9,  %r10             # %r10 = p

    # --------------- zero s[0 .. m-1] ---------------
    vxorpd %xmm0, %xmm0, %xmm0  # +0.0
    xor  %eax, %eax             # j = 0
    mov  %rbx, %rcx             # count = m
    test %rcx, %rcx
    jz   .Lzeroed
.Lzero:
    vmovsd %xmm0, (%r14,%rax,8)
    inc  %rax
    dec  %rcx
    jnz  .Lzero
.Lzeroed:

    xor  %esi, %esi             # i = 0 (row index)

.Lrow:
    cmp  %r12, %rsi             # i vs n
    jge  .Ldone                 # done when i >= n

    # -------- q[i] = sum_j A[i*m+j] * p[j]  (sequential) --------
    vxorpd %xmm0, %xmm0, %xmm0  # acc = 0
    xor  %eax, %eax             # j = 0
    mov  %rbx, %rcx             # count = m
    test %rcx, %rcx
    jz   .Lqstore
.Lqloop:
    vmovsd (%r13,%rax,8), %xmm1         # A[i][j]
    vmulsd (%r10,%rax,8), %xmm1, %xmm1  # A[i][j] * p[j]
    vaddsd %xmm1, %xmm0, %xmm0          # acc += product
    inc  %rax
    dec  %rcx
    jnz  .Lqloop
.Lqstore:
    vmovsd %xmm0, (%r15,%rsi,8)         # q[i] = acc

    # -------- s[j] += A[i][j] * r[i]  (row i, sequential) --------
    vmovsd (%r11,%rsi,8), %xmm4         # r[i]  (in xmm4 low lane)
    xor  %eax, %eax             # j = 0
    mov  %rbx, %rcx             # count = m
    test %rcx, %rcx
    jz   .Lrowend
.Lsloop:
    vmovsd (%r13,%rax,8), %xmm1         # A[i][j]
    vmulsd %xmm4, %xmm1, %xmm2          # A[i][j] * r[i]
    vaddsd (%r14,%rax,8), %xmm2, %xmm3  # s[j] + product
    vmovsd %xmm3, (%r14,%rax,8)         # s[j] = result
    inc  %rax
    dec  %rcx
    jnz  .Lsloop
.Lrowend:
    lea  (%r13,%rbx,8), %r13    # advance A to next row (m doubles)
    inc  %rsi
    jmp  .Lrow

.Ldone:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size bicg, .-bicg
