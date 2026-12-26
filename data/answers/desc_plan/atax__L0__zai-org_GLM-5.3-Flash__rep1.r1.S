    .text
    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Register plan (callee side):
#   rbx = m (outer loop counter, counts down)
#   rbp = n
#   r14 = A base
#   r8  = x base
#   r15 = y base
#   r9  = tmp advancing pointer (one double per outer iteration)
#   r13 = row byte stride = n * 8
#   r10 = A row cursor
#   rdi = saved copy of row start
#   rdx = y cursor (reset from r15 each outer iteration)
#   rsi = x cursor inside dot-product loop (reset from r8)
#   r12 = vector element counter (q = n / 4)
#   rcx = scalar tail counter (r = n mod 4)
#   ymm0..ymm5: accumulators / temporaries (all caller-saved, no xmm args)
atax:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx              # m
    mov %rsi, %rbp              # n
    mov %rdx, %r14              # A base
    mov %r8,  %r15              # y base (read before overwriting r8)
    mov %rcx, %r8               # x base
    mov %rbp, %r13
    shl $3, %r13                # row byte stride = n * 8

    # ---- Loop Z: zero y[j] for j = 0..n-1 ----
    mov %r15, %rdx              # y cursor
    vpxor %ymm0, %ymm0, %ymm0
    mov %rbp, %r12
    shr $2, %r12                # q = n >> 2 full vectors
    test %r12, %r12
    jz .Lztail
.Lzvec:
    vmovupd %ymm0, (%rdx)
    add $32, %rdx
    dec %r12
    jnz .Lzvec
.Lztail:
    mov %rbp, %rcx
    and $3, %rcx                # r = n & 3
    jz .Lzdone
    vpxor %xmm1, %xmm1, %xmm1
.Lzscal:
    vmovsd %xmm1, (%rdx)
    add $8, %rdx
    dec %rcx
    jnz .Lzscal
.Lzdone:

    mov %r14, %r10              # A row cursor = A + i*n*8 (starts at A)

.Lrow:                          # ---- outer loop over i = 0..m-1 ----
    mov %r10, %rdi              # save row start for reuse by the y-update loop

    # ---- Loop 2: tmp[i] = sum_j A[i*n+j] * x[j] ----
    mov %r8, %rsi               # x cursor for this row
    vpxor %ymm0, %ymm0, %ymm0   # vector accumulator
    vpxor %xmm4, %xmm4, %xmm4   # scalar tail accumulator
    mov %rbp, %r12
    shr $2, %r12                # q = n >> 2
    test %r12, %r12
    jz .Ldtail
.Ldvec:
    vmovupd (%r10), %ymm1
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    add $32, %r10
    add $32, %rsi
    dec %r12
    jnz .Ldvec
.Ldtail:
    mov %rbp, %rcx
    and $3, %rcx
    jz .Ldred
.Ldscal:
    vmovsd (%r10), %xmm1
    vmulsd (%rsi), %xmm1, %xmm1
    vaddsd %xmm1, %xmm4, %xmm4
    add $8, %r10
    add $8, %rsi
    dec %rcx
    jnz .Ldscal
.Ldred:
    # Reduce the 4-lane accumulator (lanes hold q summed vectors each)
    # down to a scalar. NOTE: vhaddpd works independently within each
    # 128-bit lane of the YMM register, so after these two hadds, lane 0
    # holds only the sum of lanes 0..3 and the sum of lanes 4..7 sits in
    # the upper 128 bits - it must be extracted and added back.
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1   # xmm1 lane0 = sum of ymm lanes 4..7
    vaddsd  %xmm1, %xmm0, %xmm0     # full vector sum in xmm0 lane 0
    vaddsd  %xmm4, %xmm0, %xmm0     # add in the scalar tail partial sum
    vmovsd  %xmm0, (%r9)            # tmp[i] = result
    vbroadcastsd (%r9), %ymm5       # ymm5 = tmp[i] in all 4 lanes

    # ---- Loop 3: y[j] += A[i*n+j] * tmp[i] ----
    mov %r15, %rdx              # reset y cursor to y base
    mov %rdi, %r10              # reset A row cursor to row start
    mov %rbp, %r12
    shr $2, %r12
    test %r12, %r12
    jz .Lutail
.Luvec:
    vmovupd (%r10), %ymm1
    vmulpd  %ymm5, %ymm1, %ymm3     # A row times broadcast tmp[i]
    vmovupd (%rdx), %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    add $32, %r10
    add $32, %rdx
    dec %r12
    jnz .Luvec
.Lutail:
    mov %rbp, %rcx
    and $3, %rcx
    jz .Lunext
.Luscal:
    vmovsd (%r10), %xmm1
    vmulsd %xmm5, %xmm1, %xmm1       # low lane of ymm5 holds tmp[i]
    vmovsd (%rdx), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdx)
    add $8, %r10
    add $8, %rdx
    dec %rcx
    jnz .Luscal
.Lunext:
    add $8, %r9                  # advance tmp pointer to tmp[i+1]
                                 # r10 already points at the next row
                                 # (row start + n*8 after the update loop)
    dec %rbx
    jnz .Lrow

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size atax, .-atax
