    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    # Save constants
    movq    %rsi, %r15        # n
    salq    $3, %r15          # stride = 8n
    movq    $0x3FC999999999999A, %rax
    movq    %rax, %xmm15
    vshufpd $0, %xmm15, %xmm15, %xmm15
    vinsertf128 $1, %xmm15, %ymm15, %ymm15  # ymm15 = 0.2

    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # B
    movq    %rdi, -8(%rbp)    # tsteps
    cmpq    $3, %rsi
    jl      .Lend

.Ltstep:
    # Phase 1: A -> B
    movq    %r12, %rsi
    movq    %r13, %rdi
    call    .Lcompute
    xchgq   %r12, %r13

    # Phase 2: B -> A
    movq    %r12, %rsi
    movq    %r13, %rdi
    call    .Lcompute
    xchgq   %r12, %r13

    decq    -8(%rbp)
    jnz     .Ltstep

.Lend:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Lcompute:
    # rsi = src, rdi = dst
    movq    %rsi, %r10
    addq    %r15, %r10
    movq    %rdi, %r9
    addq    %r15, %r9

    movq    %r15, %r8
    shrq    $3, %r8
    subq    $2, %r8

.Lrow:
    movq    %r10, %rdx
    subq    %r15, %rdx
    movq    %r10, %rcx
    addq    %r15, %rcx

    xorq    %rbx, %rbx

    # Number of columns (n-2)
    movq    %r8, %rax
    addq    $2, %rax
    subq    $2, %rax
    movq    %rax, %r11        # cols

    cmpq    $4, %r11
    jl      .Lscalar

.Lvec:
    # Load 6 doubles (3xQWORDS) needed for 4 outputs
    # xwords: -1, 0, 1, 2, 3, 4
    vmovupd -8(%rdx,%rbx,8), %ymm1   # ( -1, 0, 1, 2)
    vmovupd (%rdx,%rbx,8), %ymm2     # ( 0, 1, 2, 3)
    vmovupd 8(%rdx,%rbx,8), %ymm3    # ( 1, 2, 3, 4)

    vmovupd -8(%r10,%rbx,8), %ymm4
    vmovupd (%r10,%rbx,8), %ymm5
    vmovupd 8(%r10,%rbx,8), %ymm6

    vmovupd -8(%rcx,%rbx,8), %ymm7
    vmovupd (%rcx,%rbx,8), %ymm8
    vmovupd 8(%rcx,%rbx,8), %ymm9

    # Sum the 3 rows for each horizontal set
    vaddpd  %ymm1, %ymm4, %ymm10
    vaddpd  %ymm10, %ymm7, %ymm10    # Row Sums 1

    vaddpd  %ymm2, %ymm5, %ymm11
    vaddpd  %ymm11, %ymm8, %ymm11    # Row Sums 2

    vaddpd  %ymm3, %ymm6, %ymm12
    vaddpd  %ymm12, %ymm9, %ymm12    # Row Sums 3

    # Now we have:
    # ymm10 = s[-1], s[0], s[1], s[2]
    # ymm11 = s[0], s[1], s[2], s[3]
    # ymm12 = s[1], s[2], s[3], s[4]

    # We need sum for j   = s[-1] + s[0] + s[1]
    # We need sum for j+1 = s[0] + s[1] + s[2]
    # We need sum for j+2 = s[1] + s[2] + s[3]
    # We need sum for j+3 = s[2] + s[3] + s[4]

    vaddpd  %ymm10, %ymm11, %ymm13   # (s-1+s0, s0+s1, s1+s2, s2+s3)
    vaddpd  %ymm13, %ymm12, %ymm14   # (s-1+s0+s1, s0+s1+s2, s1+s2+s3, s2+s3+s4)

    vmulpd  %ymm15, %ymm14, %ymm14
    vmovupd %ymm14, (%r9,%rbx,8)

    addq    $4, %rbx
    subq    $4, %r11
    cmpq    $4, %r11
    jge     .Lvec

.Lscalar:
    testq   %r11, %r11
    jle     .Lnextrow

.Lstail:
    leaq    (%rbx,%rbx,2), %rax  # rax = rbx * 3
    salq    $3, %rax             # rax = rbx * 24 bytes

    # Top
    vmovsd  -8(%rdx,%rbx,8), %xmm0
    addsd   (%rdx,%rbx,8), %xmm0
    addsd   8(%rdx,%rbx,8), %xmm0

    # Mid
    vmovsd  -8(%r10,%rbx,8), %xmm1
    addsd   (%r10,%rbx,8), %xmm1
    addsd   8(%r10,%rbx,8), %xmm1
    addsd   %xmm1, %xmm0

    # Bot
    vmovsd  -8(%rcx,%rbx,8), %xmm2
    addsd   (%rcx,%rbx,8), %xmm2
    addsd   8(%rcx,%rbx,8), %xmm2
    addsd   %xmm2, %xmm0

    mulsd   %xmm15, %xmm0
    vmovsd  %xmm0, (%r9,%rbx,8)

    addq    $1, %rbx
    decq    %r11
    jnz     .Lstail

.Lnextrow:
    addq    %r15, %r10
    addq    %r15, %r9
    decq    %r8
    jnz     .Lrow

    ret

    .end
