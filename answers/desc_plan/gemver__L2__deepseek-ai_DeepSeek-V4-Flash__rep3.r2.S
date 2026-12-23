.globl gemver
.text

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x,
#             const double *y, const double *z)
#
# System V: rdi=n, xmm0=alpha, xmm1=beta, rcx=A, r8=u1, r9=v1,
#           stack (from entry): u2 at rsp+8, v2 at rsp+16, w at rsp+24,
#           x at rsp+32, y at rsp+40, z at rsp+48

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

    # Load stack args. After 6 pushes, offsets increase by 48.
    # Original rsp+8  -> now rsp+56
    # Original rsp+16 -> now rsp+64
    # Original rsp+24 -> now rsp+72
    # Original rsp+32 -> now rsp+80
    # Original rsp+40 -> now rsp+88
    # Original rsp+48 -> now rsp+96
    mov    56(%rsp), %r10      # u2
    mov    64(%rsp), %r11      # v2
    mov    72(%rsp), %r12      # w
    mov    80(%rsp), %r13      # x
    mov    88(%rsp), %r14      # y
    mov    96(%rsp), %r15      # z

    mov    %rcx, %rbx          # A base

    test   %rbp, %rbp
    jle    .Ldone

    # ---- Phase 1: A += u1*v1^T + u2*v2^T
    xor    %rax, %rax          # i = 0
.Lp1_outer:
    cmp    %rbp, %rax
    jge    .Lp1_done

    movsd  (%r8,%rax,8), %xmm2      # u1[i]
    movsd  (%r10,%rax,8), %xmm3     # u2[i]
    vbroadcastsd %xmm2, %ymm8
    vbroadcastsd %xmm3, %ymm9

    # A_row = A + i*n*8
    mov    %rax, %rsi
    imul   %rbp, %rsi
    shl    $3, %rsi
    lea    (%rbx,%rsi,1), %rdi

    xor    %rdx, %rdx          # j = 0

.Lp1_vec:
    # check if j+4 <= n
    lea    4(%rdx), %rcx
    cmp    %rbp, %rcx
    jg     .Lp1_tail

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
    # For each column j (scalar, due to vectorization complexity with dot products)
    xor    %rcx, %rcx          # j = 0
.Lp2_outer:
    cmp    %rbp, %rcx
    jge    .Lp2_done

    vxorpd %ymm10, %ymm10, %ymm10   # acc = 0
    xor    %rax, %rax               # i = 0
.Lp2_inner:
    cmp    %rbp, %rax
    jge    .Lp2_inner_done

    # addr = A[i*n + j]
    mov    %rax, %rsi
    imul   %rbp, %rsi
    add    %rcx, %rsi
    shl    $3, %rsi
    lea    (%rbx,%rsi,1), %rdi

    vmovsd (%r14,%rax,8), %xmm11
    vbroadcastsd %xmm11, %ymm11
    vmovupd (%rdi), %ymm4
    vfmadd231pd %ymm11, %ymm4, %ymm10

    inc    %rax
    jmp    .Lp2_inner
.Lp2_inner_done:
    # horizontal sum ymm10 -> xmm10
    vextractf128 $1, %ymm10, %xmm11
    vaddpd %xmm11, %xmm10, %xmm10
    vpermilpd $1, %xmm10, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10

    # x[j] = x[j] + beta*dot + z[j]
    movsd  (%r13,%rcx,8), %xmm0
    vfmadd231sd %xmm13, %xmm10, %xmm0   # x[j] + beta*dot
    addsd  (%r15,%rcx,8), %xmm0
    movsd  %xmm0, (%r13,%rcx,8)

    inc    %rcx
    jmp    .Lp2_outer
.Lp2_done:

    # ---- Phase 3: w = w + alpha*A*x
    xor    %rax, %rax          # i = 0
.Lp3_outer:
    cmp    %rbp, %rax
    jge    .Lp3_done

    vxorpd %ymm10, %ymm10, %ymm10
    xor    %rcx, %rcx          # j = 0
.Lp3_inner:
    cmp    %rbp, %rcx
    jge    .Lp3_inner_done

    # addr = A[i*n + j]
    mov    %rax, %rsi
    imul   %rbp, %rsi
    add    %rcx, %rsi
    shl    $3, %rsi
    lea    (%rbx,%rsi,1), %rdi

    vmovsd (%r13,%rcx,8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    vmovupd (%rdi), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm10

    inc    %rcx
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

.Ldone:
    pop    %rbp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

.size gemver, .-gemver
