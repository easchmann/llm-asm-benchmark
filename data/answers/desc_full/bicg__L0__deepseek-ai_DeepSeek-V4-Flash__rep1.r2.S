    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, (rsp+8) = r

bicg:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r15          # m
    mov    %rsi, %r14          # n
    mov    %rdx, %rbx          # A
    mov    %rcx, %r12          # s
    mov    %r8,  %r13          # q
    mov    16(%rbp), %r10      # r

    # --- Initialize s[i] = 0.0 for i = 0..m-1 ---
    xor    %eax, %eax          # i = 0
    test   %r15, %r15
    jle    .Linit_done

    # Vectorized init: 4 doubles at a time
    mov    %r15, %rcx
    shr    $2, %rcx
    test   %rcx, %rcx
    je     .Linit_scalar

    vxorpd %ymm0, %ymm0, %ymm0
    xor    %edx, %edx
.Linit_vec:
    vmovupd %ymm0, (%r12,%rdx,8)
    add    $4, %rdx
    dec    %rcx
    jnz    .Linit_vec

.Linit_scalar:
    cmp    %rdx, %r15
    je     .Linit_done
    vxorpd %xmm1, %xmm1, %xmm1
.Linit_loop:
    movsd  %xmm1, (%r12,%rdx,8)
    inc    %rdx
    cmp    %rdx, %r15
    jne    .Linit_loop
.Linit_done:

    # --- Outer loop over n: i = 0 .. n-1 ---
    xor    %eax, %eax          # i = 0
    test   %r14, %r14
    jle    .Ldone

.Louter:
    # rcx = i*m
    mov    %rax, %rcx
    imul   %r15, %rcx

    # q[i] = 0.0
    vxorpd %xmm5, %xmm5, %xmm5
    movsd  %xmm5, (%r13,%rax,8)

    # r[i] broadcast
    vbroadcastsd (%r10,%rax,8), %ymm4

    # --- Inner loop over j = 0..m-1 (vectorized) ---
    xor    %edx, %edx          # j = 0
    mov    %r15, %r11
    shr    $2, %r11            # m/4
    test   %r11, %r11
    je     .Lin_scalar

.Lin_vec:
    vmovupd (%rbx,%rcx,8), %ymm0   # A[i*m + j..j+3]
    vmovupd (%r9,%rdx,8), %ymm1    # p[j..j+3]
    vmovupd (%r12,%rdx,8), %ymm2   # s[j..j+3]

    vmulpd  %ymm4, %ymm0, %ymm3    # r[i] * A
    vaddpd  %ymm3, %ymm2, %ymm2    # s[j] + r[i]*A
    vmovupd %ymm2, (%r12,%rdx,8)

    vmulpd  %ymm0, %ymm1, %ymm1    # A * p[j]
    vaddpd  %ymm1, %ymm5, %ymm5    # accumulate q[i]

    add    $4, %rdx
    add    $4, %rcx
    dec    %r11
    jnz    .Lin_vec

.Lin_scalar:
    cmp    %rdx, %r15
    je     .Lin_done

    # scalar remaining elements
.Lin_tail:
    movsd  (%rbx,%rcx,8), %xmm0    # A[i*m + j]
    movsd  (%r9,%rdx,8), %xmm1     # p[j]
    movsd  (%r12,%rdx,8), %xmm2    # s[j]

    vmovddup %xmm4, %xmm3          # r[i] (broadcast single)
    mulsd  %xmm3, %xmm0            # r[i] * A
    addsd  %xmm0, %xmm2            # s[j] + r[i]*A
    movsd  %xmm2, (%r12,%rdx,8)

    movsd  (%rbx,%rcx,8), %xmm0    # A[i*m + j] (reload)
    mulsd  %xmm1, %xmm0            # A * p[j]
    addsd  %xmm0, %xmm5            # q[i] += A*p[j]

    inc    %rdx
    inc    %rcx
    cmp    %rdx, %r15
    jne    .Lin_tail

.Lin_done:
    vmovsd %xmm5, (%r13,%rax,8)    # store q[i]

    inc    %rax
    cmp    %rax, %r14
    jne    .Louter

.Ldone:
    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
.size bicg, .-bicg
