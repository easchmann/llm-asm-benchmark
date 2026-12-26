# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Args (SysV AMD64):
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A
#
# for i in 0..n-1:
#   for j in 0..i:
#     C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]

.text
.globl syrk
.type syrk,@function

syrk:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    # Save args into registers we control
    movq    %rdi, %r8          # n
    movq    %rsi, %r9          # m
    movq    %rdx, %r10         # C
    movq    %rcx, %r11         # A
    # alpha in xmm0, beta in xmm1 -- keep them, broadcast later per use

    testq   %r8, %r8
    jle     .Ldone
    testq   %r9, %r9
    jle     .Ldone

    # i loop: r12 = i
    xorq    %r12, %r12

.Li_loop:
    cmpq    %r8, %r12
    jge     .Ldone

    # rowA_i = A + i*m*8
    movq    %r12, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %r13     # r13 = &A[i][0]

    # rowC_i = C + i*n*8
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%r10,%rax,8), %rbp     # rbp = &C[i][0]

    # j loop: r14 = j, from 0 to i inclusive
    xorq    %r14, %r14

.Lj_loop:
    cmpq    %r12, %r14
    jg      .Li_next

    # rowA_j = A + j*m*8
    movq    %r14, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %r15     # r15 = &A[j][0]

    # compute dot product sum_k A[i][k]*A[j][k], k=0..m-1
    xorq    %rcx, %rcx              # k = 0

    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator vector (4 doubles)

    movq    %r9, %rdx
    andq    $-4, %rdx               # m rounded down to multiple of 4

.Lk_vec:
    cmpq    %rdx, %rcx
    jge     .Lk_tail_prep

    vmovupd (%r13,%rcx,8), %ymm3
    vmovupd (%r15,%rcx,8), %ymm4
    vfmadd231pd %ymm4, %ymm3, %ymm2

    addq    $4, %rcx
    jmp     .Lk_vec

.Lk_tail_prep:
    # horizontal sum of ymm2 into xmm2 (scalar)
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2      # xmm2[0] = sum

.Lk_tail:
    cmpq    %r9, %rcx
    jge     .Lk_done

    vmovsd  (%r13,%rcx,8), %xmm3
    vmovsd  (%r15,%rcx,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rcx
    jmp     .Lk_tail

.Lk_done:
    # xmm2 = dot product
    vmulsd  %xmm0, %xmm2, %xmm2      # * alpha

    # load C[i][j]
    vmovsd  (%rbp,%r14,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3      # * beta
    vaddsd  %xmm3, %xmm2, %xmm2

    vmovsd  %xmm2, (%rbp,%r14,8)

    incq    %r14
    jmp     .Lj_loop

.Li_next:
    incq    %r12
    jmp     .Li_loop

.Ldone:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size syrk,.-syrk
