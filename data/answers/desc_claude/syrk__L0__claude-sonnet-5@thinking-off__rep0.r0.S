# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Args (SysV):
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A
#
# for i in 0..n-1:
#   for j in 0..i: C[i*n+j] *= beta
#   for k in 0..m-1:
#     for j in 0..i: C[i*n+j] += alpha * A[i*m+k] * A[j*m+k]

.globl syrk
.type syrk,@function

syrk:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    # Save args into registers that survive
    movq %rdi, %r8          # n
    movq %rsi, %r9          # m
    movq %rdx, %r10         # C
    movq %rcx, %r11         # A

    # Broadcast alpha, beta into xmm registers kept throughout
    # alpha in xmm0, beta in xmm1 already; broadcast to ymm for vector use
    vmovsd %xmm0, %xmm0, %xmm0
    vmovsd %xmm1, %xmm1, %xmm1
    vbroadcastsd %xmm0, %ymm2    # alpha broadcast (ymm2)
    vbroadcastsd %xmm1, %ymm3    # beta broadcast (ymm3)
    vmovapd %xmm0, %xmm8         # keep alpha scalar in xmm8
    vmovapd %xmm1, %xmm9         # keep beta scalar in xmm9

    xorq %r12, %r12          # i = 0

.i_loop:
    cmpq %r8, %r12
    jge .done

    # row_C = C + i*n
    movq %r12, %rax
    imulq %r8, %rax
    leaq (%r10, %rax, 8), %r13   # r13 = &C[i*n]

    # row_A_i = A + i*m
    movq %r12, %rax
    imulq %r9, %rax
    leaq (%r11, %rax, 8), %r14   # r14 = &A[i*m]

    # number of elements to scale: i+1
    movq %r12, %r15
    incq %r15                 # r15 = i+1

    # ---- scale C[i*n + 0 .. i] by beta ----
    xorq %rax, %rax            # j = 0
    movq %r15, %rbx
    andq $-4, %rbx              # rbx = floor((i+1)/4)*4

.scale_vec_loop:
    cmpq %rbx, %rax
    jge .scale_tail
    vmovupd (%r13, %rax, 8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r13, %rax, 8)
    addq $4, %rax
    jmp .scale_vec_loop

.scale_tail:
    cmpq %r15, %rax
    jge .scale_done
    vmovsd (%r13, %rax, 8), %xmm4
    vmulsd %xmm9, %xmm4, %xmm4
    vmovsd %xmm4, (%r13, %rax, 8)
    incq %rax
    jmp .scale_tail

.scale_done:

    # ---- k loop ----
    xorq %rbp, %rbp            # k = 0

.k_loop:
    cmpq %r9, %rbp
    jge .i_next

    # a_ik = A[i*m + k]
    vmovsd (%r14, %rbp, 8), %xmm5
    # alpha_aik = alpha * a_ik  (scalar)
    vmulsd %xmm8, %xmm5, %xmm6   # xmm6 = alpha * a_ik
    # broadcast to ymm for vector use
    vbroadcastsd %xmm6, %ymm7    # ymm7 = alpha*a_ik broadcast

    # inner j loop: j = 0..i
    xorq %rax, %rax
    movq %r15, %rbx
    andq $-4, %rbx

    # A column pointer base: A[j*m + k], stride m between j's -> not contiguous
    # We'll compute address per j (can't vectorize load of A[j*m+k] easily since stride=m)
    # So vector loop here is only beneficial for C add; need gather-like load.
    # Do scalar loop fully for correctness and reasonable speed; but try to
    # vectorize using strided loads via 4 separate scalar loads then combine.

.j_vec_loop:
    cmpq %rbx, %rax
    jge .j_tail

    # load 4 A[j*m+k] values with stride m (in doubles)
    movq %rax, %rcx
    movq %rcx, %rdx
    imulq %r9, %rdx
    leaq (%r11, %rdx, 8), %rsi
    vmovsd (%rsi, %rbp, 8), %xmm10          # j+0
    leaq (%rsi, %r9, 8), %rsi
    vmovsd (%rsi, %rbp, 8), %xmm11          # j+1
    leaq (%rsi, %r9, 8), %rsi
    vmovsd (%rsi, %rbp, 8), %xmm12          # j+2
    leaq (%rsi, %r9, 8), %rsi
    vmovsd (%rsi, %rbp, 8), %xmm13          # j+3

    # pack into ymm: [xmm10, xmm11, xmm12, xmm13]
    vunpcklpd %xmm11, %xmm10, %xmm10        # [a0, a1]
    vunpcklpd %xmm13, %xmm12, %xmm12        # [a2, a3]
    vinsertf128 $1, %xmm12, %ymm10, %ymm10  # ymm10 = [a0,a1,a2,a3]

    vmulpd %ymm7, %ymm10, %ymm10            # ymm10 = alpha*a_ik * a_jk
    vmovupd (%r13, %rax, 8), %ymm4
    vaddpd %ymm10, %ymm4, %ymm4
    vmovupd %ymm4, (%r13, %rax, 8)

    addq $4, %rax
    jmp .j_vec_loop

.j_tail:
    cmpq %r15, %rax
    jge .k_next

    movq %rax, %rdx
    imulq %r9, %rdx
    addq %rbp, %rdx
    vmovsd (%r11, %rdx, 8), %xmm10
    vmulsd %xmm6, %xmm10, %xmm10
    vmovsd (%r13, %rax, 8), %xmm4
    vaddsd %xmm10, %xmm4, %xmm4
    vmovsd %xmm4, (%r13, %rax, 8)

    incq %rax
    jmp .j_tail

.k_next:
    incq %rbp
    jmp .k_loop

.i_next:
    incq %r12
    jmp .i_loop

.done:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    vzeroupper
    ret

.size syrk, .-syrk
