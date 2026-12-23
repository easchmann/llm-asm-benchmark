# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#            const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product.  AVX2 vector inner loop (4 doubles per
# iteration with vgatherdpd), scalar SSE arithmetic tail, one inner loop
# per row.  GNU assembler, AT&T syntax, System V x86-64.

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
                    # 6 pushes = 48 bytes; incoming y (6th arg) was at 8(%rsp)
    mov  56(%rsp), %rbp         # rbp = y
    lea  (%rdx,%rdi,8), %rbx    # rbx = rowptr + 8*nrows  (outer loop end)
    mov  %rdx, %r12             # r12 = rowptr (base, never advanced)
    mov  %rcx, %r13             # r13 = col
    mov  %r8,  %r14             # r14 = val
    mov  %r9,  %r15             # r15 = x

    xor  %r9, %r9               # r9 = 8*i, byte offset into rowptr and y

.Lrow_loop:
    mov  (%r12,%r9), %rax       # rax = rowptr[i]   (start of row i)
    mov  8(%r12,%r9), %rsi      # rsi = rowptr[i+1] (end of row i)
    sal  $3, %rax
    mov  %rax, %r10             # r10 = koff  = 8*start (byte offset of k into col/val)
    sal  $3, %rsi
    mov  %rsi, %r11             # r11 = kend  = 8*end

    vpxor %ymm0, %ymm0, %ymm0   # vector accumulator, all 4 lanes zero (empty row -> 0.0)
    vpxor %xmm1, %xmm1, %xmm1   # scalar tail accumulator

.Lvec_loop:
    lea  32(%r10), %rax
    cmp  %r11, %rax
    ja   .Ltail                 # fewer than 4 nonzeros left -> scalar tail

    # pack column indices col[k..k+3] (64-bit) down to 32-bit dwords in xmm2
    vmovq  (%r13,%r10), %xmm2               # col[k]   in lane 0
    vpinsrq $1, 8(%r13,%r10), %xmm2, %xmm2  # col[k+1] in lane 1
    vmovq  16(%r13,%r10), %xmm3             # col[k+2] in lane 0
    vpinsrq $1, 24(%r13,%r10), %xmm3, %xmm3 # col[k+3] in lane 1
    vshufps $0x88, %xmm3, %xmm2, %xmm2      # dwords: col[k], col[k+1], col[k+2], col[k+3]

    vpcmpeqq %ymm7, %ymm7, %ymm7            # regenerate all-ones gather mask
    vgatherdpd %ymm7, (%r15,%xmm2,8), %ymm4 # ymm4 = x[col[k..k+3]]

    vmovupd (%r14,%r10), %ymm5              # ymm5 = val[k..k+3]
    vmulpd  %ymm5, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0

    add  $32, %r10                          # advance by 4 nonzeros
    jmp  .Lvec_loop

.Ltail:
    cmp  %r11, %r10
    jae  .Lrow_done
    mov  (%r13,%r10), %rax                  # col[k]
    vmovsd (%r14,%r10), %xmm2               # val[k]
    vmulsd (%r15,%rax,8), %xmm2, %xmm2      # val[k] * x[col[k]]
    vaddsd %xmm2, %xmm1, %xmm1
    add  $8, %r10
    jmp  .Ltail

.Lrow_done:
    # horizontal reduction of ymm0, then add scalar tail sum
    vextractf128 $1, %ymm0, %xmm2           # xmm2 = lanes 2,3
    vaddpd  %xmm2, %xmm0, %xmm2             # lane0 = y0+y2, lane1 = y1+y3
    vunpckhpd %xmm2, %xmm2, %xmm3           # xmm3 = y1+y3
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
