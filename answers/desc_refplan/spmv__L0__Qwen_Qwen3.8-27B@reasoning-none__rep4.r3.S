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
    # Load y from stack (7th argument) at 8(%rsp)
    # We won't modify %rsp, so we can read directly
    mov     8(%rsp), %r10        # r10 = y pointer

    # Save rowptr to r12
    mov     %rdx, %r12           # r12 = rowptr current (points to rowptr[i])

    # rdi = nrows (outer loop counter)
    # rsi will be used for end of inner loop, so save ncols temporarily? No, we don't need ncols.

.spmv_outer:
    # Load rowptr[i] and rowptr[i+1]
    mov     (%r12), %rax         # rax = rowptr[i] (start k)
    mov     8(%r12), %rsi        # rsi = rowptr[i+1] (end k)
    
    # Reset sum to 0.0
    xorpd   %xmm0, %xmm0
    
    # Advance rowptr pointer for next row
    lea     16(%r12), %r12       # r12 = rowptr[i+2] for next iteration
    
    # Inner loop: compute sum for row i
    # rax = k, rsi = end
.spmv_inner:
    cmp     %rsi, %rax
    jge     .spmv_store

    # col_k = col[rax]
    mov     (%rcx, %rax, 8), %r11    # r11 = col[k]
    # x_col = x[r11]
    movsd   (%r9, %r11, 8), %xmm1   # xmm1 = x[col[k]]
    # val_k = val[rax]
    movsd   (%r8, %rax, 8), %xmm2   # xmm2 = val[k]
    # sum += val_k * x_col
    mulsd   %xmm1, %xmm2            # xmm2 = val[k] * x[col[k]]
    addsd   %xmm2, %xmm0            # xmm0 += ...
    inc     %rax
    jmp     .spmv_inner

.spmv_store:
    # Store y[i] = sum
    movsd   %xmm0, (%r10)
    lea     8(%r10), %r10           # r10 = y[i+1]
    dec     %rdi
    jnz     .spmv_outer

    ret

    .size spmv, .-spmv
