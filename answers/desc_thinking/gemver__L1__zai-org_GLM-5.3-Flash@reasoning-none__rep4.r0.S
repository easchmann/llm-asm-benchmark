# gemver() -- x86-64 System V, GNU assembler (AT&T syntax)
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Register args:  %rdi=n  %xmm0=alpha  %xmm1=beta  %rsi=A
#                 %rdx=u1 %rcx=v1     %r8=u2      %r9=v2
# Stack args (relative to %rsp at entry, after return address):
#                 8(%rsp)=w 16(%rsp)=x 24(%rsp)=y 32(%rsp)=z
#
# Phases:
#   1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]          (row-major, SIMD + scalar tail)
#   2) x[i]    += beta * sum_j A[j][i]*y[j]          (column-blocked, exact j ordering)
#   3) x[i]    += z[i]                               (fused into phase 2's update)
#   4) w[i]    += alpha * sum_j A[i][j]*x[j]         (row-major dot products)
#
# Stack frame: 16 KB column accumulator (2048 doubles) + 8 B slot for beta.

    .text
    .p2align 4
    .globl gemver
    .type  gemver, @function

gemver:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $16392, %rsp             # acc[2048] (16384 B) + beta spill (8 B)

    movq  %rdi, %rbx               # rbx = n (persists)
    movq  %rsi, %rdi               # rdi = A base (persists)
    movq  %rsi, %rbp               # rbp = A row cursor (phase 1)
    movq  %rdx, %r12               # r12 = u1
    movq  %rcx, %r13               # r13 = v1 (base)
    movq  %r8,  %r14               # r14 = u2
    movq  %r9,  %r15               # r15 = v2 (base)
    vmovapd %xmm0, %xmm14          # xmm14 = alpha (persists)
    vmovsd  %xmm1, 16384(%rsp)     # stash beta
    vbroadcastsd 16384(%rsp), %ymm15   # ymm15 = beta[0..3] (persists)

# ---------------- phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ----------------
    movq  %rbx, %rdx
    shlq  $3, %rdx                 # rdx = n*8 (row stride, persists through phase 2)
    movq  %rbx, %rsi               # row counter
.Lp1_row:
    vbroadcastsd (%r12), %ymm0     # u1[i]
    vbroadcastsd (%r14), %ymm1     # u2[i]
    movq  %rbp, %r8                # &A[i][0]
    movq  %r13, %r9                # v1
    movq  %r15, %r10               # v2
    movq  %rbx, %r11
    shrq  $2, %r11                 # vector iterations = n/4
    jz    .Lp1_tail
.Lp1_vec:
    vmovupd (%r8), %ymm2           # A[i][j..j+3]
    vmulpd  (%r9), %ymm0, %ymm3    # u1[i]*v1[j..]
    vaddpd  %ymm3, %ymm2, %ymm2    # A + ...
    vmulpd  (%r10), %ymm1, %ymm3   # u2[i]*v2[j..]
    vaddpd  %ymm3, %ymm2, %ymm2    # ... + ...
    vmovupd %ymm2, (%r8)
    addq  $32, %r8
    addq  $32, %r9
    addq  $32, %r10
    decq  %r11
    jnz   .Lp1_vec
.Lp1_tail:
    movq  %rbx, %r11
    andq  $3, %r11
    jz    .Lp1_next
.Lp1_sca:
    vmovsd (%r8), %xmm2
    vmulsd (%r9), %xmm0, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmulsd (%r10), %xmm1, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r8)
    addq  $8, %r8
    addq  $8, %r9
    addq  $8, %r10
    decq  %r11
    jnz   .Lp1_sca
.Lp1_next:
    addq  %rdx, %rbp               # next A row
    addq  $8, %r12                 # u1++
    addq  $8, %r14                 # u2++
    decq  %rsi
    jnz   .Lp1_row

# ------------- phase 2 & 3: x[i] += beta*sum_j A[j][i]*y[j]; x[i] += z[i] -------------
# Blocked over columns (blocks of up to 2048 columns, accumulator on the stack)
# so A is streamed row-major with unit stride while each column's sum keeps
# its sequential j order.  z is folded into the final (per-block) update; since
# each x[i] is only touched once there, the per-element operation order
# (x + beta*sum, then + z) exactly matches the sequential reference.
    xorq  %r12, %r12               # r12 = i0 (block start column) = 0
.Lp2_block:
    movq  %rbx, %rax
    subq  %r12, %rax               # n - i0
    movq  $2048, %r14
    cmpq  %r14, %rax
    jae   .Lp2_bc                  # >= 2048 -> full block
    movq  %rax, %r14               # else bc = n - i0
.Lp2_bc:
    # acc[0..bc) = 0
    movq  %rsp, %rsi
    movq  %r14, %rcx
    xorl  %eax, %eax
.Lp2_clr:
    movq  %rax, (%rsi)
    addq  $8, %rsi
    decq  %rcx
    jnz   .Lp2_clr

    leaq  (%rdi,%r12,8), %r8       # &A[0][i0]
    movq  16464(%rsp), %r15        # r15 = y
    movq  %rbx, %r10               # row counter
.Lp2_row:
    vbroadcastsd (%r15), %ymm0     # y[j]
    movq  %rsp, %r9                # acc pointer
    movq  %r14, %rax
    shrq  $2, %rax
    jz    .Lp2_sca
.Lp2_vec:
    vmovupd (%r8), %ymm1           # A[j][i0+k .. i0+k+3]
    vmulpd  %ymm0, %ymm1, %ymm1    # * y[j]
    vaddpd  (%r9), %ymm1, %ymm1    # += acc[k]
    vmovupd %ymm1, (%r9)
    addq  $32, %r8
    addq  $32, %r9
    decq  %rax
    jnz   .Lp2_vec
.Lp2_sca:
    movq  %r14, %rax
    andq  $3, %rax
    jz    .Lp2_rowend
.Lp2_sca1:
    vmovsd (%r8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r9), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r9)
    addq  $8, %r8
    addq  $8, %r9
    decq  %rax
    jnz   .Lp2_sca1
.Lp2_rowend:
    addq  $8, %r15                 # y++
    addq  %rdx, %r8                # &A[j+1][i0]
    decq  %r10
    jnz   .Lp2_row

    # x[i0+k] += beta*acc[k] + z[i0+k]
    movq  16456(%rsp), %r8         # x base
    leaq  (%r8,%r12,8), %r8        # &x[i0]
    movq  16472(%rsp), %r9         # z base
    leaq  (%r9,%r12,8), %r9        # &z[i0]
    movq  %rsp, %rcx               # acc
    movq  %r14, %rax
    shrq  $2, %rax
    jz    .Lp2_fsc
.Lp2_fvec:
    vmovupd (%rcx), %ymm1          # acc
    vmulpd  %ymm15, %ymm1, %ymm1   # beta*acc
    vaddpd  (%r8), %ymm1, %ymm1    # x + beta*acc
    vaddpd  (%r9), %ymm1, %ymm1    # + z
    vmovupd %ymm1, (%r8)
    addq  $32, %rcx
    addq  $32, %r8
    addq  $32, %r9
    decq  %rax
    jnz   .Lp2_fvec
.Lp2_fsc:
    movq  %r14, %rax
    andq  $3, %rax
    jz    .Lp2_fend
.Lp2_fsc1:
    vmovsd (%rcx), %xmm1
    vmulsd %xmm15, %xmm1, %xmm1
    vaddsd (%r8), %xmm1, %xmm1
    vaddsd (%r9), %xmm1, %xmm1
    vmovsd %xmm1, (%r8)
    addq  $8, %rcx
    addq  $8, %r8
    addq  $8, %r9
    decq  %rax
    jnz   .Lp2_fsc1
.Lp2_fend:
    addq  %r14, %r12               # i0 += bc
    cmpq  %rbx, %r12
    jb    .Lp2_block

# ---------------- phase 4: w[i] += alpha * sum_j A[i][j]*x[j] ----------------
    movq  %rbx, %rcx
    shlq  $3, %rcx                 # rcx = n*8 stride
    movq  %rdi, %rbp               # rbp = &A[i][0]
    movq  16456(%rsp), %r12        # r12 = x
    movq  16448(%rsp), %r11        # r11 = w
    movq  %rbx, %r15               # row counter
.Lp4_row:
    vxorpd %ymm0, %ymm0, %ymm0     # partial sums (16-wide main loop)
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm8, %ymm8, %ymm8     # partial sum (4-wide secondary loop)
    vxorpd %xmm10, %xmm10, %xmm10  # partial sum (scalar tail)
    movq  %rbp, %r8
    movq  %r12, %r9
    movq  %rbx, %rax
    shrq  $4, %rax
    jz    .Lp4_t4
.Lp4_main:
    vmovupd   (%r9), %ymm4         # x[j..j+3]
    vmulpd    (%r8), %ymm4, %ymm4  # * A[i][j..]
    vaddpd    %ymm4, %ymm0, %ymm0
    vmovupd  32(%r9), %ymm5
    vmulpd   32(%r8), %ymm5, %ymm5
    vaddpd    %ymm5, %ymm1, %ymm1
    vmovupd  64(%r9), %ymm6
    vmulpd   64(%r8), %ymm6, %ymm6
    vaddpd    %ymm6, %ymm2, %ymm2
    vmovupd  96(%r9), %ymm7
    vmulpd   96(%r8), %ymm7, %ymm7
    vaddpd    %ymm7, %ymm3, %ymm3
    addq  $128, %r8
    addq  $128, %r9
    decq  %rax
    jnz   .Lp4_main
.Lp4_t4:
    movq  %rbx, %r13
    andq  $15, %r13
    shrq  $2, %r13
    jz    .Lp4_sca
.Lp4_t41:
    vmovupd (%r9), %ymm9
    vmulpd  (%r8), %ymm9, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm8
    addq  $32, %r8
    addq  $32, %r9
    decq  %r13
    jnz   .Lp4_t41
.Lp4_sca:
    movq  %rbx, %rdx
    andq  $3, %rdx
    jz    .Lp4_red
.Lp4_sca1:
    vmovsd  (%r9), %xmm9
    vmulsd  (%r8), %xmm9, %xmm9
    vaddsd  %xmm9, %xmm10, %xmm10
    addq  $8, %r8
    addq  $8, %r9
    decq  %rdx
    jnz   .Lp4_sca1
.Lp4_red:
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm8, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0     # total sum
    vaddsd %xmm10, %xmm0, %xmm0
    vmulsd %xmm14, %xmm0, %xmm0    # alpha * sum
    vmovsd (%r11), %xmm1           # w[i]
    vaddsd %xmm0, %xmm1, %xmm1     # w[i] + alpha*sum
    vmovsd %xmm1, (%r11)
    addq  %rcx, %rbp               # next A row
    addq  $8, %r11                 # w++
    decq  %r15
    jnz   .Lp4_row

    vzeroupper
    addq  $16392, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
