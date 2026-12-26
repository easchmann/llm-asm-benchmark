.globl heat3d
.text

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    subq $8, %rsp

    movq %rsi, %r12             # n
    movq %rdx, %r13             # A
    movq %rcx, %r14             # B
    movq %rdi, %rbx             # tsteps

    # strides
    movq %r12, %rax
    imulq %r12, %rax
    shlq $3, %rax
    movq %rax, %r15             # i_stride = n*n*8

    movq %r12, %rax
    shlq $3, %rax
    movq %rax, %r11             # j_stride = n*8

    movq %r12, %rbp
    subq $2, %rbp               # n-2 (last interior index)

    vbroadcastsd .L_scale(%rip), %ymm15

.Ltloop:
    testq %rbx, %rbx
    jz .Ldone
    decq %rbx

    # Sweep 1: B = f(A)
    movq $1, %r9                # i
.Li1:
    cmpq %rbp, %r9
    jg .Lend_i1

    movq $1, %rdx               # j
.Lj1:
    cmpq %rbp, %rdx
    jg .Lend_j1

    # compute pointers
    movq %r9, %rax
    imulq %r15, %rax
    movq %rdx, %rcx
    imulq %r11, %rcx
    leaq (%r13,%rax,%rcx), %rsi    # A_cur
    leaq (%r14,%rax,%rcx), %rdi    # B_cur

    movq %r9, %rax
    decq %rax
    imulq %r15, %rax
    leaq (%r13,%rax,%rcx), %r8     # A_prev_i

    movq %r9, %rax
    incq %rax
    imulq %r15, %rax
    leaq (%r13,%rax,%rcx), %r10    # A_next_i

    movq %rdx, %rax
    decq %rax
    imulq %r11, %rax
    movq %r9, %rcx
    imulq %r15, %rcx
    leaq (%r13,%rcx,%rax), %r12    # A_prev_j

    movq %rdx, %rax
    incq %rax
    imulq %r11, %rax
    movq %r9, %rcx
    imulq %r15, %rcx
    leaq (%r13,%rcx,%rax), %rbp2   # use rbp? we need another reg. Use stack.

    # Save A_next_j on stack
    subq $8, %rsp
    movq %rbp2, (%rsp)

    # k loop
    movq $1, %rcx               # k
    # vector loop while k+3 <= n-2  => k <= n-5
    movq %rbp, %rax
    subq $4, %rax
.Lk1_vec:
    cmpq %rax, %rcx
    jg .Lk1_scalar

    # vectors for left, center, right
    leaq -8(%rsi), %rsi_ptr
    # but we need to preserve rsi. Use rbx? no, rbx is tsteps.
    # We'll use tmp registers.
    movq %rsi, %r9tmp            # store A_cur
    # Actually let's just load:
    vmovupd -8(%rsi), %ymm0     # left (k-1)
    vmovupd (%rsi), %ymm1       # center
    vmovupd 8(%rsi), %ymm2      # right

    # i-neighbors: A_prev_i, A_next_i
    vmovupd (%r8), %ymm3        # A[i-1][j][k]
    vmovupd (%r10), %ymm4       # A[i+1][j][k]

    # j-neighbors
    vmovupd (%r12), %ymm5       # A[i][j-1][k]
    movq (%rsp), %rax
    vmovupd (%rax), %ymm6       # A[i][j+1][k]

    # compute B = 0.125*(sum - 2*center) + center
    vaddpd %ymm3, %ymm4, %ymm7
    vaddpd %ymm5, %ymm6, %ymm8
    vaddpd %ymm7, %ymm8, %ymm7   # sum of i and j neighbors
    vaddpd %ymm0, %ymm2, %ymm8   # left+right
    vaddpd %ymm7, %ymm8, %ymm7   # total sum
    vmulpd %ymm1, %ymm15, %ymm8  # ??? actually use the formula:
    # B = 0.125*(left+right+prev_i+next_i+prev_j+next_j - 2*center) + center
    # = 0.125*(sum_all - 6*center) + center? No: -2*center from the k diff, but i,j diffs also have -2*center.
    # Correct formula: B = center + 0.125*(left+right-2*center + prev_i+next_i-2*center + prev_j+next_j-2*center)
    # = center + 0.125*(sum_all - 6*center) = 0.125*sum_all - 0.75*center + center = 0.125*sum_all - 0.25*center? Wait:
    # 0.125*sum_all - 0.125*6*center + center = 0.125*sum_all - 0.75*center + 1*center = 0.125*sum_all + 0.25*center.
    # Alternatively use the plan: 0.125*(left+right-2*center) then add center, and do the same for i,j.
    # Simplest: compute sum_all - 6*center, multiply by 0.125, add center.
    # Sum_all = left+right+prev_i+next_i+prev_j+next_j
    vaddpd %ymm0, %ymm2, %ymm7   # left+right
    vaddpd %ymm3, %ymm4, %ymm8   # prev_i+next_i
    vaddpd %ymm5, %ymm6, %ymm9   # prev_j+next_j
    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm7, %ymm9, %ymm7   # sum_all

    vmulpd %ymm1, %ymm15, %ymm8  # 0.125*center? We need 6*center.
    # Use a different approach:
    vaddpd %ymm1, %ymm1, %ymm9   # 2*center
    vaddpd %ymm9, %ymm9, %ymm9   # 4*center
    vaddpd %ymm1, %ymm9, %ymm9   # 5*center? Actually we need 6*center.
    vaddpd %ymm1, %ymm9, %ymm9   # 6*center
    vsubpd %ymm9, %ymm7, %ymm7   # sum_all - 6*center
    vmulpd %ymm15, %ymm7, %ymm7  # *0.125
    vaddpd %ymm1, %ymm7, %ymm7   # + center
    vmovupd %ymm7, (%rdi)

    # advance pointers by 32 bytes (4 doubles)
    addq $32, %rsi
    addq $32, %rdi
    addq $32, %r8
    addq $32, %r10
    addq $32, %r12
    movq (%rsp), %rax
    addq $32, %rax
    movq %rax, (%rsp)

    addq $4, %rcx
    jmp .Lk1_vec

.Lk1_scalar:
    # scalar loop for remaining k
.Lk1_scalar_loop:
    cmpq %rbp, %rcx
    jg .Lend_k1

    # scalar computation
    movsd -8(%rsi), %xmm0       # left
    movsd (%rsi), %xmm1         # center
    movsd 8(%rsi), %xmm2        # right
    movsd (%r8), %xmm3          # prev_i
    movsd (%r10), %xmm4         # next_i
    movsd (%r12), %xmm5         # prev_j
    movq (%rsp), %rax
    movsd (%rax), %xmm6         # next_j

    addsd %xmm0, %xmm2
    addsd %xmm3, %xmm4
    addsd %xmm5, %xmm6
    addsd %xmm2, %xmm4
    addsd %xmm4, %xmm6          # sum_all

    movsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7          # 6*center

    subsd %xmm7, %xmm6
    mulsd .L_scale(%rip), %xmm6
    addsd %xmm1, %xmm6
    movsd %xmm6, (%rdi)

    addq $8, %rsi
    addq $8, %rdi
    addq $8, %r8
    addq $8, %r10
    addq $8, %r12
    movq (%rsp), %rax
    addq $8, %rax
    movq %rax, (%rsp)

    incq %rcx
    jmp .Lk1_scalar_loop

.Lend_k1:
    addq $8, %rsp               # remove stack space
    incq %rdx
    jmp .Lj1

.Lend_j1:
    incq %r9
    jmp .Li1

.Lend_i1:

    # Sweep 2: A = f(B)
    movq $1, %r9                # i
.Li2:
    cmpq %rbp, %r9
    jg .Lend_i2

    movq $1, %rdx               # j
.Lj2:
    cmpq %rbp, %rdx
    jg .Lend_j2

    # compute pointers (swap roles: A<->B)
    movq %r9, %rax
    imulq %r15, %rax
    movq %rdx, %rcx
    imulq %r11, %rcx
    leaq (%r14,%rax,%rcx), %rsi    # B_cur (source)
    leaq (%r13,%rax,%rcx), %rdi    # A_cur (dest)

    leaq -(%r15)(%rsi), %r8        # B_prev_i
    leaq (%r15)(%rsi), %r10        # B_next_i

    movq %rdx, %rax
    decq %rax
    imulq %r11, %rax
    leaq (%rsi,%rax), %r12         # B_prev_j
    movq %rdx, %rax
    incq %rax
    imulq %r11, %rax
    leaq (%rsi,%rax), %rbp2
    subq $8, %rsp
    movq %rbp2, (%rsp)

    movq $1, %rcx
    movq %rbp, %rax
    subq $4, %rax
.Lk2_vec:
    cmpq %rax, %rcx
    jg .Lk2_scalar

    vmovupd -8(%rsi), %ymm0
    vmovupd (%rsi), %ymm1
    vmovupd 8(%rsi), %ymm2
    vmovupd (%r8), %ymm3
    vmovupd (%r10), %ymm4
    vmovupd (%r12), %ymm5
    movq (%rsp), %rax
    vmovupd (%rax), %ymm6

    vaddpd %ymm0, %ymm2, %ymm7
    vaddpd %ymm3, %ymm4, %ymm8
    vaddpd %ymm5, %ymm6, %ymm9
    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm7, %ymm9, %ymm7

    vaddpd %ymm1, %ymm1, %ymm9
    vaddpd %ymm9, %ymm9, %ymm9
    vaddpd %ymm1, %ymm9, %ymm9
    vaddpd %ymm1, %ymm9, %ymm9
    vsubpd %ymm9, %ymm7, %ymm7
    vmulpd %ymm15, %ymm7, %ymm7
    vaddpd %ymm1, %ymm7, %ymm7
    vmovupd %ymm7, (%rdi)

    addq $32, %rsi
    addq $32, %rdi
    addq $32, %r8
    addq $32, %r10
    addq $32, %r12
    movq (%rsp), %rax
    addq $32, %rax
    movq %rax, (%rsp)

    addq $4, %rcx
    jmp .Lk2_vec

.Lk2_scalar:
.Lk2_scalar_loop:
    cmpq %rbp, %rcx
    jg .Lend_k2

    movsd -8(%rsi), %xmm0
    movsd (%rsi), %xmm1
    movsd 8(%rsi), %xmm2
    movsd (%r8), %xmm3
    movsd (%r10), %xmm4
    movsd (%r12), %xmm5
    movq (%rsp), %rax
    movsd (%rax), %xmm6

    addsd %xmm0, %xmm2
    addsd %xmm3, %xmm4
    addsd %xmm5, %xmm6
    addsd %xmm2, %xmm4
    addsd %xmm4, %xmm6

    movsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7
    addsd %xmm1, %xmm7

    subsd %xmm7, %xmm6
    mulsd .L_scale(%rip), %xmm6
    addsd %xmm1, %xmm6
    movsd %xmm6, (%rdi)

    addq $8, %rsi
    addq $8, %rdi
    addq $8, %r8
    addq $8, %r10
    addq $8, %r12
    movq (%rsp), %rax
    addq $8, %rax
    movq %rax, (%rsp)

    incq %rcx
    jmp .Lk2_scalar_loop

.Lend_k2:
    addq $8, %rsp               # remove stack space
    incq %rdx
    jmp .Lj2

.Lend_j2:
    incq %r9
    jmp .Li2

.Lend_i2:

    jmp .Ltloop

.Ldone:
    addq $8, %rsp
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
.align 8
.L_scale:
    .double 0.125
