.text
.globl heat3d
.type heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    leaq    0(,%rdi,2), %rdi      # rdi = 2*tsteps
    # rsi = n, rdx = src, rcx = dst

    # precompute 8*n*n
    movq    %rsi, %r15
    imulq   %rsi, %r15
    salq    $3, %r15               # r15 = 8*n*n

    # broadcast 0.125
    vmovdqa .L0_125(%rip), %ymm15

.L0_outer:
    # rdi = remaining half-steps
    # rdx = src, rcx = dst

    # i loop: i = 1 .. n-2
    movq    $1, %r8
    leaq    -2(%rsi), %r10         # r10 = n-2 (end of i)
.L0_i:
    # j loop: j = 1 .. n-2
    movq    $1, %r9
.L0_j:
    # compute base offset for line (i, j, 0)
    # idx = (i*n + j) * n
    # rax = src + 8*((i*n+j)*n)
    movq    %rsi, %rax
    imulq   %r8, %rax              # i*n
    addq    %r9, %rax              # i*n + j
    imulq   %rsi, %rax             # (i*n+j)*n
    salq    $3, %rax               # * 8
    addq    %rdx, %rax             # rax = src line (i,j,0)
    # r14 = dst line (i,j,0)
    leaq    0(,%rax,1), %r14
    subq    %rdx, %r14
    addq    %rcx, %r14

    # line pointers for k access:
    # rbx = line i-1 (j): rax - r15
    # rbp = line i+1 (j): rax + r15
    # r12 = line j-1 (i): rax - 8*n
    # r13 = line j+1 (i): rax + 8*n
    leaq    0(%rax), %rbx
    subq    %r15, %rbx
    leaq    0(%rax), %rbp
    addq    %r15, %rbp
    leaq    0(%rax), %r12
    movq    %rsi, %r11
    salq    $3, %r11               # 8*n
    subq    %r11, %r12
    leaq    0(%rax), %r13
    addq    %r11, %r13

    # k loop: k = 1 .. n-2
    # vector part: k while k < 1 + ((n-2) & -4)
    movq    %rsi, %r11
    subq    $2, %r11               # n-2
    andq    $-4, %r11
    addq    $1, %r11               # r11 = 1 + ((n-2)&-4)

    movq    $1, %r10               # k = 1
.L0_kvec:
    cmpl    %r11, %r10
    jge     .L0_kscalar
    # c = rax + 8*k
    movq    %r10, %rax2
    salq    $3, %rax2
    leaq    (%rax,%rax2), %rcx2
    # d_i = (rbp + 8k) - 2*c + (rbx + 8k)
    vmovupd (%rbp,%rax2), %ymm0
    vmovupd (%rbx,%rax2), %ymm1
    vmovupd (%rcx2),      %ymm2    # c
    vaddpd  %ymm2, %ymm2, %ymm3    # 2*c
    vsubpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0    # d_i
    # d_j = (r13 + 8k) - 2*c + (r12 + 8k)
    vmovupd (%r13,%rax2), %ymm1
    vmovupd (%r12,%rax2), %ymm4
    vsubpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1    # d_j
    # d_k = (rax + 8k + 8) - 2*c + (rax + 8k - 8)
    leaq    8(%rcx2), %rdi2
    leaq    -8(%rcx2), %rsi2
    vmovupd (%rdi2), %ymm4
    vmovupd (%rsi2), %ymm5
    vsubpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4    # d_k

    # result = c + 0.125*d_i + 0.125*d_j + 0.125*d_k
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rax2)

    addq    $4, %r10
    jmp     .L0_kvec
.L0_kscalar:
    # scalar part: k while k < n-1, i.e. k <= n-2
    # r10 may be >= 1; we need k from max(r10,1) to n-2
    # but if vector ran, r10 is already at the first non-vector k
    # if n-2 < 4, r11=1, so r10 starts at 1 and scalar handles all
    movq    %rsi, %r10_end
    subq    $2, %r10_end           # n-2
.L0_kscal:
    cmpl    %r10_end, %r10
    jge     .L0_nextj
    # c = rax + 8*k
    movq    %r10, %rax2
    salq    $3, %rax2
    leaq    (%rax,%rax2), %rcx2
    movsd   (%rcx2), %xmm0         # c
    # d_i
    movsd   (%rbp,%rax2), %xmm1
    movsd   (%rbx,%rax2), %xmm2
    addsd   %xmm1, %xmm2
    addsd   %xmm0, %xmm0
    subd    %xmm0, %xmm2
    # d_j
    movsd   (%r13,%rax2), %xmm1
    movsd   (%r12,%rax2), %xmm3
    addsd   %xmm1, %xmm3
    subd    %xmm0, %xmm3
    # d_k
    leaq    8(%rcx2), %rdi2
    leaq    -8(%rcx2), %rsi2
    movsd   (%rdi2), %xmm1
    movsd   (%rsi2), %xmm4
    addsd   %xmm1, %xmm4
    subd    %xmm0, %xmm4

    # result = c + 0.125*(d_i + d_j + d_k)
    addsd   %xmm2, %xmm3
    addsd   %xmm4, %xmm3
    vmulpd  .L0_125s(%rip), %xmm3, %xmm3
    addsd   %xmm0, %xmm3
    movsd   %xmm3, (%r14,%rax2)

    addq    $1, %r10
    jmp     .L0_kscal
.L0_nextj:
    addq    $1, %r9
    cmpl    %r10, %r9              # compare j with n-2
    jle     .L0_j
    addq    $1, %r8
    cmpl    %r10, %r8              # compare i with n-2
    jle     .L0_i

    # swap src and dst
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .L0_outer

    addq    $16, %rsp
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size heat3d, .-heat3d

.section .rodata
.L0_125:
    .long 0x3FC00000
    .long 0x3FC00000
    .long 0x3FC00000
    .long 0x3FC00000
    .long 0x3FC00000
    .long 0x3FC00000
    .long 0x3FC00000
    .long 0x3FC00000
.L0_125s:
    .long 0x3FC00000
    .long 0x3FC00000
