    .text
    .globl  spmv
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# SysV AMD64 calling convention
spmv:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # y is passed on the stack at 16(%rbp) after our pushes
    mov     16(%rbp), %rbx      # rbx = y
    mov     %rdi, %r13          # r13 = nrows
    xor     %r12d, %r12d        # i = 0

.Lrows_loop:
    cmp     %r13, %r12
    jge     .Ldone

    # load start = rowptr[i], end = rowptr[i+1]
    mov     (%rdx, %r12, 8), %r14    # start
    mov     8(%rdx, %r12, 8), %r15   # end

    # k = start
    mov     %r14, %r10

    # s = 0.0
    xorpd   %xmm0, %xmm0

    cmp     %r15, %r10
    jge     .Lrow_done

.Linner_loop:
    # col_index = col[k]
    mov     (%rcx, %r10, 8), %rax
    # load val[k]
    movsd   (%r8, %r10, 8), %xmm1
    # load x[col_index]
    movsd   (%r9, %rax, 8), %xmm2
    # s += val[k] * x[col_index]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %r10
    cmp     %r15, %r10
    jl      .Linner_loop

.Lrow_done:
    # y[i] = s
    movsd   %xmm0, (%rbx, %r12, 8)

    inc     %r12
    jmp     .Lrows_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
