    .text
    .globl bicg

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r

bicg:
    # Load r pointer
    movq    8(%rsp), %r10        # r10 = r

    # Save callee-saved registers (none used, but keep stack aligned)
    # (we will not use any callee-saved registers, so no push/pop needed)

    # Zero out s[0..m-1]
    xorl    %eax, %eax           # j = 0
    movq    %rdi, %r11           # r11 = m
    shrq    $2, %r11             # r11 = (m >> 2) * 4 = m & ~3
    shlq    $2, %r11             # r11 = m & ~3

    # Vector zeroing of s
    vxorps  %ymm0, %ymm0, %ymm0  # zero vector
    cmpq    $4, %rdi
    jl      .clear_scalar_s      # if m < 4 skip vector part

    xorl    %eax, %eax
.L_clear_vec:
    cmpq    %r11, %rax
    jge     .clear_scalar_s
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .L_clear_vec

.clear_scalar_s:
    # scalar zeroing
    cmpq    %rdi, %rax
    jge     .clear_done
.L_clear_scalar_loop:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L_clear_scalar_loop
.clear_done:

    # Prepare for main loop
    xorl    %eax, %eax           # row index i = 0
    movq    %rsi, %r12           # r12 = n (save original n for outer loop)
    # rdx = A pointer (current row)
    # r10 = r pointer
    # r8 = q pointer

.L_row_loop:
    cmpq    %r12, %rax           # while i < n
    jge     .done

    # Clear ymm2 (dot product accumulator)
    vxorpd  %ymm2, %ymm2, %ymm2

    # Broadcast r[i] into ymm3
    vbroadcastsd (%r10), %ymm3

    # j = 0
    xorl    %ecx, %ecx           # j = 0

    # Vector part (j < m & ~3)
    cmpq    $4, %rdi
    jl      .scalar_part

.L_vec_loop:
    cmpq    %r11, %rcx
    jge     .scalar_part

    # Load A[j..j+3] and p[j..j+3]
    vmovupd (%rdx,%rcx,8), %ymm4    # A[j..j+3]
    vmovupd (%r9,%rcx,8), %ymm5     # p[j..j+3]

    # ymm2 += A * p
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    # s[j..j+3] += A * r[i]
    vmulpd  %ymm4, %ymm3, %ymm6
    vmovupd (%rcx,%r15,8), %ymm7   # load s[j..j+3]  (r15 = s pointer)
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%r15,8)   # store back

    addq    $4, %rcx
    jmp     .L_vec_loop

.scalar_part:
    # scalar tail
    cmpq    %rdi, %rcx
    jge     .reduce

.L_scalar_loop:
    # load A[j], p[j], r[i] (already in ymm3)
    movsd   (%rdx,%rcx,8), %xmm4   # A[j]
    movsd   (%r9,%rcx,8), %xmm5    # p[j]
    mulsd   %xmm5, %xmm4           # A[j]*p[j]
    vaddsd  %xmm4, %xmm2, %xmm2    # sum += A[j]*p[j]

    # s[j] += A[j]*r[i]
    movsd   (%rcx,%r15,8), %xmm6   # s[j]
    movsd   (%rdx,%rcx,8), %xmm7   # A[j] reload
    mulsd   %xmm3, %xmm7           # A[j]*r[i]
    vaddsd  %xmm6, %xmm7, %xmm7
    movsd   %xmm7, (%rcx,%r15,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .L_scalar_loop

.reduce:
    # reduce ymm2 to scalar q[i]
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    # now xmm2[0] contains sum

    # store q[i]
    movsd   %xmm2, (%r8)

    # Advance pointers
    leaq    (%rdx,%rdi,8), %rdx   # A += m*8
    addq    $8, %r10              # r++
    addq    $8, %r8               # q++
    incq    %rax                  # i++
    jmp     .L_row_loop

.done:
    vzeroupper
    ret
