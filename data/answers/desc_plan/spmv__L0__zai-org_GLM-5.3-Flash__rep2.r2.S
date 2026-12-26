# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product, GNU as, AT&T syntax, System V x86-64.
# AVX2 (gather) required; no AVX-512, no calls.
#
# Register usage:
#   rdi : rows remaining (nrows counter)
#   rsi : output pointer into y
#   rdx : pointer into rowptr (reads [rdx] = rowptr[i], [rdx+8] = rowptr[i+1])
#   rcx : current pointer into col for the active row
#   r8  : current pointer into val for the active row
#   r9  : base pointer of x (constant)
#   rbx : base pointer of col (callee-saved, pushed)
#   rbp : base pointer of val (callee-saved, pushed)
#   rax : scratch (kstart, scalar-loop column index)
#   r10 : number of leftover elements for the scalar tail (n & 1)
#   r11 : number of pairs for the vector loop (n >> 1)
#   xmm7: gather mask (rebuilt before every gather -- VGATHER zeroes the
#         mask bits of elements it gathers, so the mask cannot be reused)
#   xmm0: scalar-tail accumulator (per row)
#   xmm4: paired accumulator (per row, 2 lanes)
#
# Note on the gather: the 128-bit form VGATHERQPD xmm, vm64x, xmm takes
# 2 quadword indices and gathers 2 doubles; the YMM-destination variant
# with an XMM index register is not encodable, so the kernel stays
# 128-bit wide (2 nonzeros per iteration) plus a scalar tail.

    .text
    .globl spmv
    .type  spmv,@function
spmv:
    push   %rbx
    push   %rbp
    # stack: [rsp]=saved rbp, [rsp+8]=saved rbx, [rsp+16]=retaddr,
    #        7th argument y is at 24(%rsp)
    mov    24(%rsp), %rsi          # y
    mov    %rcx, %rbx              # col base
    mov    %r8,  %rbp              # val base

.Louter:
    mov    (%rdx), %rax            # kstart = rowptr[i]
    mov    8(%rdx), %r10           # kend   = rowptr[i+1]
    add    $8, %rdx                # advance rowptr pointer
    lea    (%rbx,%rax,8), %rcx     # col[kstart]
    lea    (%rbp,%rax,8), %r8      # val[kstart]
    sub    %rax, %r10              # n = kend - kstart

    vpxor  %xmm4, %xmm4, %xmm4     # per-row pair accumulator = 0
    vpxor  %xmm0, %xmm0, %xmm0     # per-row scalar accumulator = 0

    mov    %r10, %r11
    shr    $1, %r11                # pairs = n >> 1
    and    $1, %r10                # tail  = n & 1

    # ---- vector loop: process 2 nonzeros per iteration ----
    test   %r11, %r11
    jz     .LScaHead
.LVec:
    vpcmpeqd %xmm7, %xmm7, %xmm7   # fresh all-ones mask: VGATHER clears the
                                   # mask bits of the elements it gathers, so
                                   # the mask must be regenerated every time
    vmovupd (%r8), %xmm1           # val[k], val[k+1]
    vmovdqu (%rcx), %xmm2          # col[k], col[k+1] (2 qword indices)
    vgatherqpd %xmm7, (%r9,%xmm2,8), %xmm3   # xmm3 = x[col[k]], x[col[k+1]]
    vmulpd %xmm3, %xmm1, %xmm5     # val[k..k+1] * x[col[k..k+1]]
    vaddpd %xmm5, %xmm4, %xmm4     # accumulate
    add    $16, %r8
    add    $16, %rcx
    dec    %r11
    jnz    .LVec

.LScaHead:
    # ---- scalar tail loop (0 or 1 iterations here, but fully general) ----
    test   %r10, %r10
    jz     .LRed
.LSca:
    movsd  (%r8), %xmm1            # val[k]
    mov    (%rcx), %rax            # col[k]
    movsd  (%r9,%rax,8), %xmm2     # x[col[k]]
    vmulsd %xmm2, %xmm1, %xmm1     # val[k] * x[col[k]]
    vaddsd %xmm1, %xmm0, %xmm0     # accumulate
    add    $8, %r8
    add    $8, %rcx
    dec    %r10
    jnz    .LSca

.LRed:
    # ---- horizontal reduction and store ----
    vhaddpd %xmm4, %xmm4, %xmm4    # both lanes = lane0+lane1
    vaddsd  %xmm0, %xmm4, %xmm4    # add scalar-tail contribution
    movsd   %xmm4, (%rsi)          # y[i] = s
    add     $8, %rsi

    dec     %rdi
    jnz     .Louter

    pop     %rbp
    pop     %rbx
    ret
    .size spmv, .-spmv
