    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    movq    8(%rsp), %r10           # r (7th argument, on stack)
    movq    %rdi, %r11
    andq    $-4, %r11               # r11 = m & -4 (vector bound)
    xorl    %eax, %eax              # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0

    # s[0..m-1] = 0.0
.Ls_vec:
    cmpq    %r11, %rax
    jge     .Ls_scalar
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Ls_vec
.Ls_scalar:
    cmpq    %rdi, %rax
    jge     .Ls_done
    movq    $0, (%rcx,%rax,8)       # all-zero bits == 0.0
    incq    %rax
    jmp     .Ls_scalar
.Ls_done:

    testq   %rsi, %rsi
    jle     .Ldone

    # one iteration per row i
.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     # q[i] accumulator
    vbroadcastsd (%r10), %ymm3      # r[i] in all lanes
    xorl    %eax, %eax              # j = 0

.Lrow_vec:
    cmpq    %r11, %rax
    jge     .Lrow_reduce
    vmovupd (%rdx,%rax,8), %ymm4    # A[i][j..j+3]
    vmulpd  (%r9,%rax,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2     # q[i] += A[i][j]*p[j]
    vmulpd  %ymm3, %ymm4, %ymm5     # r[i] * A[i][j]
    vaddpd  (%rcx,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)    # s[j] += r[i]*A[i][j]
    addq    $4, %rax
    jmp     .Lrow_vec

.Lrow_reduce:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2     # low lane = partial q[i]

.Lrow_scalar:
    cmpq    %rdi, %rax
    jge     .Lrow_store
    vmovsd  (%rdx,%rax,8), %xmm4    # A[i][j]
    vmulsd  (%r9,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2     # q[i] += A[i][j]*p[j]
    vmulsd  %xmm3, %xmm4, %xmm5     # r[i]*A[i][j]
    vaddsd  (%rcx,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%rax,8)    # s[j] += r[i]*A[i][j]
    incq    %rax
    jmp     .Lrow_scalar

.Lrow_store:
    vmovsd  %xmm2, (%r8)            # q[i] = sum
    leaq    (%rdx,%rdi,8), %rdx     # advance A by one row (8*m bytes)
    addq    $8, %r10                # advance r
    addq    $8, %r8                 # advance q
    decq    %rsi
    jne     .Lrow

.Ldone:
    vzeroupper
    ret
    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
