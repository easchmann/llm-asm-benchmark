# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V ABI argument registers:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8 = val, r9 = x, 8(%rsp) at entry = y (7th argument, on the stack)
#
# Algorithm (CSR): for each row i,
#   acc = 0.0
#   for k = rowptr[i] .. rowptr[i+1]-1:  acc += val[k] * x[col[k]]
#   y[i] = acc   (rows may be empty -> y[i] = 0.0)

    .text
    .p2align 4
    .globl  spmv
    .type   spmv, @function

spmv:
    push    %rbp
    mov     %rsp, %rbp               # frame: return addr at 8(%rbp), stack args at 16(%rbp)
    push    %rbx
    push    %r12
    push    %r13

    mov     %rdi, %r12               # r12 = nrows (row limit)
    mov     16(%rbp), %rbx           # rbx = y
    xor     %r10d, %r10d             # r10 = i (current row index)

.Lrow_loop:
    mov     (%rdx, %r10, 8), %rax    # rax = rowptr[i]      (start index of row i)
    mov     8(%rdx, %r10, 8), %r11   # r11 = rowptr[i+1]    (end index of row i)
    xorps   %xmm0, %xmm0             # acc = 0.0
    cmp     %r11, %rax
    jae     .Lstore                  # empty row (start >= end): y[i] = 0.0

.Lk_loop:
    mov     (%rcx, %rax, 8), %r13    # r13 = col[k]          (column index as 64-bit long)
    movsd   (%r9, %r13, 8), %xmm1    # xmm1 = x[col[k]]
    mulsd   (%r8, %rax, 8), %xmm1    # xmm1 = val[k] * x[col[k]]
    addsd   %xmm1, %xmm0             # acc += xmm1
    inc     %rax                     # k++
    cmp     %r11, %rax
    jb      .Lk_loop                 # while k < rowptr[i+1]

.Lstore:
    movsd   %xmm0, (%rbx, %r10, 8)   # y[i] = acc
    inc     %r10                     # i++
    cmp     %r12, %r10
    jb      .Lrow_loop               # while i < nrows

    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
