.globl gemver
.text

gemver:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $112, %rsp

    # Save arguments
    movq %rdi, %rbx              # n
    movsd %xmm0, -48(%rbp)       # alpha
    movsd %xmm1, -56(%rbp)       # beta
    movq %rsi, %r12              # A
    movq %rdx, %r13              # u1
    movq %rcx, %r14              # v1
    movq %r8, %r15               # u2
    movq %r9, -64(%rbp)          # v2
    movq 16(%rbp), %rax
    movq %rax, -72(%rbp)         # w
    movq 24(%rbp), %rax
    movq %rax, -80(%rbp)         # x
    movq 32(%rbp), %rax
    movq %rax, -88(%rbp)         # y
    movq 40(%rbp), %rax
    movq %rax, -96(%rbp)         # z

    # Allocate temporary array for A^T*y (n doubles)
    movq %rbx, %rax
    shlq $3, %rax                # n*8
    addq $31, %rax
    andq $-32, %rax
    subq %rax, %rsp
    movq %rsp, %r10              # tmp pointer
    movq %r10, -104(%rbp)

    # ------------------------------------------------------------
    # Step 1: A += u1*v1^T + u2*v2^T
    # ------------------------------------------------------------
    movq -64(%rbp), %r9          # v2
    xorl %esi, %esi              # i = 0
.LA_i:
    cmpq %rbx, %rsi
    jge .LA_done

    vbroadcastsd (%r13,%rsi,8), %ymm1   # u1[i]
    vbroadcastsd (%r15,%rsi,8), %ymm2   # u2[i]

    # rowA = A + i*n
    movq %rsi, %rcx
    imulq %rbx, %rcx
    leaq (%r12,%rcx,8), %rdi

    xorl %edx, %edx              # j = 0
.LA_j:
    leaq 4(%rdx), %rax
    cmpq %rbx, %rax
    jg .LA_tail

    vmovupd (%r14,%rdx,8), %ymm3 # v1[j..j+3]
    vmovupd (%r9,%rdx,8), %ymm4  # v2[j..j+3]
    vmulpd %ymm1, %ymm3, %ymm3
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd (%rdi,%rdx,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi,%rdx,8)

    addq $4, %rdx
    jmp .LA_j

.LA_tail:
    cmpq %rbx, %rdx
    jge .LA_j_done
    movsd (%r13,%rsi,8), %xmm6   # u1[i]
    movsd (%r15,%rsi,8), %xmm7   # u2[i]
.LA_tail_loop:
    cmpq %rbx, %rdx
    jge .LA_j_done
    movsd (%r14,%rdx,8), %xmm3
    movsd (%r9,%rdx,8), %xmm4
    mulsd %xmm6, %xmm3
    mulsd %xmm7, %xmm4
    addsd %xmm4, %xmm3
    addsd (%rdi,%rdx,8), %xmm3
    movsd %xmm3, (%rdi,%rdx,8)
    incq %rdx
    jmp .LA_tail_loop

.LA_j_done:
    incq %rsi
    jmp .LA_i
.LA_done:

    # ------------------------------------------------------------
    # Step 2: tmp = A^T * y, then x = x + beta*tmp + z
    # ------------------------------------------------------------
    # Zero tmp
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %ecx, %ecx
.L_zero_t:
    leaq 4(%rcx), %rax
    cmpq %rbx, %rax
    jg .L_zero_t_tail
    vmovupd %ymm0, (%r10,%rcx,8)
    addq $4, %rcx
    jmp .L_zero_t
.L_zero_t_tail:
    cmpq %rbx, %rcx
    jge .L_zero_t_done
    movsd %xmm0, (%r10,%rcx,8)
    incq %rcx
    jmp .L_zero_t_tail
.L_zero_t_done:

    # tmp[j] = sum_i A[i][j] * y[i]
    movq -88(%rbp), %r13         # y
    xorl %esi, %esi
.L_t_i:
    cmpq %rbx, %rsi
    jge .L_t_done

    vbroadcastsd (%r13,%rsi,8), %ymm1   # y[i]
    # rowA = A + i*n
    movq %rsi, %rcx
    imulq %rbx, %rcx
    leaq (%r12,%rcx,8), %rdi

    xorl %edx, %edx
.L_t_j:
    leaq 4(%rdx), %rax
    cmpq %rbx, %rax
    jg .L_t_tail

    vmovupd (%rdi,%rdx,8), %ymm2  # A[i][j..j+3]
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%r10,%rdx,8), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r10,%rdx,8)

    addq $4, %rdx
    jmp .L_t_j

.L_t_tail:
    cmpq %rbx, %rdx
    jge .L_t_j_done
    movsd (%r13,%rsi,8), %xmm5
.L_t_tail_loop:
    cmpq %rbx, %rdx
    jge .L_t_j_done
    movsd (%rdi,%rdx,8), %xmm2
    mulsd %xmm5, %xmm2
    addsd (%r10,%rdx,8), %xmm2
    movsd %xmm2, (%r10,%rdx,8)
    incq %rdx
    jmp .L_t_tail_loop

.L_t_j_done:
    incq %rsi
    jmp .L_t_i
.L_t_done:

    # x = x + beta * tmp + z
    movsd -56(%rbp), %xmm13      # beta
    vbroadcastsd %xmm13, %ymm14
    movq -80(%rbp), %r13         # x
    movq -96(%rbp), %r14         # z

    xorl %ecx, %ecx
.L_x_update:
    leaq 4(%rcx), %rax
    cmpq %rbx, %rax
    jg .L_x_tail

    vmovupd (%r10,%rcx,8), %ymm0  # tmp
    vmulpd %ymm14, %ymm0, %ymm0   # beta*tmp
    vmovupd (%r13,%rcx,8), %ymm1  # x
    vaddpd %ymm0, %ymm1, %ymm0
    vmovupd (%r14,%rcx,8), %ymm2  # z
    vaddpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rcx,8)

    addq $4, %rcx
    jmp .L_x_update

.L_x_tail:
    cmpq %rbx, %rcx
    jge .L_x_done
.L_x_tail_loop:
    cmpq %rbx, %rcx
    jge .L_x_done
    movsd (%r10,%rcx,8), %xmm0
    mulsd %xmm13, %xmm0
    addsd (%r13,%rcx,8), %xmm0
    addsd (%r14,%rcx,8), %xmm0
    movsd %xmm0, (%r13,%rcx,8)
    incq %rcx
    jmp .L_x_tail_loop
.L_x_done:

    # ------------------------------------------------------------
    # Step 3: w = w + alpha * (A * x)
    # ------------------------------------------------------------
    movsd -48(%rbp), %xmm12      # alpha
    movq -72(%rbp), %r15         # w
    # r13 still points to x

    xorl %esi, %esi
.L_w_i:
    cmpq %rbx, %rsi
    jge .L_w_done

    # rowA = A + i*n
    movq %rsi, %rcx
    imulq %rbx, %rcx
    leaq (%r12,%rcx,8), %rdi

    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator
    vxorpd %xmm2, %xmm2, %xmm2   # scalar tail accumulator

    xorl %edx, %edx
.L_w_j:
    leaq 4(%rdx), %rax
    cmpq %rbx, %rax
    jg .L_w_tail

    vmovupd (%rdi,%rdx,8), %ymm1  # A[i][j..j+3]
    vmovupd (%r13,%rdx,8), %ymm3  # x[j..j+3]
    vmulpd %ymm1, %ymm3, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %rdx
    jmp .L_w_j

.L_w_tail:
    cmpq %rbx, %rdx
    jge .L_w_reduce
.L_w_tail_loop:
    cmpq %rbx, %rdx
    jge .L_w_reduce
    movsd (%rdi,%rdx,8), %xmm1
    mulsd (%r13,%rdx,8), %xmm1
    addsd %xmm1, %xmm2
    incq %rdx
    jmp .L_w_tail_loop

.L_w_reduce:
    # Horizontal sum of ymm0 and add scalar tail
    vextractf128 $1, %ymm0, %xmm3
    vaddpd %xmm0, %xmm3, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    mulsd %xmm12, %xmm0
    addsd (%r15,%rsi,8), %xmm0
    movsd %xmm0, (%r15,%rsi,8)

    incq %rsi
    jmp .L_w_i
.L_w_done:

    # Epilogue
    leaq -40(%rbp), %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
