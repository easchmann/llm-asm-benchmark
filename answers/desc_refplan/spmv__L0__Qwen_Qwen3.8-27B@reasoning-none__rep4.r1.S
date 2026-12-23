# spmv: sparse matrix-vector multiply (CSR)
# void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
#
# Arguments (System V ABI, x86-64):
#   rdi = nrows
#   rsi = ncols
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [rsp+8] = y

    .text
    .globl spmv
    .type spmv, @function

spmv:
    push    %rbp
    mov     %rsp, %rbp
    # Load y from stack (7th argument)
    # After push %rbp, the stack has grown by 8 bytes, so y is at 16(%rsp)
    mov     16(%rsp), %r10   # y pointer
    mov     %rdi, %r11       # r11 = nrows (counter)
    # rdx = rowptr, rcx = col, r8 = val, r9 = x
    # Initialize pointers
    mov     %rdx, %r12       # r12 = rowptr current (points to rowptr[i])
    mov     %r10, %r13       # r13 = y current

.spmv_outer:
    # Load rowptr[i] and rowptr[i+1]
    mov     (%r12), %rax        # rax = rowptr[i] (start k)
    mov     8(%r12), %rsi       # rsi = rowptr[i+1] (end k)
    # Reset sum to 0.0 using xor which zeros the register
    xorpd   %xmm0, %xmm0
    lea     (%r12, 8), %r12     # r12 = rowptr[i+1] for next iteration

.spmv_inner:
    # Loop while rax < rsi
    cmp     %rsi, %rax
    jge     .spmv_store

    # col_k = col[rax]
    mov     (%rcx, %rax, 8), %r14    # r14 = col[k]
    # x_col = x[r14]
    movsd   (%r9, %r14, 8), %xmm1   # xmm1 = x[col[k]]
    # val_k = val[rax]
    movsd   (%r8, %rax, 8), %xmm2   # xmm2 = val[k]
    # sum += val_k * x_col
    mulsd   %xmm1, %xmm2            # xmm2 = val[k] * x[col[k]]
    addsd   %xmm2, %xmm0            # xmm0 += ...
    inc     %rax
    jmp     .spmv_inner

.spmv_store:
    # Store y[i] = sum
    movsd   %xmm0, (%r13)
    lea     (%r13, 8), %r13         # r13 = y[i+1]
    dec     %r11
    jnz     .spmv_outer

    pop     %rbp
    ret

    .size spmv, .-spmv
