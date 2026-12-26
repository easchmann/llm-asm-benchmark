.text
.globl spmv
.type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#            const double *val, const double *x, double *y)
#
# Arguments (System V AMD64):
#   rdi = nrows
#   rsi = ncols   (unused in computation)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [rsp+8] = y   (7th argument, on stack)

spmv:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Load 7th argument (y) from stack.
    # After pushing 6 registers (6*8=48 bytes) plus the return address (8 bytes)
    # already pushed by call, the 7th argument sits at rsp+48+8 = rsp+56.
    mov     56(%rsp), %r10        # r10 = y

    mov     %rdi, %r11            # r11 = nrows
    test    %r11, %r11
    jle     .Ldone

    xor     %rbx, %rbx            # rbx = i = 0
    mov     (%rdx), %r12          # r12 = rowptr[0]  (start of current row)

.Lrow_loop:
    cmp     %rbx, %r11
    jle     .Ldone

    mov     8(%rdx,%rbx,8), %r13  # r13 = rowptr[i+1]  (end)
    vxorpd  %xmm0, %xmm0, %xmm0   # accumulator = 0.0

    mov     %r12, %r14            # r14 = k, current index

.Lnnz_loop:
    cmp     %r14, %r13
    jle     .Lstore

    mov     (%rcx,%r14,8), %r15   # r15 = col[k]
    vmovsd  (%r8,%r14,8), %xmm1   # xmm1 = val[k]
    vmovsd  (%r9,%r15,8), %xmm2   # xmm2 = x[col[k]]
    vfmadd231sd %xmm1, %xmm2, %xmm0  # acc += val[k]*x[col[k]]

    inc     %r14
    jmp     .Lnnz_loop

.Lstore:
    vmovsd  %xmm0, (%r10,%rbx,8)

    mov     %r13, %r12            # next row's start = this row's end
    inc     %rbx
    jmp     .Lrow_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size spmv, .-spmv
