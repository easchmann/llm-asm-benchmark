# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# SysV AMD64 argument registers:
#   rdi = nrows
#   rsi = ncols    (unused)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y   = passed on the stack

    .text
    .globl spmv
    .type spmv, @function
spmv:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # 6 pushes total (including rbp) = 48 bytes pushed after entry.
    # y (7th arg) sits at [original_rsp_at_entry + 8] = [current_rsp + 48 + 8]
    mov     56(%rsp), %r15          # r15 = y pointer

    mov     %rdi, %r14              # r14 = nrows
    mov     %rdx, %r12              # r12 = rowptr
    mov     %rcx, %r13              # r13 = col
    # r8 = val (keep), r9 = x (keep)

    xor     %rbx, %rbx              # rbx = i = 0
    test    %r14, %r14
    jle     .Ldone

.Lrow_loop:
    mov     (%r12,%rbx,8), %r10     # r10 = k = rowptr[i]
    mov     8(%r12,%rbx,8), %r11    # r11 = end = rowptr[i+1]

    vxorpd  %ymm1, %ymm1, %ymm1     # vector accumulator (4 lanes)
    vxorpd  %xmm0, %xmm0, %xmm0     # scalar accumulator

    mov     %r11, %rax
    sub     %r10, %rax              # rax = count = end - k
    jle     .Lstore_row

    mov     %rax, %rcx
    shr     $2, %rcx                # rcx = count / 4  (number of 4-wide iterations)
    test    %rcx, %rcx
    jz      .Lscalar_phase

.Lvec_loop:
    # gather 4 column indices
    mov     (%r13,%r10,8), %rdx
    mov     8(%r13,%r10,8), %rsi
    mov     16(%r13,%r10,8), %rax
    mov     24(%r13,%r10,8), %rdi

    # load corresponding 4 x values individually (gather) into ymm2
    vmovsd  (%r9,%rdx,8), %xmm2, %xmm2
    vmovsd  (%r9,%rsi,8), %xmm3, %xmm3
    vmovsd  (%r9,%rax,8), %xmm4, %xmm4
    vmovsd  (%r9,%rdi,8), %xmm5, %xmm5

    vunpcklpd %xmm3, %xmm2, %xmm2     # xmm2 = [x1, x0]
    vunpcklpd %xmm5, %xmm4, %xmm4     # xmm4 = [x3, x2]
    vinsertf128 $1, %xmm4, %ymm2, %ymm2  # ymm2 = [x3, x2, x1, x0]

    # load 4 val entries (contiguous)
    vmovupd (%r8,%r10,8), %ymm3

    vfmadd231pd %ymm3, %ymm2, %ymm1    # ymm1 += ymm2 * ymm3

    add     $4, %r10
    dec     %rcx
    jnz     .Lvec_loop

    # horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm6
    vaddpd  %xmm6, %xmm1, %xmm1        # xmm1 = low128 + high128 (2 doubles)
    vhaddpd %xmm1, %xmm1, %xmm1        # xmm1[0] = sum of both lanes
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_phase:
    mov     %r11, %rax
    sub     %r10, %rax               # remaining count
    test    %rax, %rax
    jz      .Lstore_row

.Lscalar_loop:
    mov     (%r13,%r10,8), %rdx      # col index
    vmovsd  (%r8,%r10,8), %xmm2      # val[k]
    vmovsd  (%r9,%rdx,8), %xmm3      # x[col[k]]
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %r10
    cmp     %r11, %r10
    jl      .Lscalar_loop

.Lstore_row:
    vmovsd  %xmm0, (%r15,%rbx,8)

    inc     %rbx
    cmp     %r14, %rbx
    jl      .Lrow_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    mov     %rbp, %rsp
    pop     %rbp
    ret
    .size spmv, .-spmv
