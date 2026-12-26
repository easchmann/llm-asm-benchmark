.text
.globl heat3d
.type heat3d, @function

.section .rodata
.align 32
.Lcoef125:
    .quad 0x3F30000000000000   # 0.125 as double
    .quad 0x3F30000000000000
    .quad 0x3F30000000000000
    .quad 0x3F30000000000000

.text
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    # Convert to half-steps
    leaq    (%rdi, %rdi), %rdi
    testq   %rdi, %rdi
    jle     .Ldone

    # r15 = 8 * n * n
    movq    %rsi, %r15
    imulq   %rsi, %r15
    leaq    (%r15, %r15, 7), %r15   # r15 * 8

    # r11 = 1 + ((n-2) & -4)
    movq    %rsi, %rax
    leaq    -2(%rax), %rax
    andq    $-4, %rax
    leaq    1(%rax), %r11

    # Broadcast 0.125 to ymm15
    vmovapd .Lcoef125(%rip), %ymm15

.Lhstep:
    # i from 1 to n-2
    movq    $1, %r8
    movq    %rsi, %rax
    leaq    -2(%rax), %rax   # n-2, this is the max i
.Li_loop:
    # j from 1 to n-2
    movq    $1, %r9
.Lj_loop:
    # Compute byte offset for line (i, j, 0): off = 8 * ((i*n + j) * n)
    movq    %rsi, %rax
    imulq   %r8, %rax        # i*n
    addq    %r9, %rax        # i*n + j
    imulq   %rsi, %rax       # (i*n+j)*n
    leaq    (%rax, %rax, 7), %rax   # rax = 8 * ((i*n+j)*n)

    # Source line base: rdx + offset
    leaq    (%rdx, %rax, 1), %r14   # r14 = src(i,j,0)
    # Dest line base: rcx + offset
    leaq    (%rcx, %rax, 1), %r13   # r13 = dst(i,j,0)

    # Line i-1: r14 - r15
    leaq    (%r14, -%r15), %rbx
    # Line i+1: r14 + r15
    leaq    (%r14, %r15), %rbp

    # Compute 8*n for j offsets
    movq    %rsi, %r12
    shlq    $3, %r12         # r12 = 8*n

    # Line j-1: r14 - 8*n
    leaq    (%r14, -%r12), %r12   # r12 = line j-1 (reuse r12)
    # Line j+1: r14 + 8*n
    movq    %rsi, %rax
    shlq    $3, %rax
    leaq    (%r14, %rax), %rax    # rax = line j+1, but we'll store in another reg

    # Let me use rbp for line j+1? No, rbp is line i+1.
    # Let me use r15? No, r15 is 8*n*n.
    # Let me just recompute in the inner loop.
    # Actually, I can store it in a local. But let me just recompute.

    # For the vector and scalar loops, I'll recompute line j+1 as needed.
    # Let me define: line_j_plus_1 = r14 + 8*n

    # Vector loop over k from 1, step 4, while k < r11
    movq    $1, %r10
.Lvec_loop:
    cmpl    %r11d, %r10d
    jge     .Lscalar_loop

    # k is in %r10, offset = 8*k
    leaq    (%r10, %r10, 7), %rax   # rax = 8*k

    # Load center
    vmovupd (%r14, %rax, 1), %ymm4

    # Load i+1, i-1
    vmovupd (%rbp, %rax, 1), %ymm0
    vmovupd (%rbx, %rax, 1), %ymm1

    # d_i = (i+1) + (i-1) - 2*center
    vaddpd  %ymm0, %ymm1, %ymm0     # ymm0 = (i+1) + (i-1)
    vaddpd  %ymm4, %ymm4, %ymm1     # ymm1 = 2*center
    vsubpd  %ymm1, %ymm0, %ymm0     # ymm0 = d_i

    # Load j+1, j-1
    movq    %rsi, %rcx
    shlq    $3, %rcx
    leaq    (%r14, %rcx, 1), %rcx    # rcx = line j+1
    vmovupd (%rcx, %rax, 1), %ymm2   # j+1
    vmovupd (%r12, %rax, 1), %ymm3   # j-1

    # d_j = (j+1) + (j-1) - 2*center
    vaddpd  %ymm2, %ymm3, %ymm2     # ymm2 = (j+1) + (j-1)
    vaddpd  %ymm4, %ymm4, %ymm3     # ymm3 = 2*center
    vsubpd  %ymm3, %ymm2, %ymm2     # ymm2 = d_j

    # Load k+1, k-1
    leaq    8(%rax), %rcx
    vmovupd (%r14, %rcx, 1), %ymm5   # k+1
    leaq    -8(%rax), %rcx
    vmovupd (%r14, %rcx, 1), %ymm1   # k-1 (reuse ymm1)

    # d_k = (k+1) + (k-1) - 2*center
    vaddpd  %ymm5, %ymm1, %ymm5     # ymm5 = (k+1) + (k-1)
    vaddpd  %ymm4, %ymm4, %ymm1     # ymm1 = 2*center
    vsubpd  %ymm1, %ymm5, %ymm5     # ymm5 = d_k

    # result = center + 0.125 * (d_i + d_j + d_k)
    vaddpd  %ymm0, %ymm2, %ymm0     # ymm0 = d_i + d_j
    vaddpd  %ymm0, %ymm5, %ymm0     # ymm0 = d_i + d_j + d_k
    vmulpd  .Lcoef125(%rip), %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0     # ymm0 = center + 0.125*(sum)

    # Store to dest
    leaq    (%r13, %rax, 1), %rcx
    vmovupd %ymm0, (%rcx)

    addq    $4, %r10
    jmp     .Lvec_loop

.Lscalar_loop:
    # Scalar: for k = r10; k < n-1; k++
    leaq    -1(%rsi), %rax           # rax = n-1
.Lscalar_body:
    cmpq    %rax, %r10
    jge     .Lnext_j

    # k = r10
    leaq    (%r10, %r10, 7), %rax   # 8*k

    # Load scalars
    movsd   (%r14, %rax, 1), %xmm4  # center
    movsd   (%rbp, %rax, 1), %xmm0  # i+1
    movsd   (%rbx, %rax, 1), %xmm1  # i-1

    # d_i = (i+1) + (i-1) - 2*center
    addsd   %xmm1, %xmm0
    addsd   %xmm4, %xmm4
    sub_sd  %xmm4, %xmm0            # xmm0 = d_i

    # Load j+1, j-1
    movq    %rsi, %rcx
    shlq    $3, %rcx
    leaq    (%r14, %rcx, 1), %rcx
    movsd   (%rcx, %rax, 1), %xmm2  # j+1
    movsd   (%r12, %rax, 1), %xmm3  # j-1

    # d_j = (j+1) + (j-1) - 2*center
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm4
    sub_sd  %xmm4, %xmm2            # xmm2 = d_j

    # Load k+1, k-1
    leaq    8(%rax), %rcx
    movsd   (%r14, %rcx, 1), %xmm5  # k+1
    leaq    -8(%rax), %rcx
    movsd   (%r14, %rcx, 1), %xmm1  # k-1

    # d_k = (k+1) + (k-1) - 2*center
    addsd   %xmm1, %xmm5
    addsd   %xmm4, %xmm4
    sub_sd  %xmm4, %xmm5            # xmm5 = d_k

    # result = center + 0.125 * (d_i + d_j + d_k)
    addsd   %xmm2, %xmm0
    addsd   %xmm5, %xmm0
    mul_sd  .Lcoef125(%rip), %xmm0, %xmm0
    addsd   %xmm4, %xmm0

    # Store to dest
    leaq    (%r13, %rax, 1), %rcx
    movsd   %xmm0, (%rcx)

    addq    $1, %r10
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r10
    jl      .Lscalar_body

.Lnext_j:
    addq    $1, %r9
    leaq    -2(%rsi), %rax
    cmpq    %rax, %r9
    jle     .Lj_loop

    addq    $1, %r8
    leaq    -2(%rsi), %rax
    cmpq    %rax, %r8
    jle     .Li_loop

    # Swap rdx and rcx
    xchgq   %rdx, %rcx

    decq    %rdi
    jnz     .Lhstep

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

.size heat3d, .-heat3d
