# void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
#
# Args (SysV):
#   rdi = nrows
#   rsi = ncols (unused in computation, only for bounds assumption)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y is on stack at 8(%rbp) after prologue (7th arg)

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

    # 7th argument (y) is at 16(%rbp) due to: return addr(8) + pushed rbp(8) = 16
    mov     16(%rbp), %r15      # r15 = y

    mov     %rdi, %r14          # r14 = nrows
    mov     %rdx, %r12          # r12 = rowptr
    mov     %rcx, %r13          # r13 = col
    # r8 = val, r9 = x

    xor     %rbx, %rbx          # rbx = row index i = 0

    test    %r14, %r14
    jle     .Ldone

.Lrow_loop:
    cmp     %rbx, %r14
    jle     .Ldone

    mov     (%r12,%rbx,8), %rax     # start = rowptr[i]
    mov     8(%r12,%rbx,8), %rdx    # end = rowptr[i+1]

    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator vector (4 doubles)
    vxorpd  %xmm1, %xmm1, %xmm1     # scalar accumulator

    mov     %rax, %rcx              # j = start
    mov     %rdx, %r10              # end

    # process in chunks of 4 while (end - j) >= 4
.Lcol_loop4:
    mov     %r10, %r11
    sub     %rcx, %r11
    cmp     $4, %r11
    jl      .Lcol_loop1

    # load 4 column indices
    mov     (%r13,%rcx,8), %rax      # col[j]
    mov     8(%r13,%rcx,8), %rdx     # col[j+1]
    mov     16(%r13,%rcx,8), %rsi    # col[j+2]
    mov     24(%r13,%rcx,8), %rdi    # col[j+3]

    # gather x values manually
    vmovsd  (%r9,%rax,8), %xmm2
    vmovsd  (%r9,%rdx,8), %xmm3
    vmovsd  (%r9,%rsi,8), %xmm4
    vmovsd  (%r9,%rdi,8), %xmm5

    vunpcklpd %xmm3, %xmm2, %xmm2    # xmm2 = [x[c0], x[c1]]
    vunpcklpd %xmm5, %xmm4, %xmm4    # xmm4 = [x[c2], x[c3]]
    vinsertf128 $1, %xmm4, %ymm2, %ymm2   # ymm2 = [x0,x1,x2,x3]

    # load 4 values
    vmovupd (%r8,%rcx,8), %ymm3

    vfmadd231pd %ymm3, %ymm2, %ymm0  # ymm0 += ymm2 * ymm3  (wait on operand order)

    add     $4, %rcx
    jmp     .Lcol_loop4

.Lcol_loop1:
    cmp     %rcx, %r10
    jle     .Lreduce

    mov     (%r13,%rcx,8), %rax      # col index
    vmovsd  (%r9,%rax,8), %xmm2      # x[col]
    vmovsd  (%r8,%rcx,8), %xmm3      # val[j]
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    inc     %rcx
    jmp     .Lcol_loop1

.Lreduce:
    # sum ymm0's 4 lanes plus xmm1 into scalar
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0      # xmm0 = [s0+s2, s1+s3]
    vhaddpd %xmm0, %xmm0, %xmm0      # xmm0[0] = s0+s1+s2+s3
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  %xmm0, (%r15,%rbx,8)

    inc     %rbx
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    mov     %rbp, %rsp
    pop     %rbp
    ret

    .size spmv, .-spmv
