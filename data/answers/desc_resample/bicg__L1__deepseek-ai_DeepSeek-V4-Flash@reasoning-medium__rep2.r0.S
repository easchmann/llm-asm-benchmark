    .text
    .globl bicg
    .type bicg, @function

bicg:
    # 7th arg: r = 8(%rsp)
    movq 8(%rsp), %r10
    pushq %rbx

    # r11 = s base
    movq %rcx, %r11

    # ---------- s[j] = 0 for j = 0 .. m-1 ----------
    xorl %eax, %eax
    vxorpd %ymm0, %ymm0, %ymm0
    leaq -4(%rdi), %rbx          # m - 4

    cmpq $4, %rdi
    jl .Lzero_tail

.Lzero_vec:
    vmovupd %ymm0, (%r11,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jbe .Lzero_vec

.Lzero_tail:
    cmpq %rdi, %rax
    jae .Lzero_done
.Lzero_scalar:
    movq $0, (%r11,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jb .Lzero_scalar
.Lzero_done:

    # ---------- outer loop over rows i = 0 .. n-1 ----------
    xorl %eax, %eax              # i = 0

.Lrow_loop:
    cmpq %rsi, %rax
    jge .Ldone

    # broadcast r[i]
    vbroadcastsd (%r10,%rax,8), %ymm3

    # vector dot accumulator for q[i]
    vxorpd %ymm5, %ymm5, %ymm5

    # scalar tail accumulator for q[i]
    vxorpd %xmm7, %xmm7, %xmm7

    xorl %ecx, %ecx              # j = 0
    cmpq $4, %rdi
    jl .Lrow_tail

.Lrow_vec:
    # load A[i][j..j+3], p[j..j+3], s[j..j+3]
    vmovupd (%rdx,%rcx,8), %ymm0
    vmovupd (%r9,%rcx,8), %ymm1
    vmovupd (%r11,%rcx,8), %ymm2

    # dot partial: A * p
    vmulpd %ymm0, %ymm1, %ymm4
    vaddpd %ymm4, %ymm5, %ymm5

    # s[j..j+3] += r[i] * A[i][j..j+3]
    vmulpd %ymm0, %ymm3, %ymm6
    vaddpd %ymm6, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rcx,8)

    addq $4, %rcx
    cmpq %rbx, %rcx
    jbe .Lrow_vec

.Lrow_tail:
    cmpq %rdi, %rcx
    jae .Lrow_finish

.Lrow_scalar:
    vmovsd (%rdx,%rcx,8), %xmm0       # a = A[i][j]

    vmulsd (%r9,%rcx,8), %xmm0, %xmm1 # a * p[j]
    vaddsd %xmm1, %xmm7, %xmm7

    vmovsd (%r11,%rcx,8), %xmm2       # s[j]
    vmulsd %xmm3, %xmm0, %xmm0        # r[i] * a
    vaddsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r11,%rcx,8)

    incq %rcx
    cmpq %rdi, %rcx
    jb .Lrow_scalar

.Lrow_finish:
    # horizontal sum of ymm5 + scalar tail xmm7
    vextractf128 $1, %ymm5, %xmm0
    vaddpd %xmm0, %xmm5, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm7, %xmm0, %xmm0

    # q[i] = sum_j A[i][j] * p[j]
    vmovsd %xmm0, (%r8,%rax,8)

    # A += m * 8
    leaq (%rdx,%rdi,8), %rdx

    incq %rax
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %rbx
    ret

.size bicg, .-bicg
.section .note.GNU-stack,"",@progbits
