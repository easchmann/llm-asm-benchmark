# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#            const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product.
# GNU assembler, AT&T syntax, x86-64 System V, AVX2 (no AVX-512).
#
# Register map:
#   rbx = rowptr + 8*nrows  (outer loop end pointer)
#   rbp = y
#   r12 = rowptr (base, never advanced)
#   r13 = col
#   r14 = val
#   r15 = x
#   r9  = 8*i        byte index of current row in rowptr/y
#   r10 = 8*k        byte offset of current nonzero in col/val
#   r11 = 8*rowptr[i+1]  inner loop byte bound
# Vector regs:
#   ymm0 = row accumulator, xmm1 = scalar tail accumulator,
#   ymm2 = column indices (4 qwords), ymm4 = gathered x values,
#   ymm5 = val values, ymm6 = products, ymm7 = all-ones gather mask

    .text
    .globl  spmv
    .type   spmv, @function
    .p2align 4
spmv:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
                    # 6 pushes = 48 bytes; 7th arg (y) was at 8(%rsp) on entry
    mov  56(%rsp), %rbp         # rbp = y
    lea  (%rdx,%rdi,8), %rbx    # rbx = rowptr + 8*nrows
    mov  %rdx, %r12             # r12 = rowptr
    mov  %rcx, %r13             # r13 = col
    mov  %r8,  %r14             # r14 = val
    mov  %r9,  %r15             # r15 = x

    xor  %r9,  %r9              # r9 = 8*i

.Lrow_loop:
    mov  (%r12,%r9), %rax       # rax = rowptr[i]     (start of row i)
    mov  8(%r12,%r9), %rsi      # rsi = rowptr[i+1]   (end of row i)
    sal  $3, %rax
    mov  %rax, %r10             # r10 = 8*start = byte offset of first nonzero
    sal  $3, %rsi
    mov  %rsi, %r11             # r11 = 8*end   = byte bound

    vpxor %ymm0, %ymm0, %ymm0   # vector accumulator = 0 (also covers empty rows)
    vpxor %xmm1, %xmm1, %xmm1   # scalar tail accumulator = 0

.Lvec_loop:
    lea  32(%r10), %rax         # r10 + 32 bytes = 4 nonzeros
    cmp  %r11, %rax
    ja   .Ltail                 # fewer than 4 nonzeros left -> scalar tail

    vmovupd (%r13,%r10), %ymm2              # ymm2 = col[k..k+3] (4 full 64-bit indices)
    vpcmpeqq %ymm7, %ymm7, %ymm7            # regenerate all-ones mask (gather zeroes it)
    vgatherqpd %ymm7, (%r15,%ymm2,8), %ymm4 # ymm4 = x[col[k+j]] for j=0..3
    vmovupd (%r14,%r10), %ymm5              # ymm5 = val[k..k+3]
    vmulpd  %ymm5, %ymm4, %ymm6             # ymm6 = val[k+j] * x[col[k+j]]
    vaddpd  %ymm6, %ymm0, %ymm0             # accumulate

    add  $32, %r10                          # advance 4 nonzeros
    jmp  .Lvec_loop

.Ltail:
    cmp  %r11, %r10
    jae  .Lrow_done
    mov  (%r13,%r10), %rax                  # rax = col[k]
    vmovsd (%r14,%r10), %xmm2               # xmm2 = val[k]
    vmulsd (%r15,%rax,8), %xmm2, %xmm2      # xmm2 = val[k] * x[col[k]]
    vaddsd %xmm2, %xmm1, %xmm1
    add  $8, %r10
    jmp  .Ltail

.Lrow_done:
    # horizontal reduction of the 4 vector lanes, plus scalar tail sum
    vextractf128 $1, %ymm0, %xmm2           # xmm2 = lanes 2,3
    vaddpd  %xmm2, %xmm0, %xmm2             # lane0 = y0+y2, lane1 = y1+y3
    vunpckhpd %xmm2, %xmm2, %xmm3           # xmm3 low lane = y1+y3
    vaddsd  %xmm3, %xmm2, %xmm2             # sum of all 4 vector lanes
    vaddsd  %xmm1, %xmm2, %xmm2             # + scalar tail sum
    vmovsd  %xmm2, (%rbp,%r9)               # y[i] = s

    add  $8, %r9
    cmp  %rbx, %r9
    jne  .Lrow_loop

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size spmv, .-spmv
