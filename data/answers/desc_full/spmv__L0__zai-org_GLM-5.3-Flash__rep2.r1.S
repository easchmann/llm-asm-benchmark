/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * CSR sparse matrix - dense vector product, y = A * x.
 * Vectorized inner loop with AVX2 (4 doubles per iteration using
 * vgatherqpd to index x with 64-bit column indices) plus a scalar
 * remainder loop for the last 0-3 nonzeros of each row.
 *
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 *
 * Register usage:
 *   rbx = nrows
 *   r12 = rowptr
 *   r13 = col
 *   r14 = val
 *   r15 = x
 *   rdx = k (current nonzero index)
 *   r8  = remaining nonzeros in current row
 *   r10 = i (row counter)
 *   ymm8 = all-ones gather mask (template)
 *   ymm7 = vector accumulator (4 doubles)
 *   xmm6 = scalar accumulator for tail elements
 */

    .text
    .globl spmv
    .type  spmv, @function
    .p2align 4
spmv:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $8, %rsp               # keep stack 16-byte aligned; slot for y below

    test %rdi, %rdi
    jz   .Ldone                 # nrows <= 0: nothing to do (defensive)

    mov  %rdi, %rbx             # rbx = nrows
    mov  %rdx, %r12             # r12 = rowptr
    mov  %rcx, %r13             # r13 = col
    mov  %r8,  %r14             # r14 = val
    mov  %r9,  %r15             # r15 = x
    mov  16(%rbp), %rax         # y (6th integer arg is on the stack)
    mov  %rax, (%rsp)           # save y pointer in stack slot

    # Build an all-ones vector to use as the gather mask
    vxorpd %ymm8, %ymm8, %ymm8
    vcmppd $0, %ymm8, %ymm8, %ymm8      # ymm8 = all mask bits set

    mov  (%r12), %rdx           # k = rowptr[0]
    xor  %r10d, %r10d           # i = 0

.Lrow_loop:
    mov  8(%r12,%r10,8), %rcx   # kend = rowptr[i+1]

    vxorpd %ymm7, %ymm7, %ymm7  # vector accumulator s4 = {0,0,0,0}
    vxorpd %xmm6, %xmm6, %xmm6  # scalar accumulator s = 0.0

    mov  %rcx, %r8
    sub  %rdx, %r8              # r8 = count = kend - k

    cmp  $4, %r8
    jl   .Ltail

.Lvec_loop:
    # AT&T gather form: vgatherqpd mask, (base, index, scale), dest
    vmovdqu (%r13,%rdx,8), %ymm0        # ymm0 = col[k .. k+3] (4 longs)
    vmovapd %ymm8, %ymm1                # fresh all-ones mask
    vgatherqpd %ymm1, (%r15,%ymm0,8), %ymm2   # ymm2 = x[col[k .. k+3]]
    vmovupd (%r14,%rdx,8), %ymm3        # ymm3 = val[k .. k+3]
    vmulpd  %ymm2, %ymm3, %ymm3         # ymm3 = val * x
    vaddpd  %ymm3, %ymm7, %ymm7         # s4 += partial products
    add  $4, %rdx
    sub  $4, %r8
    cmp  $4, %r8
    jge  .Lvec_loop

.Ltail:
    test %r8, %r8
    jle  .Lstore

.Lscalar_loop:
    mov  (%r13,%rdx,8), %rax    # rax = col[k]
    vmovsd (%r15,%rax,8), %xmm0 # xmm0 = x[col[k]]
    vmulsd (%r14,%rdx,8), %xmm0, %xmm0  # *= val[k]
    vaddsd %xmm0, %xmm6, %xmm6  # s += ...
    inc  %rdx
    dec  %r8
    jne  .Lscalar_loop

.Lstore:
    vextractf128 $1, %ymm7, %xmm1       # xmm1 = high two lanes of s4
    vaddpd  %xmm7, %xmm1, %xmm1         # xmm1 = low  + high pairs
    vhaddpd %xmm1, %xmm1, %xmm1         # horizontal add: s4 fully reduced in lane 0
    vaddsd  %xmm1, %xmm6, %xmm6         # s += vector part
    mov  (%rsp), %rax
    vmovsd %xmm6, (%rax,%r10,8)         # y[i] = s

    mov  %rcx, %rdx             # k = kend (== rowptr[i+1])
    inc  %r10                   # i++
    cmp  %rbx, %r10
    jl   .Lrow_loop

.Ldone:
    add  $8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size spmv, .-spmv
