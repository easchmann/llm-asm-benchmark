# x86-64 AT&T syntax, System V ABI
# long lu(long n, double *A, long *ipiv)
#
# Computes an LU factorization with partial pivoting:
#   P A = L U
# A is overwritten with L (strictly lower, unit diagonal implied) and U
# (upper, including diagonal). ipiv[k] holds the row index that row k was
# interchanged with (identity if the pivot at step k was zero).
#
# Register usage (persistent across the whole function):
#   r15 = n
#   r14 = A pointer
#   r13 = ipiv pointer
#   r12 = return value (0 until a zero pivot is found, then k+1)
#   rbx = k (outer loop index)

.section .rodata
.align 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.section .text
.globl lu
.type lu,@function
lu:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r15          # n
    mov %rsi, %r14          # A
    mov %rdx, %r13          # ipiv
    xor %r12, %r12          # ret = 0
    xor %rbx, %rbx          # k = 0

.Louter:
    cmp %r15, %rbx
    jge .Lfinish

    # ---- find pivot row for column k ----
    mov %rbx, %rcx
    imul %r15, %rcx          # rcx = k*n
    add %rbx, %rcx           # rcx = k*n + k
    lea (%r14,%rcx,8), %r8   # r8 = &A[k][k]

    movsd (%r8), %xmm0
    andpd abs_mask(%rip), %xmm0   # xmm0 = |A[k][k]|  (current max)
    mov %rbx, %rax                # pivot_row = k

    mov %rbx, %rcx
    inc %rcx                      # i = k+1
.Lpivot_loop:
    cmp %r15, %rcx
    jge .Lpivot_done
    mov %rcx, %r9
    imul %r15, %r9
    add %rbx, %r9                 # r9 = i*n + k
    lea (%r14,%r9,8), %r10
    movsd (%r10), %xmm1
    andpd abs_mask(%rip), %xmm1   # xmm1 = |A[i][k]|
    comisd %xmm0, %xmm1           # compare candidate vs current max
    jbe .Lpivot_next
    movsd %xmm1, %xmm0
    mov %rcx, %rax
.Lpivot_next:
    inc %rcx
    jmp .Lpivot_loop
.Lpivot_done:

    mov %rax, (%r13,%rbx,8)       # ipiv[k] = pivot_row

    # ---- check whether the pivot element is zero ----
    mov %rax, %r9
    imul %r15, %r9
    add %rbx, %r9                 # r9 = pivot_row*n + k
    lea (%r14,%r9,8), %r10
    movsd (%r10), %xmm1
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jp .Lnonzero                  # NaN -> treat as nonzero (undefined case)
    jne .Lnonzero

    # zero pivot: no interchange, no elimination; just continue
    test %r12, %r12
    jnz .Lnext_k
    lea 1(%rbx), %r12
    jmp .Lnext_k

.Lnonzero:
    cmp %rbx, %rax
    je .Lno_swap

    # swap rows k and pivot_row (full rows, all n columns)
    mov %rbx, %rcx
    imul %r15, %rcx
    lea (%r14,%rcx,8), %r8        # r8 = &A[k][0]

    mov %rax, %r9
    imul %r15, %r9
    lea (%r14,%r9,8), %r9         # r9 = &A[pivot_row][0]

    xor %rdx, %rdx
.Lswap_loop:
    cmp %r15, %rdx
    jge .Lswap_done
    movsd (%r8,%rdx,8), %xmm0
    movsd (%r9,%rdx,8), %xmm1
    movsd %xmm1, (%r8,%rdx,8)
    movsd %xmm0, (%r9,%rdx,8)
    inc %rdx
    jmp .Lswap_loop
.Lswap_done:

.Lno_swap:
    # recompute address of A[k][k] (now holds the pivot value)
    mov %rbx, %rcx
    imul %r15, %rcx
    add %rbx, %rcx
    lea (%r14,%rcx,8), %r8
    movsd (%r8), %xmm7            # pivot value

    mov %rbx, %rcx
    inc %rcx                      # i = k+1
.Lelim_loop:
    cmp %r15, %rcx
    jge .Lnext_k
    mov %rcx, %r9
    imul %r15, %r9
    add %rbx, %r9                 # r9 = i*n + k
    lea (%r14,%r9,8), %r10        # r10 = &A[i][k]
    movsd (%r10), %xmm0
    divsd %xmm7, %xmm0            # xmm0 = L_ik = A[i][k] / pivot
    movsd %xmm0, (%r10)           # store L_ik

    lea 8(%r10), %rsi             # &A[i][k+1]
    lea 8(%r8), %rdi              # &A[k][k+1]
    mov %rbx, %rdx
    inc %rdx                      # j = k+1
.Linner_loop:
    cmp %r15, %rdx
    jge .Lelim_next_i
    movsd (%rdi), %xmm1           # A[k][j]
    mulsd %xmm0, %xmm1            # xmm1 = factor * A[k][j]
    movsd (%rsi), %xmm2           # A[i][j]
    subsd %xmm1, %xmm2            # xmm2 = A[i][j] - factor*A[k][j]
    movsd %xmm2, (%rsi)
    add $8, %rsi
    add $8, %rdi
    inc %rdx
    jmp .Linner_loop
.Lelim_next_i:
    inc %rcx
    jmp .Lelim_loop

.Lnext_k:
    inc %rbx
    jmp .Louter

.Lfinish:
    mov %r12, %rax

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size lu, .-lu
