    .text
    .globl  bicg
    .type   bicg, @function

bicg:
    # System V ABI args:
    #   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %rbx          # rbx = A
    movq    %rcx, %r14          # r14 = s
    movq    %r8,  %r15          # r15 = q
    movq    %r9,  %r10          # r10 = p   (r9 is clobbered below)
    movq    8(%rbp), %r11       # r11 = r

    testq   %r12, %r12
    jle     .Ldone
    testq   %r13, %r13
    jle     .Ldone

    # ---------- zero s[0 .. m-1] ----------
    vpxor   %ymm0, %ymm0, %ymm0
    movq    %r14, %rax
    movq    %r12, %rcx
.Lzs_vec:
    cmpq    $4, %rcx
    jb      .Lzs_tail
    vmovups %ymm0, (%rax)       # 4 doubles
    addq    $32, %rax
    subq    $4, %rcx
    jmp     .Lzs_vec
.Lzs_tail:
    testq   %rcx, %rcx
    jz      .Lzs_done
.Lzs_tail_loop:
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lzs_tail_loop
.Lzs_done:

    # ---------- row loop: i = 0 .. n-1 ----------
    xorq    %r9, %r9
.Lrow:
    movq    %r9, %rax
    imulq   %r12, %rax
    leaq    (%rbx,%rax,8), %rsi     # rsi = &A[i][0]

    vbroadcastsd (%r11,%r9,8), %ymm5   # ymm5 = r[i] in every lane

    vpxor   %ymm1, %ymm1, %ymm1       # q-accumulators
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm7, %ymm7, %ymm7       # scalar tail accumulator (fixed: was mixing sizes)

    xorq    %rcx, %rcx                 # j = 0

    # 8-wide block runs while j+8 <= m, i.e. j <= m-8
    leaq    -8(%r12), %rdx
.Lvec8:
    cmpq    %rdx, %rcx
    jg      .Lpre_vec4
    vmovups (%rsi,%rcx,8), %ymm3       # a0
    vmovups 32(%rsi,%rcx,8), %ymm4     # a1
    vmulpd  (%r10,%rcx,8), %ymm3, %ymm0
    vmulpd  32(%r10,%rcx,8), %ymm4, %ymm6
    vaddpd  %ymm0, %ymm1, %ymm1        # q sum a0*p0
    vaddpd  %ymm6, %ymm2, %ymm2        # q sum a1*p1
    vmulpd  %ymm5, %ymm3, %ymm3        # a0 * r[i]
    vmulpd  %ymm5, %ymm4, %ymm4        # a1 * r[i]
    vmovups (%r14,%rcx,8), %ymm0
    vmovups 32(%r14,%rcx,8), %ymm6
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovups %ymm0, (%r14,%rcx,8)
    vmovups %ymm6, 32(%r14,%rcx,8)
    addq    $8, %rcx
    jmp     .Lvec8

.Lpre_vec4:
    # 4-wide block runs while j+4 <= m, i.e. j <= m-4
    leaq    -4(%r12), %rdx
.Lvec4:
    cmpq    %rdx, %rcx
    jg      .Lscal
    vmovups (%rsi,%rcx,8), %ymm3
    vmulpd  (%r10,%rcx,8), %ymm3, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovups (%r14,%rcx,8), %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vmovups %ymm0, (%r14,%rcx,8)
    addq    $4, %rcx
    jmp     .Lvec4

.Lscal:
    # scalar tail
    cmpq    %r12, %rcx
    jge     .Lreduce
    vmovsd  (%rsi,%rcx,8), %xmm3       # a
    vmovsd  (%r10,%rcx,8), %xmm4       # p[j]
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm7, %xmm4, %xmm7        # q sum
    vmulsd  %xmm5, %xmm3, %xmm3        # a * r[i]
    vmovsd  (%r14,%rcx,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rcx,8)
    incq    %rcx
    jmp     .Lscal

.Lreduce:
    # vertical + horizontal reduction of the dot product accumulators
    vextractf128 $1, %ymm1, %xmm3
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm3, %xmm1, %xmm1
    vaddpd  %xmm4, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm7, %xmm1, %xmm1
    vmovsd  %xmm1, (%r15,%r9,8)        # q[i]

    incq    %r9
    cmpq    %r13, %r9
    jl      .Lrow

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
