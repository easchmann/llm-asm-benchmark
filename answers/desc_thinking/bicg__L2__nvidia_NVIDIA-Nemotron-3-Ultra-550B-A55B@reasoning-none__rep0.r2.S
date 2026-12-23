.section .text
.global bicg
.type bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
bicg:
    # Prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments (System V AMD64 ABI):
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+48] = r
    movq %rdi, %r10        # r10 = m
    movq %rsi, %r11        # r11 = n
    movq %rdx, %r12        # r12 = A
    movq %rcx, %r13        # r13 = s
    movq %r8, %r14         # r14 = q
    movq %r9, %r15         # r15 = p
    movq 56(%rsp), %rbp    # rbp = r (6 saved regs * 8 = 48 bytes offset + 8 for return addr = 56)

    # ------------------------------------------------------------
    # 1. Compute q = A * p   (q: n, A: n x m, p: m)
    # ------------------------------------------------------------
    xorq %rax, %rax                # row index i = 0
    testq %r11, %r11
    jz .L_q_done

.L_q_outer:
    # rdi = A + i * m * 8
    movq %rax, %rdi
    imulq %r10, %rdi               # rdi = i * m
    leaq (%r12,%rdi,8), %rdi       # rdi = A + i*m*8

    # Dot product of A[i] (len m) and p (len m)
    xorq %rdx, %rdx                # element index j = 0
    xorpd %xmm0, %xmm0             # accumulator
    testq %r10, %r10
    jz .L_q_store

    # Vectorized: 2 doubles per iteration (SSE2)
    movq %r10, %rcx
    shrq $1, %rcx                  # rcx = m/2
    jz .L_q_scalar

.L_q_vec:
    movupd (%rdi,%rdx,8), %xmm1    # load 2 doubles from A[i] + j
    movupd (%r15,%rdx,8), %xmm2    # load 2 doubles from p + j
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    addq $2, %rdx
    decq %rcx
    jnz .L_q_vec

.L_q_scalar:
    testb $1, %r10b                # if m odd
    jz .L_q_hadd
    movsd (%rdi,%rdx,8), %xmm1
    mulsd (%r15,%rdx,8), %xmm1
    addsd %xmm1, %xmm0

.L_q_hadd:
    # Horizontal add of xmm0 (sum of 2 doubles)
    movapd %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r14,%rax,8)     # store q[i]

.L_q_store:
    incq %rax
    cmpq %r11, %rax
    jne .L_q_outer

.L_q_done:

    # ------------------------------------------------------------
    # 2. Compute s = A^T * r   (s: m, A: n x m, r: n)
    # ------------------------------------------------------------
    # Initialize s to zero
    xorq %rax, %rax
    xorpd %xmm0, %xmm0
    testq %r10, %r10
    jz .L_s_done
.L_s_init:
    movapd %xmm0, (%r13,%rax,8)
    addq $2, %rax
    cmpq %r10, %rax
    jne .L_s_init

    # Outer loop over rows i = 0..n-1
    xorq %r8, %r8                  # i = 0
    xorq %rbx, %rbx                # i*m = 0
    testq %r11, %r11
    jz .L_s_done

.L_s_outer:
    movsd (%rbp,%r8,8), %xmm5      # r[i]
    leaq (%r12,%rbx,8), %rdi       # rdi = A + i*m*8

    # Broadcast r[i] to xmm4 = {r[i], r[i]}
    movapd %xmm5, %xmm4
    unpcklpd %xmm5, %xmm4

    # Inner loop over columns j, 2 at a time
    movq %r10, %rcx
    shrq $1, %rcx                  # rcx = m/2
    jz .L_s_rem
    xorq %rsi, %rsi                # byte offset = 0

.L_s_vec:
    movupd (%rdi,%rsi), %xmm1      # load A[i][j], A[i][j+1]
    mulpd %xmm4, %xmm1             # *= r[i]
    addpd (%r13,%rsi), %xmm1       # += s[j], s[j+1]
    movapd %xmm1, (%r13,%rsi)      # store back
    addq $16, %rsi                 # advance by 2 doubles (16 bytes)
    decq %rcx
    jnz .L_s_vec

.L_s_rem:
    testb $1, %r10b                # if m odd
    jz .L_s_next
    movsd (%rdi,%rsi), %xmm1
    mulsd %xmm5, %xmm1
    addsd (%r13,%rsi), %xmm1
    movsd %xmm1, (%r13,%rsi)

.L_s_next:
    incq %r8
    addq %r10, %rbx                # rbx += m
    cmpq %r11, %r8
    jne .L_s_outer

.L_s_done:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size bicg, .-bicg
