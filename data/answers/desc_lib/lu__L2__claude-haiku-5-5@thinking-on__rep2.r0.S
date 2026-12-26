# long lu(long n, double *A, long *ipiv)
# rdi = n, rsi = A (row-major n x n), rdx = ipiv
# Right-looking LU with partial pivoting, row-major storage.
#
# Register map (callee-saved ones are pushed/popped):
#   r12 = n
#   r13 = A base
#   r14 = ipiv
#   r15 = row stride in bytes (n*8)
#   rbp = info (0 or first zero-pivot column + 1)
#   rbx = k
#   r9  = k*8 (byte offset of column k)
#   r10 = pointer to row k
#   r11 = pointer to current row i
#   rcx = i
#   r8  = pivot row index p
#   rsi = byte offset of column j (inside updates) / swap counter
#   xmm1 = |pivot|, later the signed pivot value
#   xmm2 = multiplier l (broadcast in both lanes)

    .text
    .globl lu
    .type lu, @function
lu:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12              # n
    mov %rsi, %r13              # A
    mov %rdx, %r14              # ipiv
    mov %r12, %r15
    shl $3, %r15                # stride = n*8
    xor %ebp, %ebp              # info = 0
    xor %ebx, %ebx              # k = 0

.Lk_loop:
    cmp %r12, %rbx
    jge .Ldone

    mov %rbx, %r9
    shl $3, %r9                 # r9 = k*8
    mov %rbx, %rax
    imul %r15, %rax             # rax = k*stride
    lea (%r13,%rax), %r10       # r10 = row k
    mov %r10, %r11              # r11 = current row pointer

    # |A[k][k]| -> xmm1
    movsd (%r10,%r9), %xmm1
    movq %xmm1, %rax
    shl $1, %rax
    shr $1, %rax                # clear sign bit
    movq %rax, %xmm1

    mov %rbx, %r8               # p = k
    lea 1(%rbx), %rcx           # i = k+1

.Lsearch:
    cmp %r12, %rcx
    jge .Lsearch_done
    add %r15, %r11              # move to row i
    movsd (%r11,%r9), %xmm0
    movq %xmm0, %rax
    shl $1, %rax
    shr $1, %rax
    movq %rax, %xmm0            # xmm0 = |A[i][k]|
    ucomisd %xmm1, %xmm0        # compare xmm0 with xmm1
    jbe .Lsnext                 # keep first maximum (strictly greater only)
    movapd %xmm0, %xmm1
    mov %rcx, %r8
.Lsnext:
    inc %rcx
    jmp .Lsearch
.Lsearch_done:

    mov %r8, (%r14,%rbx,8)      # ipiv[k] = p

    # swap entire rows k and p if p != k
    cmp %rbx, %r8
    je .Lno_swap
    mov %r8, %rax
    imul %r15, %rax
    lea (%r13,%rax), %rdi       # row p
    xor %esi, %esi
.Lswap_loop:
    cmp %r15, %rsi
    jge .Lno_swap
    movsd (%r10,%rsi), %xmm2
    movsd (%rdi,%rsi), %xmm3
    movsd %xmm3, (%r10,%rsi)
    movsd %xmm2, (%rdi,%rsi)
    add $8, %rsi
    jmp .Lswap_loop
.Lno_swap:

    # zero pivot: no division, no update; record first occurrence
    movq %xmm1, %rax
    test %rax, %rax
    jnz .Lnonzero
    test %rbp, %rbp
    jnz .Lnext_k
    lea 1(%rbx), %rbp
    jmp .Lnext_k

.Lnonzero:
    movsd (%r10,%r9), %xmm1     # signed pivot A[k][k]
    lea 1(%rbx), %rcx           # i = k+1
    mov %r10, %r11
    add %r15, %r11              # row k+1

.Lrow:
    cmp %r12, %rcx
    jge .Lnext_k
    movsd (%r11,%r9), %xmm2
    divsd %xmm1, %xmm2          # l = A[i][k] / pivot
    movsd %xmm2, (%r11,%r9)
    unpcklpd %xmm2, %xmm2       # broadcast l

    lea 8(%r9), %rsi            # j byte offset = (k+1)*8

.Lcol2:
    lea 16(%rsi), %rax
    cmp %r15, %rax
    ja .Ltail
    movupd (%r10,%rsi), %xmm3   # A[k][j], A[k][j+1]
    mulpd %xmm2, %xmm3
    movupd (%r11,%rsi), %xmm4   # A[i][j], A[i][j+1]
    subpd %xmm3, %xmm4
    movupd %xmm4, (%r11,%rsi)
    add $16, %rsi
    jmp .Lcol2

.Ltail:
    cmp %r15, %rsi
    jge .Lrow_next
    movsd (%r10,%rsi), %xmm3
    mulsd %xmm2, %xmm3
    movsd (%r11,%rsi), %xmm4
    subsd %xmm3, %xmm4
    movsd %xmm4, (%r11,%rsi)
    add $8, %rsi
    jmp .Ltail

.Lrow_next:
    add %r15, %r11
    inc %rcx
    jmp .Lrow

.Lnext_k:
    inc %rbx
    jmp .Lk_loop

.Ldone:
    mov %rbp, %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size lu, .-lu

    .section .note.GNU-stack,"",@progbits
