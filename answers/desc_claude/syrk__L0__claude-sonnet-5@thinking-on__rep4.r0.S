# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Arguments (SysV AMD64 ABI):
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A
#
# Computes, for j <= i:
#   C[i][j] = beta*C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k]*A[j][k]
# which is mathematically equivalent to the reference triple loop.

    .text
    .globl syrk
    .type syrk,@function
syrk:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Broadcast alpha/beta into ymm8/ymm9 before xmm0/xmm1 get clobbered.
    vbroadcastsd %xmm0, %ymm8      # ymm8 = alpha,alpha,alpha,alpha
    vbroadcastsd %xmm1, %ymm9      # ymm9 = beta,beta,beta,beta

    movq %rdi, %r8                 # r8 = n
    movq %rsi, %r9                 # r9 = m
    movq %rdx, %r10                # r10 = C
    movq %rcx, %r11                # r11 = A

    xorq %r12, %r12                # i = 0

.Li_loop:
    cmpq %r8, %r12
    jge .Ldone

    # rowC_i = C + i*n
    movq %r12, %rax
    imulq %r8, %rax
    leaq (%r10,%rax,8), %r13

    # rowA_i = A + i*m
    movq %r12, %rax
    imulq %r9, %rax
    leaq (%r11,%rax,8), %r14

    leaq 1(%r12), %r15              # count = i+1

    # ---------------- scale: C[i][0..i] *= beta ----------------
    xorq %rbx, %rbx                 # j = 0
.Lscale4:
    leaq 4(%rbx), %rax
    cmpq %r15, %rax
    jg .Lscale_tail
    vmovupd (%r13,%rbx,8), %ymm0
    vmulpd %ymm9, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rbx,8)
    movq %rax, %rbx
    jmp .Lscale4
.Lscale_tail:
    cmpq %r15, %rbx
    jge .Lscale_done
    vmovsd (%r13,%rbx,8), %xmm0
    vmulsd %xmm9, %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%rbx,8)
    incq %rbx
    jmp .Lscale_tail
.Lscale_done:

    # ---------------- j loop: dot products and accumulate ----------------
    xorq %rbx, %rbx                 # j = 0
.Lj_loop:
    cmpq %r15, %rbx
    jge .Li_next

    # rowA_j = A + j*m
    movq %rbx, %rax
    imulq %r9, %rax
    leaq (%r11,%rax,8), %rcx

    vxorpd %ymm0, %ymm0, %ymm0       # accumulator = 0
    xorq %rdx, %rdx                  # k = 0
.Ldot4:
    leaq 4(%rdx), %rax
    cmpq %r9, %rax
    jg .Ldot_reduce
    vmovupd (%r14,%rdx,8), %ymm1
    vmovupd (%rcx,%rdx,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    movq %rax, %rdx
    jmp .Ldot4
.Ldot_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0[0] = full vectorized sum
.Ldot_tail:
    cmpq %r9, %rdx
    jge .Ldot_end
    vmovsd (%r14,%rdx,8), %xmm1
    vmovsd (%rcx,%rdx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    jmp .Ldot_tail
.Ldot_end:
    vmulsd %xmm8, %xmm0, %xmm0            # alpha * dot
    vaddsd (%r13,%rbx,8), %xmm0, %xmm0    # + C[i][j]
    vmovsd %xmm0, (%r13,%rbx,8)

    incq %rbx
    jmp .Lj_loop

.Li_next:
    incq %r12
    jmp .Li_loop

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size syrk, .-syrk
