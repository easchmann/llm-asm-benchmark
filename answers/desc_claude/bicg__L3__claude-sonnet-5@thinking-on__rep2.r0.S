# bicg.S
# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
#
# s[j] = sum_i A[i*m+j] * r[i]      (s has m elements)
# q[i] = sum_j A[i*m+j] * p[j]      (q has n elements)
#
# SysV AMD64 arguments:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   7th arg (r) passed on stack

    .text
    .globl bicg
    .type bicg, @function

bicg:
    push %r12
    push %r13
    push %r14
    push %r15

    # Load 7th argument (r pointer) from stack.
    # After 4 pushes (32 bytes) + return address (8 bytes) = 40.
    mov 40(%rsp), %r15          # r15 = r (vector), advances each outer iter

    # m4 = m & ~3  (largest multiple of 4 <= m)
    mov  %rdi, %r13
    and  $-4, %r13

    # stride_bytes = m * 8
    lea  (,%rdi,8), %r14

    #-------------------------------------------------
    # Zero out s[0 .. m-1]
    #-------------------------------------------------
    vxorpd %ymm0, %ymm0, %ymm0
    xor    %r12d, %r12d

zero_vec_loop:
    cmp    %r13, %r12
    jge    zero_scalar_loop
    vmovupd %ymm0, (%rcx,%r12,8)
    add    $4, %r12
    jmp    zero_vec_loop

zero_scalar_loop:
    cmp    %rdi, %r12
    jge    zero_done
    movq   $0, (%rcx,%r12,8)
    inc    %r12
    jmp    zero_scalar_loop

zero_done:

    #-------------------------------------------------
    # Outer loop over rows i = 0 .. n-1
    #   rdx = pointer to start of current row of A
    #   r8  = pointer to q[i]
    #   r15 = pointer to r[i]
    #-------------------------------------------------
outer_loop:
    test   %rsi, %rsi
    jz     outer_done

    vbroadcastsd (%r15), %ymm3      # ymm3 = r[i] broadcast

    xor    %r12d, %r12d             # idx = 0
    vxorpd %ymm2, %ymm2, %ymm2      # dot accumulator (vector) = 0

inner_vec_loop:
    cmp    %r13, %r12
    jge    inner_scalar_prep

    vmovupd (%rdx,%r12,8), %ymm0    # A[i][idx..idx+3]
    vmovupd (%rcx,%r12,8), %ymm1    # s[idx..idx+3]
    vmovupd (%r9,%r12,8),  %ymm4    # p[idx..idx+3]

    vmulpd  %ymm3, %ymm0, %ymm5     # ymm5 = A * r[i]
    vaddpd  %ymm5, %ymm1, %ymm1     # s += A * r[i]
    vmovupd %ymm1, (%rcx,%r12,8)    # store back s

    vmulpd  %ymm4, %ymm0, %ymm6     # ymm6 = A * p
    vaddpd  %ymm6, %ymm2, %ymm2     # dot += A * p

    add    $4, %r12
    jmp    inner_vec_loop

inner_scalar_prep:
    vxorpd %xmm7, %xmm7, %xmm7      # scalar remainder dot accumulator = 0

inner_scalar_loop:
    cmp    %rdi, %r12
    jge    inner_done

    movsd  (%rdx,%r12,8), %xmm0     # a = A[i][idx]
    movsd  (%rcx,%r12,8), %xmm1     # sv = s[idx]
    movsd  (%r9,%r12,8),  %xmm4     # pv = p[idx]
    movapd %xmm0, %xmm5             # copy of a

    mulsd  %xmm3, %xmm0             # a * r[i]   (xmm3 low64 == r[i])
    addsd  %xmm0, %xmm1             # sv += a*r[i]
    movsd  %xmm1, (%rcx,%r12,8)     # store back s

    mulsd  %xmm4, %xmm5             # a * pv
    addsd  %xmm5, %xmm7             # dot_extra += a*pv

    inc    %r12
    jmp    inner_scalar_loop

inner_done:
    # Horizontal sum of ymm2 (4 doubles) into xmm2 low64
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    addsd  %xmm7, %xmm2             # add scalar remainder
    movsd  %xmm2, (%r8)             # q[i] = result

    add    $8, %r8                  # advance q pointer
    add    $8, %r15                 # advance r pointer
    add    %r14, %rdx               # advance to next row of A
    dec    %rsi
    jmp    outer_loop

outer_done:
    vzeroupper

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

    .size bicg, .-bicg
