# spmv -- CSR sparse matrix-vector multiply, y = A * x
# GNU assembler, AT&T syntax, x86-64 System V Linux
# Uses AVX2 (vgatherqpd) and FMA3.

    .text
    .globl spmv
    .type  spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
spmv:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp            # keep stack 16-byte aligned; y at 64(%rsp)

    # y is the 7th argument, on the stack:
    # [rsp+64] because of 8(return addr)+8*6(pushes)+8 adjustment = 64
    mov     64(%rsp), %rbx      # rbx = y

    # Callee-saved register assignment
    mov     %rdx, %r12          # r12 = rowptr (walker)
    mov     %rcx, %r13          # r13 = col (base)
    mov     %r8,  %r14          # r14 = val (base)
    mov     %r9,  %r15          # r15 = x (base for gather)

    # ymm3 = all-ones mask for the gather (set once)
    vpcmpeqd %ymm3, %ymm3, %ymm3

    # rdi = row counter (counts down from nrows)
    # r12 walks rowptr: it points at rowptr[i] before iteration i
.Lrow:
    mov     (%r12), %rax        # start = rowptr[i]
    mov     8(%r12), %rdx       # end   = rowptr[i+1]
    add     $8, %r12            # advance rowptr walker

    mov     %rdx, %rcx          # rcx = end
    sub     %rax, %rcx          # rcx = len (nonzeros in this row; may be 0)

    lea     (%r14,%rax,8), %r8  # r8 = &val[start]
    lea     (%r13,%rax,8), %r9  # r9 = &col[start]

    vxorpd  %ymm0, %ymm0, %ymm0 # ymm0 = 4-lane accumulator

    cmp     $4, %rcx
    jl      .Ltail

.Lvloop:                        # process 4 nonzeros per iteration
    vmovupd (%r8), %ymm4        # ymm4 = val[k..k+3]
    vmovupd (%r9), %ymm2        # ymm2 = col[k..k+3] (64-bit indices)

    # gather x[col[k..k+3]]: VGATHERQPD with ymm index (VSIB) scales
    # each 64-bit index by 8, giving x + 8*col[k+j]
    vgatherqpd %ymm3, (%r15,%ymm2,8), %ymm1   # ymm1 = x[col[k..k+3]]

    vfmadd231pd %ymm4, %ymm1, %ymm0           # acc += x[col] * val

    add     $32, %r8
    add     $32, %r9
    sub     $4, %rcx
    cmp     $4, %rcx
    jge     .Lvloop

.Ltail:                         # scalar loop for len % 4 elements
    test    %rcx, %rcx
    je      .Lreduce
.Ltloop:
    mov     (%r9), %r11                             # r11 = col[k]
    vmovsd  (%r8), %xmm5                            # xmm5 = val[k]
    vmulsd  (%r15,%r11,8), %xmm5, %xmm5             # xmm5 = val[k] * x[col[k]]
    vaddsd  %xmm5, %xmm0, %xmm0                     # acc.lane0 += product
    add     $8, %r8
    add     $8, %r9
    dec     %rcx
    jnz     .Ltloop

.Lreduce:                       # horizontal reduction of ymm0's 4 lanes
    vextractf128 $1, %ymm0, %xmm5                   # xmm5 = lanes 2,3
    vaddpd  %xmm5, %xmm0, %xmm0                     # lane0 += lane2, lane1 += lane3
    vunpckhpd %xmm0, %xmm0, %xmm5                   # xmm5.lane0 = lane1 sum
    vaddsd  %xmm5, %xmm0, %xmm0                     # lane0 = total sum
    vmovsd  %xmm0, (%rbx)                           # store y[i]

    add     $8, %rbx
    dec     %rdi
    jnz     .Lrow

    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size spmv, .-spmv
