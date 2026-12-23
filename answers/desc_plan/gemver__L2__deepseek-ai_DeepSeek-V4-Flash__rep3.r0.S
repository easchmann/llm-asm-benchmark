.globl gemver
.text

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x,
#             const double *y, const double *z)
#
# System V: rdi=n, xmm0=alpha, xmm1=beta, rcx=A, r8=u1, r9=v1,
#           stack: u2, v2, w, x, y, z

gemver:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %rbp

    mov    %rdi, %rbp          # n
    vmovapd %xmm0, %xmm12      # alpha
    vmovapd %xmm1, %xmm13      # beta

    # load stack args
    mov    8(%rsp), %r10       # u2
    mov    16(%rsp), %r11      # v2
    mov    24(%rsp), %r12      # w
    mov    32(%rsp), %r13      # x
    mov    40(%rsp), %r14      # y
    mov    48(%rsp), %r15      # z

    # keep A base in a register we won't touch: we'll use rbx? but it's used as counter.
    # Use r12? but w is there. We'll store w temporarily on stack.
    push   %rcx               # save A on stack (or we can store to a local slot)
    mov    %rcx, %rbx         # use rbx as A base

    # But rbx is callee-saved, we will restore later.

    # ---- Phase 1: A += u1*v1^T + u2*v2^T
    xor    %rax, %rax         # i = 0
.Lp1_outer:
    cmp    %rbp, %rax
    jge    .Lp1_done

    movsd  (%r8,%rax,8), %xmm2      # u1[i]
    movsd  (%r10,%rax,8), %xmm3     # u2[i]
    vbroadcastsd %xmm2, %ymm8
    vbroadcastsd %xmm3, %ymm9

    mov    %rax, %rsi
    imul   %rbp, %rsi
    shl    $3, %rsi
    lea    (%rbx,%rsi,1), %rdi      # A_row

    mov    %rbp, %rcx               # vec_lim
    and    $-4, %rcx
    xor    %rdx, %rdx               # j = 0
.Lp1_vec:
    cmp    %rcx, %rdx
    jae    .Lp1_tail

    vmovupd (%r9,%rdx,8), %ymm4
    vmovupd (%r11,%rdx,8), %ymm5
    vmulpd  %ymm8, %ymm4, %ymm6
    vfmadd231pd %ymm9, %ymm5, %ymm6
    vmovupd (%rdi,%rdx,8), %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%rdi,%rdx,8)

    add    $4, %rdx
    jmp    .Lp1_vec
.Lp1_tail:
    cmp    %rbp, %rdx
    jge    .Lp1_next

    movsd  (%r9,%rdx,8), %xmm4
    movsd  (%r11,%rdx,8), %xmm5
    mulsd  %xmm2, %xmm4
    mulsd  %xmm3, %xmm5
    addsd  %xmm5, %xmm4
    addsd  (%rdi,%rdx,8), %xmm4
    movsd  %xmm4, (%rdi,%rdx,8)

    inc    %rdx
    jmp    .Lp1_tail
.Lp1_next:
    inc    %rax
    jmp    .Lp1_outer
.Lp1_done:

    # ---- Phase 2: x = x + beta*A^T*y + z
    # We'll compute columns j separately (vectorized by 4 columns)
    xor    %rcx, %rcx         # j = 0
.Lp2_outer:
    cmp    %rbp, %rcx
    jge    .Lp2_done

    vxorpd %ymm10, %ymm10, %ymm10   # acc = 0
    xor    %rax, %rax               # i = 0
.Lp2_inner:
    cmp    %rbp, %rax
    jge    .Lp2_inner_done

    # address = A[i*n + j]
    mov    %rax, %rsi
    imul   %rbp, %rsi
    add    %rcx, %rsi
    shl    $3, %rsi
    lea    (%rbx,%rsi,1), %rdi

    vbroadcastsd (%r14,%rax,8), %ymm11   # y[i] broadcast
    vmovupd (%rdi), %ymm4
    vfmadd231pd %ymm11, %ymm4, %ymm10

    inc    %rax
    jmp    .Lp2_inner
.Lp2_inner_done:
    # horizontal sum of ymm10 -> xmm
    vextractf128 $1, %ymm10, %xmm11
    vaddpd %xmm11, %xmm10, %xmm10
    vpermilpd $1, %xmm10, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10
    vmovsd %xmm10, %xmm0       # dot

    # x[j] = x[j] + beta*dot + z[j]
    movsd  (%r13,%rcx,8), %xmm1
    vfmadd231sd %xmm13, %xmm0, %xmm1   # x[j] + beta*dot
    addsd  (%r15,%rcx,8), %xmm1
    movsd  %xmm1, (%r13,%rcx,8)

    add    $4, %rcx
    jmp    .Lp2_outer
.Lp2_done:

    # ---- Phase 3: w = w + alpha*A*x
    xor    %rax, %rax         # i = 0
.Lp3_outer:
    cmp    %rbp, %rax
    jge    .Lp3_done

    vxorpd %ymm10, %ymm10, %ymm10
    xor    %rcx, %rcx         # j = 0
.Lp3_inner:
    cmp    %rbp, %rcx
    jge    .Lp3_inner_done

    mov    %rax, %rsi
    imul   %rbp, %rsi
    add    %rcx, %rsi
    shl    $3, %rsi
    lea    (%rbx,%rsi,1), %rdi

    vmovupd (%r13,%rcx,8), %ymm4     # x[j..j+3]
    vmovupd (%rdi), %ymm5             # A[i*n+j..]
    vfmadd231pd %ymm4, %ymm5, %ymm10

    add    $4, %rcx
    jmp    .Lp3_inner
.Lp3_inner_done:
    vextractf128 $1, %ymm10, %xmm11
    vaddpd %xmm11, %xmm10, %xmm10
    vpermilpd $1, %xmm10, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10

    # w[i] += alpha * sum
    movsd  (%r12,%rax,8), %xmm0
    vfmadd231sd %xmm12, %xmm10, %xmm0
    movsd  %xmm0, (%r12,%rax,8)

    inc    %rax
    jmp    .Lp3_outer
.Lp3_done:

    # restore registers
    pop    %rcx              # discard saved A (we used rbx)
    pop    %rbp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret
