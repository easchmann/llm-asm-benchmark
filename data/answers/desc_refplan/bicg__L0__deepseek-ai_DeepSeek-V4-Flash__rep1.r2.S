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

    # r11 = m & ~3  (vector work count)
    movq    %rdi, %r11
    shrq    $2, %r11
    shlq    $2, %r11

    # Zero out s[0..m-1]
    xorl    %eax, %eax           # j = 0
    vxorps  %ymm0, %ymm0, %ymm0
    cmpq    $4, %rdi
    jl      .clear_scalar

.clear_vec:
    cmpq    %r11, %rax
    jge     .clear_scalar
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .clear_vec

.clear_scalar:
    cmpq    %rdi, %rax
    jge     .clear_done
.clear_scalar_loop:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .clear_scalar_loop
.clear_done:

    # i = 0
    xorl    %r13d, %r13d

.row_loop:
    cmpq    %rsi, %r13
    jge     .done

    # ymm2 = vector dot product accumulator (clear)
    vxorpd  %ymm2, %ymm2, %ymm2
    # xmm8 = scalar tail dot product accumulator (clear)
    vxorpd  %xmm8, %xmm8, %xmm8
    # broadcast r[i] into ymm3
    vbroadcastsd (%r10), %ymm3

    # j = 0
    xorl    %r12d, %r12d

    # Vector part: process j while j < r11
    cmpq    %r11, %r12
    jge     .scalar_part

.vec_loop:
    # Load A[j..j+3] and p[j..j+3]
    vmovupd (%rdx,%r12,8), %ymm4
    vmovupd (%r9,%r12,8), %ymm5
    # q accumulator += A * p
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    # s[j..j+3] += A * r[i]
    vmulpd  %ymm4, %ymm3, %ymm6
    vmovupd (%rcx,%r12,8), %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%r12,8)

    addq    $4, %r12
    cmpq    %r11, %r12
    jl      .vec_loop

.scalar_part:
    # Process remaining elements j = r12 .. m-1
    cmpq    %rdi, %r12
    jge     .reduce

.scalar_loop:
    # q tail accumulator += A[j] * p[j]
    movsd   (%rdx,%r12,8), %xmm4
    movsd   (%r9,%r12,8), %xmm5
    mulsd   %xmm5, %xmm4
    vaddsd  %xmm4, %xmm8, %xmm8

    # s[j] += A[j] * r[i]
    movsd   (%rcx,%r12,8), %xmm6
    movsd   (%rdx,%r12,8), %xmm7
    mulsd   %xmm3, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    movsd   %xmm7, (%rcx,%r12,8)

    incq    %r12
    cmpq    %rdi, %r12
    jl      .scalar_loop

.reduce:
    # Reduce ymm2 (4 lanes) to a single scalar
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    # Add the scalar tail sum
    vaddsd  %xmm8, %xmm2, %xmm2
    movsd   %xmm2, (%r8)

    # Advance row pointer: A += m * 8
    leaq    (%rdx,%rdi,8), %rdx
    addq    $8, %r10              # r++
    addq    $8, %r8               # q++
    incq    %r13
    jmp     .row_loop

.done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
