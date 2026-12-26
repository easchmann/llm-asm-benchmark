    .text
    .globl bicg
    .type bicg, @function
bicg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp+48]=r
    movq    48(%rsp), %r11           # r11 = r pointer
    movq    %rdi, %r12               # r12 = m
    movq    %rsi, %r13               # r13 = n
    movq    %rdx, %r14               # r14 = A
    movq    %rcx, %r15               # r15 = s
    # r8 = q, r9 = p

    # --- Zero s[0..m-1] ---
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r15, %rax               # rax = write pointer into s
    movq    %r12, %rcx               # rcx = m
    shrq    $3, %rcx                 # rcx = m / 8
    testq   %rcx, %rcx
    jz      .Lzero_rem
.Lzero_loop:
    vmovupd %ymm0, (%rax)
    addq    $64, %rax
    decq    %rcx
    jnz     .Lzero_loop
.Lzero_rem:
    movq    %r12, %rcx
    andq    $7, %rcx                 # rcx = m % 8
    testq   %rcx, %rcx
    jz      .Lmain
.Lzero_rem_loop:
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lzero_rem_loop

    # --- Main loop over rows ---
.Lmain:
    testq   %r13, %r13
    jz      .Lend

    xorl    %ebx, %ebx               # i = 0

.Louter:
    # r10 = &A[i][0] = A + i*m*8
    movq    %r12, %rax
    imulq   %rbx, %rax               # rax = i * m
    leaq    (%r14, %rax, 8), %r10

    # Load and broadcast r[i]
    movq    %rbx, %rax
    salq    $3, %rax                 # rax = i * 8
    vmovsd  (%r11, %rax), %xmm7
    vbroadcastsd %xmm7, %ymm4

    # Initialize dot-product accumulators
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 0 (vector dot)
    vxorps  %xmm5, %xmm5, %xmm5     # xmm5 = 0 (scalar dot)

    # Set up inner-loop pointers
    movq    %r10, %rax               # rax = row pointer
    movq    %r9,  %rcx               # rcx = p pointer
    movq    %r15, %rdx               # rdx = s pointer
    movq    %r12, %r10
    shrq    $3, %r10                 # r10 = m/8

    testq   %r10, %r10
    jz      .Linner_rem

.Linner_vec:
    vmovupd (%rax), %ymm1            # ymm1 = A row (8 doubles)
    vmovupd (%rcx), %ymm2            # ymm2 = p chunk
    vmovupd (%rdx), %ymm3            # ymm3 = s chunk
    vmulpd  %ymm1, %ymm2, %ymm2      # ymm2 = A * p
    vaddpd  %ymm2, %ymm0, %ymm0      # dot_vec += A * p
    vmulpd  %ymm1, %ymm4, %ymm2      # ymm2 = A * r_i
    vaddpd  %ymm2, %ymm3, %ymm3      # s += r_i * A
    vmovupd %ymm3, (%rdx)            # store s
    addq    $64, %rax
    addq    $64, %rcx
    addq    $64, %rdx
    decq    %r10
    jnz     .Linner_vec

    # --- Scalar remainder (m % 8 elements) ---
.Linner_rem:
    movq    %r12, %r10
    andq    $7, %r10
    testq   %r10, %r10
    jz      .Ldot_sum

.Linner_rem_loop:
    vmovsd  (%rax), %xmm1
    vmulsd  (%rcx), %xmm1, %xmm1     # xmm1 = A * p
    vaddsd  %xmm1, %xmm5, %xmm5      # dot_scalar += A * p
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1      # xmm1 = A * r_i
    vaddsd  %xmm1, (%rdx), %xmm1     # xmm1 = s + A * r_i
    vmovsd  %xmm1, (%rdx)            # store s
    addq    $8, %rax
    addq    $8, %rcx
    addq    $8, %rdx
    decq    %r10
    jnz     .Linner_rem_loop

    # --- Horizontal sum of ymm0 ---
.Ldot_sum:
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = [e,f,g,h]
    vaddpd  %xmm1, %xmm0, %xmm0      # xmm0 = [a+e, b+f, c+g, d+h]
    vshufpd $0x0E, %xmm0, %xmm1     # xmm1 = [c+g, d+h, c+g, d+h]
    vaddpd  %xmm1, %xmm0, %xmm0      # xmm0 = [a+c+e+g, b+d+f+h, ...]
    vshufpd $0x01, %xmm0, %xmm1     # xmm1 = [b+d+f+h, a+c+e+g, ...]
    vaddpd  %xmm1, %xmm0, %xmm0      # xmm0[0] = full vector sum
    vaddsd  %xmm5, %xmm0, %xmm0      # add scalar remainder

    # Store q[i]
    leaq    (%r8, %rbx, 8), %rax
    vmovsd  %xmm0, (%rax)

    # Next row
    incq    %rbx
    cmpq    %r13, %rbx
    jl      .Louter

.Lend:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size bicg, .-bicg
