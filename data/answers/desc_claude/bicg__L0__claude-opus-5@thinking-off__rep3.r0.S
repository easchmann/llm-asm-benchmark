    .text
    .globl  bicg
    .type   bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    16(%rbp), %r15          # r15 = r pointer

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    # ---------------- s[0..m-1] = 0.0 ----------------
    vpxor   %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
    movq    %rdi, %r10
    andq    $-4, %r10               # r10 = m & ~3
    jmp     .Lzs_cond
.Lzs_loop:
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
.Lzs_cond:
    cmpq    %r10, %rax
    jl      .Lzs_loop
.Lzs_tail:
    cmpq    %rdi, %rax
    jge     .Lzs_end
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzs_tail
.Lzs_end:

    # ---------------- main loop over i ----------------
    # r11 = i
    # rbx = A + i*m  (row pointer)
    xorq    %r11, %r11
    movq    %rdx, %rbx

.Li_loop:
    # acc (q[i]) vector and scalar
    vpxor           %xmm5, %xmm5, %xmm5     # scalar acc
    vxorpd          %ymm4, %ymm4, %ymm4     # vector acc
    vbroadcastsd    (%r15,%r11,8), %ymm3    # ymm3 = r[i] broadcast

    xorq    %rax, %rax                      # j = 0
    cmpq    $4, %r10
    jl      .Lj_tail                        # if m&~3 < 4 skip vector body

.Lj_loop:
    vmovupd (%rbx,%rax,8), %ymm0            # A[i][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm1            # s[j..j+3]
    vmulpd  %ymm3, %ymm0, %ymm2             # r[i]*A
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rax,8)            # store s
    vmovupd (%r9,%rax,8), %ymm2             # p[j..j+3]
    vmulpd  %ymm2, %ymm0, %ymm0             # A*p
    vaddpd  %ymm0, %ymm4, %ymm4             # accumulate
    addq    $4, %rax
    cmpq    %r10, %rax
    jl      .Lj_loop

.Lj_tail:
    cmpq    %rdi, %rax
    jge     .Lj_done
    vmovsd  (%rbx,%rax,8), %xmm0            # A[i][j]
    vmovsd  (%rcx,%rax,8), %xmm1            # s[j]
    vmulsd  %xmm3, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    incq    %rax
    jmp     .Lj_tail

.Lj_done:
    # horizontal sum of ymm4 + xmm5 -> q[i]
    vextractf128    $1, %ymm4, %xmm0
    vaddpd          %xmm0, %xmm4, %xmm0     # 2 lanes
    vunpckhpd       %xmm0, %xmm0, %xmm1
    vaddsd          %xmm1, %xmm0, %xmm0
    vaddsd          %xmm5, %xmm0, %xmm0
    vmovsd          %xmm0, (%r8,%r11,8)     # q[i]

    leaq    (%rbx,%rdi,8), %rbx             # advance row pointer by m doubles
    incq    %r11
    cmpq    %rsi, %r11
    jl      .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
