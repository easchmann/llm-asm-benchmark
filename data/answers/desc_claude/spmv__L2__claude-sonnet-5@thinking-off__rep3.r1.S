# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#            const double *val, const double *x, double *y)
#
# SysV AMD64 calling convention:
#   rdi = nrows
#   rsi = ncols   (not needed for computation)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y is the 7th argument, passed on the stack.

    .text
    .globl spmv
    .type spmv,@function

spmv:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # After 6 pushes (48 bytes) + the return address (8 bytes) = 56 bytes,
    # the 7th stack argument "y" sits at [rsp + 56].
    movq    56(%rsp), %r11          # r11 = y (temporary)

    movq    %rdi, %r12               # r12 = nrows
    movq    %rdx, %r13               # r13 = rowptr
    movq    %rcx, %r14               # r14 = col
    movq    %r8,  %r15               # r15 = val
    movq    %r9,  %rbx               # rbx = x
    movq    %r11, %rbp               # rbp = y

    xorq    %rsi, %rsi               # rsi = i, current row index
    movq    (%r13), %rcx             # rcx = rowptr[0]

.row_loop:
    cmpq    %r12, %rsi
    jge     .done

    movq    8(%r13,%rsi,8), %rdx     # rdx = rowptr[i+1] (end index, exclusive)

    vxorpd  %ymm0, %ymm0, %ymm0      # vector accumulator holding 4 partial sums
    xorpd   %xmm1, %xmm1             # scalar accumulator for the remainder

    movq    %rcx, %rax               # rax = j, current nonzero index

.nz_vec_loop:
    movq    %rdx, %r8
    subq    %rax, %r8                # r8 = remaining nonzero count in this row
    cmpq    $4, %r8
    jl      .nz_scalar_loop

    movq    (%r14,%rax,8), %r9       # col[j+0]
    movq    8(%r14,%rax,8), %r10     # col[j+1]
    movq    16(%r14,%rax,8), %r11    # col[j+2]
    movq    24(%r14,%rax,8), %r8     # col[j+3]

    vmovsd  (%rbx,%r9,8), %xmm2       # xmm2 = x[col0]
    vmovsd  (%rbx,%r10,8), %xmm3      # xmm3 = x[col1]
    vmovsd  (%rbx,%r11,8), %xmm4      # xmm4 = x[col2]
    vmovsd  (%rbx,%r8,8),  %xmm5      # xmm5 = x[col3]

    vunpcklpd %xmm3, %xmm2, %xmm6     # xmm6 = [x[col0], x[col1]]
    vunpcklpd %xmm5, %xmm4, %xmm7     # xmm7 = [x[col2], x[col3]]
    vinsertf128 $1, %xmm7, %ymm6, %ymm6   # ymm6 = [x0,x1,x2,x3]

    vmovupd (%r15,%rax,8), %ymm7      # ymm7 = val[j..j+3]

    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm0, %ymm0

    addq    $4, %rax
    jmp     .nz_vec_loop

.nz_scalar_loop:
    cmpq    %rdx, %rax
    jge     .row_done

    movq    (%r14,%rax,8), %r9        # col[j]
    vmovsd  (%r15,%rax,8), %xmm2      # val[j]
    vmovsd  (%rbx,%r9,8), %xmm3       # x[col[j]]
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    incq    %rax
    jmp     .nz_scalar_loop

.row_done:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0        # xmm0 = [a0+a2, a1+a3]
    vhaddpd %xmm0, %xmm0, %xmm0        # xmm0[0] = a0+a1+a2+a3
    vaddsd  %xmm1, %xmm0, %xmm0        # include scalar remainder

    vmovsd  %xmm0, (%rbp,%rsi,8)       # y[i] = sum

    movq    %rdx, %rcx                 # next row start = this row's end
    incq    %rsi
    jmp     .row_loop

.done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spmv,.-spmv
