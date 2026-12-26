# void trmv(long n, const double *L, const double *x, double *y)
# y[i] = sum_{j=0..i} L[i][j] * x[j],  L lower-triangular, row-major (i*n+j)

    .text
    .globl trmv

# Register plan (System V args: rdi=n, rsi=L, rdx=x, rcx=y)
#   rbx = x base pointer
#   r12 = current L row base (advanced by 8*n bytes each row)
#   r13 = current y write pointer (advanced by 8 bytes each row)
#   r14 = row stride in bytes = 8*n
#   rdi = outer row counter (count down from n)
#   rsi = m = current row length (i+1), starts at 1, +1 per row
#   r8  = moving pointer into current L row
#   r9  = moving pointer into x (tracks r8 element-for-element)
#   rax = temp (full-block count / tail count)
#   r10 = pair-loop counter
#   ymm0, ymm1 = loaded vectors   ymm2, ymm3 = accumulators   xmm4 = tail scalar acc

trmv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq  %rdx, %rbx              # rbx = x
    movq  %rsi, %r12              # r12 = L row base
    movq  %rcx, %r13              # r13 = y
    movq  %rdi, %r14              # r14 = n
    shlq  $3, %r14                # r14 = 8*n bytes (row stride)
    movq  $1, %rsi                # m = 1 (row i=0 has one element)

.Lrow_loop:
    vxorps %ymm2, %ymm2, %ymm2    # accumulator 1 = 0
    vxorps %ymm3, %ymm3, %ymm3    # accumulator 2 = 0
    vxorps %xmm4, %xmm4, %xmm4    # scalar tail accumulator = 0

    movq  %r12, %r8               # r8 = start of current L row
    movq  %rbx, %r9               # r9 = start of x

    movq  %rsi, %rax
    shrq  $2, %rax                # rax = full = m >> 2  (# of complete 4-blocks)
    movq  %rax, %r10
    shrq  $1, %r10                # r10 = pairs = full >> 1

    testq $1, %rax                # full odd?  -> one prologue block
    jz    .Lno_prologue
    vmovupd (%r8), %ymm0
    vmulpd (%r9), %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    addq  $32, %r8
    addq  $32, %r9
.Lno_prologue:
    testq %r10, %r10
    jz    .Lno_pairs
.Lpair_loop:
    vmovupd (%r8), %ymm0          # L[j..j+3]
    vmulpd (%r9), %ymm0, %ymm0    # * x[j..j+3]
    vaddpd %ymm0, %ymm2, %ymm2
    vmovupd 32(%r8), %ymm1        # L[j+4..j+7]
    vmulpd 32(%r9), %ymm1, %ymm1  # * x[j+4..j+7]
    vaddpd %ymm1, %ymm3, %ymm3
    addq  $64, %r8
    addq  $64, %r9
    decq  %r10
    jnz   .Lpair_loop
.Lno_pairs:
    movq  %rsi, %rax
    andq  $3, %rax                # rem = m & 3 (scalar tail elements)
    jz    .Lno_tail
.Ltail_loop:
    vmovsd (%r8), %xmm0           # L row element (scalar)
    vmulsd (%r9), %xmm0, %xmm0    # * x element
    vaddsd %xmm0, %xmm4, %xmm4
    addq  $8, %r8
    addq  $8, %r9
    decq  %rax
    jnz   .Ltail_loop
.Lno_tail:
    # Horizontal reduction: ymm2 and ymm3 each hold 4 partial sums
    vaddpd %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm0 # top 128 bits of ymm2
    vaddpd %xmm2, %xmm0, %xmm0    # two partial 2-double sums
    vunpckhpd %xmm0, %xmm0, %xmm1 # isolate high lane
    vaddsd %xmm0, %xmm1, %xmm1    # total of the 8 vector elements
    vaddsd %xmm4, %xmm1, %xmm1    # fold in scalar tail
    vmovsd %xmm1, (%r13)          # y[i] = result

    addq  %r14, %r12              # next L row (stride 8*n)
    addq  $8, %r13                # next y element
    incq  %rsi                    # m = i+1 for next row
    decq  %rdi
    jnz   .Lrow_loop

    vzeroupper
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret
