    .text
    .globl bicg
    .type bicg, @function
bicg:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10          # r10 = r (7th arg)

    # --- Zero s[0..m-1] ---
    xorl    %eax, %eax
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rdi, %r11
    andq    $-4, %r11               # r11 = m & ~3
.Lzero4:
    cmpq    %r11, %rax
    jge     .Lzero1_init
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lzero4
.Lzero1_init:
.Lzero1:
    cmpq    %rdi, %rax
    jge     .Lzero_done
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzero1
.Lzero_done:

    # --- Main loop over rows i = 0 .. n-1 ---
    xorq    %r12, %r12              # i = 0
    movq    %rdx, %r13              # r13 = row pointer = A + i*m

    movq    %rdi, %r14
    andq    $-4, %r14               # r14 = m & ~3  (vector bound)

.Lrow_loop:
    cmpq    %rsi, %r12
    jge     .Ldone

    vbroadcastsd (%r10,%r12,8), %ymm3   # ymm3 = r[i] broadcast
    vxorpd  %ymm4, %ymm4, %ymm4         # accumulator for q[i]

    xorq    %rbx, %rbx                  # j = 0

.Lj_vec:
    cmpq    %r14, %rbx
    jge     .Lj_tail_init

    vmovupd (%r13,%rbx,8), %ymm0        # A[i][j..j+3]
    # s[j..j+3] += A[i][j..j+3] * r[i]
    vmovupd (%rcx,%rbx,8), %ymm1
    vmulpd  %ymm3, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rbx,8)
    # acc += A[i][j..j+3] * p[j..j+3]
    vmovupd (%r9,%rbx,8), %ymm5
    vmulpd  %ymm5, %ymm0, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    addq    $4, %rbx
    jmp     .Lj_vec

.Lj_tail_init:
    # horizontal sum of ymm4 -> xmm6
    vextractf128 $1, %ymm4, %xmm6
    vaddpd  %xmm6, %xmm4, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6         # xmm6[0] = total

.Lj_tail:
    cmpq    %rdi, %rbx
    jge     .Lj_end

    vmovsd  (%r13,%rbx,8), %xmm0        # A[i][j]
    vmovsd  (%rcx,%rbx,8), %xmm1        # s[j]
    vmulsd  %xmm3, %xmm0, %xmm2         # A * r[i]  (xmm3 low = r[i])
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rbx,8)

    vmovsd  (%r9,%rbx,8), %xmm5         # p[j]
    vmulsd  %xmm5, %xmm0, %xmm5
    vaddsd  %xmm5, %xmm6, %xmm6

    incq    %rbx
    jmp     .Lj_tail

.Lj_end:
    vmovsd  %xmm6, (%r8,%r12,8)         # q[i] = acc

    leaq    (%r13,%rdi,8), %r13         # advance row pointer by m doubles
    incq    %r12
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
