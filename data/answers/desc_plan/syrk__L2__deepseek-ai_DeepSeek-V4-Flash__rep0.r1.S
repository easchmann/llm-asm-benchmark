    .text
    .globl syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A

syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = m
    movq    %rdx, %r14          # r14 = C
    movq    %rcx, %r15          # r15 = A

    # move alpha and beta into callee-saved XMM registers (we only need scalar forms)
    movsd   %xmm0, %xmm8        # xmm8 = alpha
    movsd   %xmm1, %xmm9        # xmm9 = beta

    # r11 = m*8 (row stride in bytes)
    imulq   $8, %r13, %r11

    # outer loop: i = 0 .. n-1
    xorl    %ebx, %ebx          # i = 0
.L_outer:
    cmpq    %r12, %rbx
    jge     .L_done

    # inner loop: j = 0 .. i
    xorl    %ebp, %ebp          # j = 0
.L_inner:
    cmpq    %rbx, %rbp
    jg      .L_next_i

    # compute addresses
    # A_i = A + i*m*8 = r15 + rbx*r11
    movq    %r15, %r8
    imulq   %r11, %rbx, %rdx    # rdx = i*m*8 (temp)
    addq    %rdx, %r8           # r8 = row i

    # A_j = A + j*m*8
    movq    %r15, %r9
    imulq   %r11, %rbp, %rdx
    addq    %rdx, %r9           # r9 = row j

    # vector dot product
    vxorpd  %ymm0, %ymm0, %ymm0   # acc = 0 (ymm0)
    xorl    %r10d, %r10d          # k = 0
    movq    %r13, %rcx            # m
    shrq    $2, %rcx              # m/4 (number of full vectors)
    jz      .L_scalar_remainder_pre

.L_vec_loop:
    vmovupd (%r8,%r10,8), %ymm1
    vmovupd (%r9,%r10,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %r10
    decq    %rcx
    jnz     .L_vec_loop

    # horizontal reduction of ymm0 -> scalar in xmm7
    vhaddpd %ymm0, %ymm0, %ymm0      # ymm0[0] = sum of pairs
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0      # ymm0[0] = total sum
    # now xmm0 (low 64 bits) contains the sum
    movsd   %xmm0, %xmm7             # move to xmm7 as scalar dot (use movsd, not vmovsd)
    jmp     .L_check_rem

.L_scalar_remainder_pre:
    vxorpd  %xmm7, %xmm7, %xmm7  # dot = 0

.L_check_rem:
    # handle remainder (m % 4)
    movq    %r13, %rax
    andl    $3, %eax
    jz      .L_dot_done

    movq    %r10, %rdx           # start at k = already processed
.L_rem_loop:
    movsd   (%r8,%rdx,8), %xmm1
    movsd   (%r9,%rdx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm7
    incq    %rdx
    decl    %eax
    jnz     .L_rem_loop

.L_dot_done:
    # now xmm7 contains dot = A[i,:] * A[j,:]

    # load C(i,j)
    movq    %r14, %rcx
    imulq   %r12, %rbx, %rdx     # i*n
    addq    %rbp, %rdx
    shlq    $3, %rdx
    addq    %rdx, %rcx           # &C[i*n+j]

    movsd   (%rcx), %xmm4        # oldC

    # tmp = alpha * dot
    mulsd   %xmm8, %xmm7         # xmm7 = alpha * dot
    # tmp += beta * oldC
    mulsd   %xmm9, %xmm4         # beta * oldC
    addsd   %xmm4, %xmm7

    movsd   %xmm7, (%rcx)        # store result

    # next j
    incq    %rbp
    jmp     .L_inner

.L_next_i:
    incq    %rbx
    jmp     .L_outer

.L_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
