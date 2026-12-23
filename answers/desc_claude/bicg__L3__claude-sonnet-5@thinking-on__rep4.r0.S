# bicg: void bicg(long m, long n, const double *A, double *s, double *q,
#                  const double *p, const double *r)
#
#   s = A^T * r      (s has m elements)
#   q = A * p        (q has n elements)
#
# A is n x m, row-major: A[i*m + j]

    .text
    .globl bicg
    .type bicg,@function
bicg:
    # 7th argument (r) is on the stack at [rsp+8] on entry
    movq 8(%rsp), %r11        # r11 = r pointer

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r13           # r13 = m
    movq %rsi, %r12           # r12 = n
    movq %rdx, %rbx           # rbx = A  (current row pointer)
    movq %rcx, %r14           # r14 = s
    movq %r8,  %r15           # r15 = q  (current q element pointer)
    movq %r9,  %rbp           # rbp = p

    leaq (,%r13,8), %r9       # r9 = m*8  (row size in bytes / s size in bytes)

    # ---- zero s[0..m-1] ----
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rax, %rax
.Lzero_vec:
    leaq 32(%rax), %rdx
    cmpq %r9, %rdx
    ja .Lzero_tail
    vmovupd %ymm0, (%r14,%rax)
    movq %rdx, %rax
    jmp .Lzero_vec
.Lzero_tail:
    cmpq %r9, %rax
    jae .Lzero_done
    vmovsd %xmm0, (%r14,%rax)
    addq $8, %rax
    jmp .Lzero_tail
.Lzero_done:

    # ---- main loop over rows i = 0..n-1 ----
    xorq %rsi, %rsi            # rsi = i
.Lrow_loop:
    cmpq %r12, %rsi
    jae .Lrow_done

    vbroadcastsd (%r11), %ymm4 # broadcast r[i]
    vxorpd %ymm3, %ymm3, %ymm3 # accumulator for q[i]

    xorq %rax, %rax            # rax = byte offset j within row
.Linner_vec:
    leaq 32(%rax), %rdx
    cmpq %r9, %rdx
    ja .Linner_tail
    vmovupd (%rbx,%rax), %ymm1   # A[i][j..j+3]
    vmovupd (%rbp,%rax), %ymm2   # p[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm5  # A*p
    vaddpd  %ymm5, %ymm3, %ymm3  # accumulate q sum
    vmulpd  %ymm1, %ymm4, %ymm6  # A*r[i]
    vmovupd (%r14,%rax), %ymm7   # s[j..j+3]
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r14,%rax)   # store updated s[j..j+3]
    movq %rdx, %rax
    jmp .Linner_vec
.Linner_tail:
    vextractf128 $1, %ymm3, %xmm1
    vaddpd %xmm1, %xmm3, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0 low = horizontal sum of q partial

.Lscalar_tail:
    cmpq %r9, %rax
    jae .Lscalar_done
    vmovsd (%rbx,%rax), %xmm2     # A element
    vmovsd (%rbp,%rax), %xmm1     # p element
    vmulsd %xmm2, %xmm1, %xmm1    # A*p
    vaddsd %xmm1, %xmm0, %xmm0    # accumulate q sum
    vmulsd %xmm2, %xmm4, %xmm5    # A*r[i]
    vmovsd (%r14,%rax), %xmm6     # s element
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%r14,%rax)     # store updated s element
    addq $8, %rax
    jmp .Lscalar_tail
.Lscalar_done:
    vmovsd %xmm0, (%r15)          # store q[i]

    addq %r9, %rbx                # advance A to next row
    addq $8, %r11                 # advance r pointer
    addq $8, %r15                 # advance q pointer
    incq %rsi
    jmp .Lrow_loop
.Lrow_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size bicg, .-bicg
