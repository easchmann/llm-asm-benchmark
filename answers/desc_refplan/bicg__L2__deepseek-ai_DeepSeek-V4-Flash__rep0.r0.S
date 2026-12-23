    .text
    .globl bicg

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r at 8(%rsp)

bicg:
    # Load r into r10
    movq    8(%rsp), %r10

    # Compute m & -4 for vector loop bound
    movq    %rdi, %r11
    andq    $-4, %r11

    # --- Clear s (vector + scalar) ---
    xorl    %eax, %eax
    vxorps  %ymm0, %ymm0, %ymm0

.Lclear_s_vec:
    cmpq    %r11, %rax
    jae     .Lclear_s_scalar
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lclear_s_vec

.Lclear_s_scalar:
    cmpq    %rdi, %rax
    jae     .Lrow_loop
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lclear_s_scalar

.Lrow_loop:
    # If n == 0, return (should not happen per spec, but safe)
    testq   %rsi, %rsi
    jle     .Ldone

    # ymm2 = 0, broadcast r[i] to ymm3
    vxorpd  %ymm2, %ymm2, %ymm2
    vbroadcastsd (%r10), %ymm3

    # Dot product + update s, vector part
    xorl    %eax, %eax
.Lvec:
    cmpq    %r11, %rax
    jae     .Lscalar_part

    # Load A[i][j..j+3] and p[j..j+3]
    vmovupd (%rdx,%rax,8), %ymm4
    vmovupd (%r9,%rax,8), %ymm5

    # ymm2 += A* p
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    # Load s[j..j+3], add A*r[i], store back
    vmovupd (%rcx,%rax,8), %ymm1
    vmulpd  %ymm4, %ymm3, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lvec

.Lscalar_part:
    # Reduce ymm2 to scalar in xmm7
    vextractf128 $1, %ymm2, %xmm7
    vaddpd  %xmm7, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm7
    # Now xmm7[0] has the dot product

    # Scalar remainder j=m..m-1
.Lscalar_loop:
    cmpq    %rdi, %rax
    jae     .Lstore_q

    # load A[i][j], p[j], s[j]
    vmovsd  (%rdx,%rax,8), %xmm4
    vmovsd  (%r9,%rax,8), %xmm5
    vmovsd  (%rcx,%rax,8), %xmm1

    vfmadd231sd %xmm4, %xmm5, %xmm7   # q_sum += A*p
    vfmadd231sd %xmm4, %xmm3, %xmm1   # s[j] += A*r[i]
    vmovsd  %xmm1, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lscalar_loop

.Lstore_q:
    # Store q[i] = dot product (low 64 bits of xmm7)
    vmovsd  %xmm7, (%r8)

    # Advance pointers: A += 8*m, r += 8, q += 8
    leaq    (%rdx,%rdi,8), %rdx
    addq    $8, %r10
    addq    $8, %r8

    # Decrement row count
    decq    %rsi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
