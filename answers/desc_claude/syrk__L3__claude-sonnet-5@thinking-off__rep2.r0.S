# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# For i in [0, n), j in [0, i]:
#   C[i,j] = beta*C[i,j] + alpha * sum_{k=0..m-1} A[i,k]*A[j,k]

.globl syrk
.type syrk,@function
syrk:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    # save args
    movq    %rdi, %r8        # n
    movq    %rsi, %r9        # m
    movq    %rdx, %r10       # C
    movq    %rcx, %r11       # A

    # broadcast alpha, beta into xmm registers for scalar use
    movsd   %xmm0, %xmm8     # alpha
    movsd   %xmm1, %xmm9     # beta

    testq   %r8, %r8
    jle     .Ldone

    xorq    %r12, %r12       # i = 0
.Lrow_loop:
    cmpq    %r8, %r12
    jge     .Ldone

    # row A_i pointer = A + i*m*8
    movq    %r12, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %r13   # A_i base

    # C row i base
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%r10,%rax,8), %r14   # C_i base

    xorq    %r15, %r15       # j = 0
.Lcol_loop:
    cmpq    %r12, %r15
    jg      .Lcol_done        # j > i -> done with this row

    # row A_j pointer = A + j*m*8
    movq    %r15, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %rbp   # A_j base

    # compute dot product sum_{k=0}^{m-1} A_i[k]*A_j[k]
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator vector
    xorq    %rbx, %rbx            # k = 0
    movq    %r9, %rcx
    andq    $-4, %rcx             # m rounded down to multiple of 4

.Ldot_vec_loop:
    cmpq    %rcx, %rbx
    jge     .Ldot_vec_done
    vmovupd (%r13,%rbx,8), %ymm1
    vmovupd (%rbp,%rbx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rbx
    jmp     .Ldot_vec_loop

.Ldot_vec_done:
    # horizontal sum of ymm0 into xmm3 (scalar)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm3, %xmm3   # dummy to keep tool happy
    movsd   %xmm0, %xmm3

.Ldot_scalar_loop:
    cmpq    %r9, %rbx
    jge     .Ldot_done
    movsd   (%r13,%rbx,8), %xmm4
    movsd   (%rbp,%rbx,8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    incq    %rbx
    jmp     .Ldot_scalar_loop

.Ldot_done:
    # xmm3 = dot product
    mulsd   %xmm8, %xmm3          # alpha * dot
    movsd   (%r14,%r15,8), %xmm4  # C[i,j]
    mulsd   %xmm9, %xmm4          # beta * C[i,j]
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r14,%r15,8)

    incq    %r15
    jmp     .Lcol_loop

.Lcol_done:
    incq    %r12
    jmp     .Lrow_loop

.Ldone:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    vzeroupper
    ret

    .size syrk,.-syrk
