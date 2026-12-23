# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
#
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [stack] = r
#
# s = A^T * r  (length m), zero-initialized then accumulated per row
# q = A * p    (length n)

.globl bicg
.text
bicg:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    movq %rdi, %r12      # m
    movq %rsi, %r13      # n
    movq %rdx, %r14      # A
    movq %rcx, %r15      # s
    movq %r8,  %rbp      # q
    movq %r9,  %rbx      # p
    movq 56(%rsp), %r9   # r

    # zero s[0..m-1]
    xorq %rax, %rax
    vxorpd %ymm0, %ymm0, %ymm0
.zero_s_loop:
    cmpq %r12, %rax
    jge .zero_s_done
    movq %r12, %r10
    subq %rax, %r10
    cmpq $4, %r10
    jl .zero_s_tail
    vmovupd %ymm0, (%r15,%rax,8)
    addq $4, %rax
    jmp .zero_s_loop
.zero_s_tail:
    movq $0, (%r15,%rax,8)
    incq %rax
    jmp .zero_s_loop
.zero_s_done:

    xorq %r10, %r10      # i = 0
.row_loop:
    cmpq %r13, %r10
    jge .done

    movq %r10, %rax
    imulq %r12, %rax
    leaq (%r14,%rax,8), %r8     # row pointer

    vbroadcastsd (%r9,%r10,8), %ymm1   # r_i broadcast
    vxorpd %ymm2, %ymm2, %ymm2          # q accumulator (vector)
    vxorpd %xmm8, %xmm8, %xmm8          # q accumulator (scalar tail)

    xorq %rax, %rax
.col_loop:
    movq %r12, %rcx
    subq %rax, %rcx
    cmpq $4, %rcx
    jl .col_tail

    vmovupd (%r8,%rax,8), %ymm3
    vmovupd (%rbx,%rax,8), %ymm4

    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    vmulpd %ymm3, %ymm1, %ymm6
    vmovupd (%r15,%rax,8), %ymm7
    vaddpd %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r15,%rax,8)

    addq $4, %rax
    jmp .col_loop

.col_tail:
    cmpq %r12, %rax
    jge .col_done

    movsd (%r8,%rax,8), %xmm3
    movsd (%rbx,%rax,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm8

    movsd (%r8,%rax,8), %xmm5
    movsd (%r9,%r10,8), %xmm6
    mulsd %xmm6, %xmm5
    movsd (%r15,%rax,8), %xmm7
    addsd %xmm5, %xmm7
    movsd %xmm7, (%r15,%rax,8)

    incq %rax
    jmp .col_tail

.col_done:
    vextractf128 $1, %ymm2, %xmm9
    vaddpd %xmm9, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    addsd %xmm8, %xmm2
    movsd %xmm2, (%rbp,%r10,8)

    incq %r10
    jmp .row_loop

.done:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
