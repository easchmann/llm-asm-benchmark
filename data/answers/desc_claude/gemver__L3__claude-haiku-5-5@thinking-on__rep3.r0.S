# gemver: x86-64 GNU as (AT&T), System V ABI, AVX/AVX2 (no FMA, no AVX-512)
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# Phase 2: x[i] += beta * sum_j A[j][i]*y[j]; then x[i] += z[i]
# Phase 3: w[i] += alpha * sum_j A[i][j]*x[j]

    .text
    .globl gemver
    .type  gemver, @function

gemver:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Stack arguments (after 6 pushes):
    #   w = 56(%rsp), x = 64(%rsp), y = 72(%rsp), z = 80(%rsp)

    test %rdi, %rdi
    jle  .Lexit

    vmovapd %xmm0, %xmm14             # xmm14 = alpha
    vmovapd %xmm1, %xmm15             # xmm15 = beta
    lea     (,%rdi,8), %r14           # r14 = row stride in bytes (n*8)

    # ---------------- Phase 1: rank-2 update of A ----------------
    mov  %rsi, %r13                   # r13 = row pointer
    xor  %r11d, %r11d                 # r11 = i
.Lp1_row:
    vbroadcastsd (%rdx,%r11,8), %ymm0 # t1 = u1[i]
    vbroadcastsd (%r8,%r11,8),  %ymm1 # t2 = u2[i]
    xor  %eax, %eax                   # rax = j
    lea  -3(%rdi), %r10               # vector loop runs while j < n-3
.Lp1_vec:
    cmp  %r10, %rax
    jge  .Lp1_tail
    vmovupd (%r13,%rax,8), %ymm2      # A[i][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm3      # v1[j..j+3]
    vmulpd  %ymm0, %ymm3, %ymm3       # t1*v1
    vaddpd  %ymm3, %ymm2, %ymm2       # A + t1*v1
    vmovupd (%r9,%rax,8), %ymm4       # v2[j..j+3]
    vmulpd  %ymm1, %ymm4, %ymm4       # t2*v2
    vaddpd  %ymm4, %ymm2, %ymm2       # + t2*v2
    vmovupd %ymm2, (%r13,%rax,8)
    add  $4, %rax
    jmp  .Lp1_vec
.Lp1_tail:
    cmp  %rdi, %rax
    jge  .Lp1_rowend
    vmovsd (%r13,%rax,8), %xmm2
    vmovsd (%rcx,%rax,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd (%r9,%rax,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    vmovsd %xmm2, (%r13,%rax,8)
    inc  %rax
    jmp  .Lp1_tail
.Lp1_rowend:
    add  %r14, %r13
    inc  %r11
    cmp  %rdi, %r11
    jl   .Lp1_row

    # ---------------- Phase 2: x += beta * A^T * y ----------------
    mov  64(%rsp), %r12               # r12 = x
    mov  72(%rsp), %r15               # r15 = y
    mov  %rsi, %r13                   # r13 = row pointer (row j)
    xor  %r11d, %r11d                 # r11 = j
.Lp2_row:
    vmovsd   (%r15,%r11,8), %xmm0     # y[j]
    vmulsd   %xmm15, %xmm0, %xmm0     # s = beta*y[j]
    vbroadcastsd %xmm0, %ymm0         # broadcast s (AVX2)
    xor  %eax, %eax                   # rax = i
    lea  -3(%rdi), %r10
.Lp2_vec:
    cmp  %r10, %rax
    jge  .Lp2_tail
    vmovupd (%r13,%rax,8), %ymm1      # A[j][i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1       # A*s
    vmovupd (%r12,%rax,8), %ymm2      # x[i..i+3]
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%rax,8)
    add  $4, %rax
    jmp  .Lp2_vec
.Lp2_tail:
    cmp  %rdi, %rax
    jge  .Lp2_rowend
    vmovsd (%r13,%rax,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r12,%rax,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r12,%rax,8)
    inc  %rax
    jmp  .Lp2_tail
.Lp2_rowend:
    add  %r14, %r13
    inc  %r11
    cmp  %rdi, %r11
    jl   .Lp2_row

    # x[i] += z[i]
    mov  80(%rsp), %rbx               # rbx = z
    xor  %eax, %eax
.Lz_loop:
    cmp  %rdi, %rax
    jge  .Lz_end
    vmovsd (%r12,%rax,8), %xmm0
    vaddsd (%rbx,%rax,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r12,%rax,8)
    inc  %rax
    jmp  .Lz_loop
.Lz_end:

    # ---------------- Phase 3: w += alpha * A * x ----------------
    mov  56(%rsp), %rbp               # rbp = w
    mov  %rsi, %r13                   # r13 = row pointer (row i)
    xor  %r11d, %r11d                 # r11 = i
.Lp3_row:
    vxorpd %ymm3, %ymm3, %ymm3        # vector accumulator
    xor  %eax, %eax                   # rax = j
    lea  -3(%rdi), %r10
.Lp3_vec:
    cmp  %r10, %rax
    jge  .Lp3_red
    vmovupd (%r13,%rax,8), %ymm1      # A[i][j..j+3]
    vmovupd (%r12,%rax,8), %ymm2      # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm3, %ymm3
    add  $4, %rax
    jmp  .Lp3_vec
.Lp3_red:
    vextractf128 $1, %ymm3, %xmm1
    vaddpd  %xmm1, %xmm3, %xmm3       # lanes: [a0+a2, a1+a3]
    vunpckhpd %xmm3, %xmm3, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3       # scalar sum in xmm3[0]
.Lp3_tail:
    cmp  %rdi, %rax
    jge  .Lp3_fin
    vmovsd (%r13,%rax,8), %xmm1
    vmulsd (%r12,%rax,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    inc  %rax
    jmp  .Lp3_tail
.Lp3_fin:
    vmulsd  %xmm14, %xmm3, %xmm3      # alpha * dot
    vaddsd  (%rbp,%r11,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rbp,%r11,8)
    add  %r14, %r13
    inc  %r11
    cmp  %rdi, %r11
    jl   .Lp3_row

.Lexit:
    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
