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
    push    %r12
    push    %r13
    push    %r14
    mov     %rsp, %rbp
    # Load y from stack (7th argument)
    # After pushes: rbp(8) + r12(8) + r13(8) + r14(8) = 32 bytes pushed total
    # So y is at 32(%rsp) from original rsp, but now %rsp points to the top of pushed registers
    # Let's calculate: original rsp -> y at 8(%rsp)
    # We pushed 4 values: rbp, r12, r13, r14, so new rsp = old_rsp - 32
    # y is at old_rsp + 8 = new_rsp + 32 + 8 = 40(%rsp)? 
    # Wait: old_rsp is where y is at 8(%rsp)
    # After push %rbp: rsp = old_rsp - 8
    # After push %r12: rsp = old_rsp - 16
    # After push %r13: rsp = old_rsp - 24
    # After push %r14: rsp = old_rsp - 32
    # So old_rsp = rsp + 32
    # y is at old_rsp + 8 = rsp + 40
    mov     40(%rsp), %r13   # r13 = y pointer
    
    # Save rowptr to r12
    mov     %rdx, %r12       # r12 = rowptr current (points to rowptr[i])
    
    # nrows counter in rdi (it's caller-saved, we can use it)
    xorpd   %xmm0, %xmm0     # Will be used for sum

.spmv_outer:
    # Load rowptr[i] and rowptr[i+1]
    mov     (%r12), %rax        # rax = rowptr[i] (start k)
    mov     8(%r12), %rsi       # rsi = rowptr[i+1] (end k)
    
    # Reset sum to 0.0
    xorpd   %xmm0, %xmm0
    
    # Advance rowptr pointer for next row
    lea     16(%r12), %r12      # r12 = rowptr[i+2] for next iteration
    
    # y[i] will be stored at r13, advance r13 after storing
    # But first, we need to compute the row sum
    
    # rsi holds end (rowptr[i+1])
    # rax holds k (starting from rowptr[i])
    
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
    lea     8(%r13), %r13           # r13 = y[i+1]
    dec     %rdi
    jnz     .spmv_outer

    # Restore callee-saved registers
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .size spmv, .-spmv
