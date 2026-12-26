    .text
    .globl bicg

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r

bicg:
    # Load r pointer
    movq    8(%rsp), %r10        # r10 = r

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Zero out s[0..m-1]
    xorl    %eax, %eax           # j = 0
    movq    %rdi, %r11           # r11 = m
    shrq    $2, %r11
    shlq    $2, %r11             # r11 = m & ~3

    vxorps  %ymm0, %ymm0, %ymm0
    cmpq    $4, %rdi
    jl      .clear_scalar_s

    xorl    %eax, %eax
.L_clear_vec:
    cmpq    %r11, %rax
    jge     .clear_scalar_s
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .L_clear_vec

.clear_scalar_s:
    cmpq    %rdi, %rax
    jge     .clear_done
.L_clear_scalar_loop:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L_clear_scalar_loop
.clear_done:

    # Initialize row index
    xorl    %r13d, %r13d         # i = 0

.L_row_loop:
    cmpq    %rsi, %r13
    jge     .done

    vxorpd  %ymm2, %ymm2, %ymm2
    vbroadcastsd (%r10), %ymm3   # r[i]

    xorl    %r12d, %r12d         # j = 0

    # Vector part
    cmpq    $4, %rdi
    jl      .scalar_part

.L_vec_loop:
    cmpq    %r11, %r12
    jge     .scalar_part

    vmovupd (%rdx,%r12,8), %ymm4    # A[j..j+3]
    vmovupd (%r9,%r12,8), %ymm5     # p[j..j+3]

    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vmulpd  %ymm4, %ymm3, %ymm6
    vmovupd (%rcx,%r12,8), %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%r12,8)

    addq    $4, %r12
    jmp     .L_vec_loop

.scalar_part:
    cmpq    %rdi, %r12
    jge     .reduce

.L_scalar_loop:
    movsd   (%rdx,%r12,8), %xmm4
    movsd   (%r9,%r12,8), %xmm5
    mulsd   %xmm5, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    movsd   (%rcx,%r12,8), %xmm6
    movsd   (%rdx,%r12,8), %xmm7
    mulsd   %xmm3, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    movsd   %xmm7, (%rcx,%r12,8)

    incq    %r12
    cmpq    %rdi, %r12
    jl      .L_scalar_loop

.reduce:
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    movsd   %xmm2, (%r8)

    # Advance
    leaq    (%rdx,%rdi,8), %rdx   # A += m*8
    addq    $8, %r10              # r++
    addq    $8, %r8               # q++
    incq    %r13
    jmp     .L_row_loop

.done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
