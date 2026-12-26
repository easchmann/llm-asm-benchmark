# spmv.S —— CSR sparse matrix-vector multiply: y = A*x
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Instruction set: SSE2/AVX/AVX2 only (no FMA, no AVX-512).
# GNU as, AT&T syntax, x86-64 System V AMD64 calling convention.
#
# Arguments at entry:
#   rdi = nrows      rsi = ncols (unused, recycled as a pointer)
#   rdx = rowptr     rcx = col    r8 = val    r9 = x
#   y   = 7th argument, passed on the stack at [rsp+8]
#
# Register allocation:
#   rdi   rows remaining (outer-loop countdown)
#   r10   rp = &rowptr[i]                     (+8 per row)
#   r11   yp = &y[i]                          (+8 per row)
#   rax   q  = &col[k]  (also row-setup scratch)
#   rbx   m  = nonzeros remaining in the current row
#   rsi   p  = &val[k]
#   r12   col-index scratch in the scalar tail
#   rcx, r8, r9 = col/val/x bases, never modified
#   ymm0  vector accumulator (four partial sums), zeroed per row
#   xmm5  scalar tail accumulator,              zeroed per row
#   ymm1  val quadruple / horizontal-sum scratch
#   ymm2  64-bit col indices (gather index vector)
#   ymm3  gathered x values (gather destination)
#   ymm4  gather mask — must be re-materialized before every gather,
#         because the gather instruction zeroes its mask register

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    pushq   %rbx
    pushq   %r12
    movq    24(%rsp), %r11          # y: 2 pushes shifted the stack arg by 16
    movq    %rdx, %r10              # rp = rowptr

# ------------- outer loop over rows -------------
.Lrow:
    testq   %rdi, %rdi
    je      .Ldone                  # nrows exhausted

# ----- row setup: m = rowptr[i+1]-rowptr[i]; p,q = &val[k], &col[k] -----
    movq    (%r10), %rax            # kstart = rowptr[i]
    movq    8(%r10), %rbx
    subq    %rax, %rbx              # m = rowptr[i+1] - rowptr[i]
    leaq    (%r8,%rax,8), %rsi      # p = val + kstart
    leaq    (%rcx,%rax,8), %rax     # q = col + kstart
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator = 0
    vxorpd  %xmm5, %xmm5, %xmm5     # scalar tail accumulator = 0

# ----- 4-wide AVX2 main loop: while (m >= 4) -----
# Entered only with m >= 4, so both 32-byte loads stay inside this row.
.Lvec:
    cmpq    $4, %rbx
    jl      .Ltail
    vmovdqu (%rax), %ymm2           # col[k..k+3]  (four 64-bit indices)
    vpcmpeqd %ymm4, %ymm4, %ymm4    # mask = all ones
    vgatherqpd %ymm4, (%r9,%ymm2,8), %ymm3   # x[col[k..k+3]]
    vmovupd (%rsi), %ymm1           # val[k..k+3]
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rax
    subq    $4, %rbx
    jmp     .Lvec

# ----- scalar remainder loop: while (m > 0), runs 0..3 times -----
.Ltail:
    testq   %rbx, %rbx
    jle     .Lfin
    movq    (%rax), %r12            # col[k]
    vmovsd  (%r9,%r12,8), %xmm3     # x[col[k]]
    vmulsd  (%rsi), %xmm3, %xmm3    # val[k] * x[col[k]]
    vaddsd  %xmm3, %xmm5, %xmm5
    addq    $8, %rsi
    addq    $8, %rax
    subq    $1, %rbx
    jmp     .Ltail

# ----- horizontal reduce + tail, one store per row -----
# ymm0 holds (a0,a1 | a2,a3); result = (a0+a2)+(a1+a3) + tail.
.Lfin:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # (a0+a2, a1+a3)
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1.L = a1+a3
    vaddsd  %xmm1, %xmm0, %xmm0     # (a0+a2) + (a1+a3)
    vaddsd  %xmm5, %xmm0, %xmm0     # fold in scalar remainder
    vmovsd  %xmm0, (%r11)           # y[i] = s  (empty rows store +0.0)

    addq    $8, %r10
    addq    $8, %r11
    decq    %rdi
    jmp     .Lrow

.Ldone:
    vzeroupper                      # safe even if no AVX code ran
    popq    %r12
    popq    %rbx
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
