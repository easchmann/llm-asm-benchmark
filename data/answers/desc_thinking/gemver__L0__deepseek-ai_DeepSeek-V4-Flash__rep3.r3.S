.globl gemver
.text

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)

gemver:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp              # align stack to 16 bytes

    # After 6 pushes + 8 = 56 bytes, stack offsets for args 7–12:
    # At entry, rsp was 8 mod 16; after pushes+sub, rsp is 0 mod 16.
    # Original stack layout (before pushes):
    #   [rsp]      = return address
    #   [rsp+8]    = w
    #   [rsp+16]   = x
    #   [rsp+24]   = y
    #   [rsp+32]   = z
    # After 6 pushes (48 bytes) + sub 8 = total 56 bytes:
    #   [rsp]      = padding
    #   [rsp+8]    = r15
    #   [rsp+16]   = r14
    #   [rsp+24]   = r13
    #   [rsp+32]   = r12
    #   [rsp+40]   = rbp
    #   [rsp+48]   = rbx
    #   [rsp+56]   = return address
    #   [rsp+64]   = w
    #   [rsp+72]   = x
    #   [rsp+80]   = y
    #   [rsp+88]   = z

    mov    %rdi, %rbp            # n
    mov    %rsi, %r12            # A
    mov    %rdx, %r13            # u1
    mov    %rcx, %r14            # v1
    mov    %r8,  %r15            # u2
    mov    %r9,  %rbx            # v2

    # Load w, x, y, z from stack
    mov    64(%rsp), %r8         # w
    mov    72(%rsp), %r9         # x
    mov    80(%rsp), %r10        # y
    mov    88(%rsp), %r11        # z

    # Phase 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    xor    %rax, %rax            # i = 0
.L1_outer:
    cmp    %rbp, %rax
    jge    .L1_done

    movsd  (%r13,%rax,8), %xmm2  # u1[i]
    movsd  (%r15,%rax,8), %xmm3  # u2[i]
    vbroadcastsd %xmm2, %ymm4
    vbroadcastsd %xmm3, %ymm5

    mov    %rbp, %rcx
    imul   %rax, %rcx
    lea    (%r12,%rcx,8), %rcx   # A[i*n]

    xor    %rsi, %rsi            # j = 0
.L1_inner:
    lea    4(%rsi), %rdx
    cmp    %rdx, %rbp
    jl     .L1_inner_done

    vmovupd (%r14,%rsi,8), %ymm6    # v1[j..j+3]
    vmovupd (%rbx,%rsi,8), %ymm7    # v2[j..j+3]

    vmulpd  %ymm4, %ymm6, %ymm8
    vmulpd  %ymm5, %ymm7, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm8

    vmovupd (%rcx,%rsi,8), %ymm10
    vaddpd  %ymm10, %ymm8, %ymm8
    vmovupd %ymm8, (%rcx,%rsi,8)

    add    $4, %rsi
    jmp    .L1_inner
.L1_inner_done:
    cmp    %rbp, %rsi
    jge    .L1_next_i
.L1_scalar:
    movsd  (%r14,%rsi,8), %xmm6   # v1[j]
    movsd  (%rbx,%rsi,8), %xmm7   # v2[j]
    mulsd  %xmm2, %xmm6           # u1[i]*v1[j]
    mulsd  %xmm3, %xmm7           # u2[i]*v2[j]
    addsd  %xmm7, %xmm6
    addsd  (%rcx,%rsi,8), %xmm6   # + A[i*n+j]
    movsd  %xmm6, (%rcx,%rsi,8)
    inc    %rsi
    cmp    %rbp, %rsi
    jl     .L1_scalar
.L1_next_i:
    inc    %rax
    jmp    .L1_outer
.L1_done:

    # Phase 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    xor    %rax, %rax            # i = 0
.L2_outer:
    cmp    %rbp, %rax
    jge    .L2_done

    xorpd  %xmm2, %xmm2          # sum = 0.0
    xor    %rsi, %rsi            # j = 0
.L2_inner:
    cmp    %rbp, %rsi
    jge    .L2_inner_done

    mov    %rbp, %rdx
    imul   %rsi, %rdx
    add    %rax, %rdx
    movsd  (%r12,%rdx,8), %xmm3  # A[j*n+i]
    movsd  (%r10,%rsi,8), %xmm4  # y[j]
    mulsd  %xmm4, %xmm3
    addsd  %xmm3, %xmm2

    inc    %rsi
    jmp    .L2_inner
.L2_inner_done:
    mulsd  %xmm1, %xmm2          # beta * sum
    addsd  (%r9,%rax,8), %xmm2   # + x[i]
    movsd  %xmm2, (%r9,%rax,8)

    inc    %rax
    jmp    .L2_outer
.L2_done:

    # Phase 3: x[i] += z[i]
    xor    %rax, %rax
.L3_loop:
    cmp    %rbp, %rax
    jge    .L3_done
    movsd  (%r11,%rax,8), %xmm2   # z[i]
    addsd  (%r9,%rax,8), %xmm2    # x[i] + z[i]
    movsd  %xmm2, (%r9,%rax,8)
    inc    %rax
    jmp    .L3_loop
.L3_done:

    # Phase 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    xor    %rax, %rax            # i = 0
.L4_outer:
    cmp    %rbp, %rax
    jge    .L4_done

    xorpd  %xmm2, %xmm2          # sum = 0.0
    mov    %rbp, %rcx
    imul   %rax, %rcx
    lea    (%r12,%rcx,8), %rcx   # A[i*n]

    xor    %rsi, %rsi            # j = 0
.L4_inner:
    cmp    %rbp, %rsi
    jge    .L4_inner_done
    movsd  (%rcx,%rsi,8), %xmm3  # A[i*n+j]
    movsd  (%r9,%rsi,8), %xmm4   # x[j]
    mulsd  %xmm4, %xmm3
    addsd  %xmm3, %xmm2

    inc    %rsi
    jmp    .L4_inner
.L4_inner_done:
    mulsd  %xmm0, %xmm2          # alpha * sum
    addsd  (%r8,%rax,8), %xmm2   # + w[i]
    movsd  %xmm2, (%r8,%rax,8)

    inc    %rax
    jmp    .L4_outer
.L4_done:

    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
