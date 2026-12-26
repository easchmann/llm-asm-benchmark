    .text
    .globl bicg

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
# 8(%rbp) = r

bicg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %r12        # m
    movq %rsi, %r13        # n
    movq %rdx, %r14        # A
    movq %rcx, %r15        # s
    movq %r8, %rbx         # q
    movq %r9, %r10         # p (use r10 for p to free r9)
    movq 16(%rbp), %r8     # r

    # Zero s[0..m-1]
    xorl %ecx, %ecx        # j = 0
    vxorpd %xmm0, %xmm0, %xmm0
zero_loop:
    cmpq %r12, %rcx
    jge zero_done
    movsd %xmm0, (%r15,%rcx,8)
    incq %rcx
    jmp zero_loop
zero_done:

    # Main loop over rows i = 0 .. n-1
    xorl %r10d, %r10d      # i = 0

main_loop:
    cmpq %r13, %r10
    jge main_done

    # Scalar accumulator for q[i]
    vxorpd %xmm7, %xmm7, %xmm7   # q_i = 0

    # Vector accumulator for q[i] (4 doubles)
    vxorpd %ymm0, %ymm0, %ymm0

    # Broadcast r[i] to all lanes of ymm2
    vbroadcastsd (%r8, %r10, 8), %ymm2

    # Row pointer = A + i*m
    movq %r10, %rax
    imulq %r12, %rax
    leaq (%r14, %rax, 8), %r11

    # Inner loop over columns j = 0 .. m-1
    xorl %edx, %edx        # j = 0

inner_loop:
    cmpq %r12, %rdx
    jge inner_done

    # Remaining = m - j
    movq %r12, %rax
    subq %rdx, %rax
    cmpq $4, %rax
    jl scalar_tail

    # ---- Process 4 doubles with AVX2 ----
    vmovupd (%r11, %rdx, 8), %ymm3   # vA
    vmovupd (%r10, %rdx, 8), %ymm4   # vp (p is in r10)

    # acc += vA * vp
    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0

    # s[j..j+3] += r[i] * vA
    vmovupd (%r15, %rdx, 8), %ymm5   # vS
    vmulpd %ymm2, %ymm3, %ymm6       # tmp = r[i] * vA
    vaddpd %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%r15, %rdx, 8)

    addq $4, %rdx
    jmp inner_loop

scalar_tail:
    # Process one double
    movsd (%r11, %rdx, 8), %xmm3   # a
    movsd (%r10, %rdx, 8), %xmm4   # pj

    # q_i += a * pj
    movsd %xmm3, %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm7

    # s[j] += r[i] * a
    movsd (%r15, %rdx, 8), %xmm5   # s_j
    mulsd %xmm2, %xmm3             # xmm3 = r[i] * a
    addsd %xmm3, %xmm5
    movsd %xmm5, (%r15, %rdx, 8)

    incq %rdx
    jmp inner_loop

inner_done:
    # Reduce ymm0 (4 doubles) to scalar and add to xmm7
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0      # (low0+high0, low1+high1)
    vhaddpd %xmm0, %xmm0, %xmm0     # both lanes equal sum
    vaddsd %xmm0, %xmm7, %xmm7      # q_i complete

    # Store q[i]
    movsd %xmm7, (%rbx, %r10, 8)

    incq %r10
    jmp main_loop

main_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
