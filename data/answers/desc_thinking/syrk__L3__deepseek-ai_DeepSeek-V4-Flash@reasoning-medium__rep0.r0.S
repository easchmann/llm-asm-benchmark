    .text
    .globl syrk
syrk:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Allocate stack space for alpha and beta (8 bytes each)
    subq $16, %rsp
    movsd %xmm0, (%rsp)      # store alpha
    movsd %xmm1, 8(%rsp)     # store beta

    movq %rdi, %r12          # n
    movq %rsi, %r13          # m
    movq %rdx, %r14          # C
    movq %rcx, %r15          # A

    xorl %ebx, %ebx          # i = 0
.L_i_loop:
    cmpq %r12, %rbx
    jge .L_done

    # r9 = &A[i][0]
    movq %r13, %rax
    imulq %rbx, %rax
    leaq (%r15,%rax,8), %r9

    # r11 = &C[i][0]
    movq %r12, %rax
    imulq %rbx, %rax
    leaq (%r14,%rax,8), %r11

    xorl %ebp, %ebp          # j = 0
.L_j_loop:
    cmpq %rbx, %rbp
    jg .L_j_loop_done

    # r10 = &A[j][0]
    movq %r13, %rax
    imulq %rbp, %rax
    leaq (%r15,%rax,8), %r10

    # Initialize dot product vector sum = 0
    vxorpd %ymm0, %ymm0, %ymm0

    xorl %r8d, %r8d          # k = 0
.L_k_loop_vec:
    leaq 4(%r8), %rax        # k+4
    cmpq %r13, %rax
    jg .L_k_tail
    vmovupd (%r9,%r8,8), %ymm2    # A[i][k..k+3]
    vmovupd (%r10,%r8,8), %ymm3    # A[j][k..k+3]
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm0, %ymm2, %ymm0
    addq $4, %r8
    jmp .L_k_loop_vec

.L_k_tail:
    # Reduce ymm0 to scalar sum in xmm0
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits -> xmm1
    vaddpd %xmm0, %xmm1, %xmm0      # xmm0 = [a0+a2, a1+a3]
    vmovapd %xmm0, %xmm1
    vshufpd $1, %xmm0, %xmm0, %xmm0 # swap low/high 64-bit lanes
    vaddsd %xmm0, %xmm1, %xmm0      # xmm0 = full sum

    # Handle remaining elements (m % 4 != 0)
    cmpq %r13, %r8
    jge .L_k_done
.L_k_scalar:
    vmovsd (%r9,%r8,8), %xmm1
    vmovsd (%r10,%r8,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm0, %xmm1, %xmm0
    incq %r8
    cmpq %r13, %r8
    jl .L_k_scalar
.L_k_done:
    # xmm0 now holds the dot product

    # Load alpha and beta
    movsd (%rsp), %xmm1      # alpha
    movsd 8(%rsp), %xmm2     # beta

    # Load C[i][j]
    vmovsd (%r11,%rbp,8), %xmm3

    # Compute alpha * sum + beta * C[i][j]
    vmulsd %xmm1, %xmm0, %xmm0   # alpha * sum
    vmulsd %xmm2, %xmm3, %xmm4   # beta * C[i][j]
    vaddsd %xmm0, %xmm4, %xmm0   # alpha*sum + beta*C
    vmovsd %xmm0, (%r11,%rbp,8)  # store result

    incq %rbp
    jmp .L_j_loop

.L_j_loop_done:
    incq %rbx
    jmp .L_i_loop

.L_done:
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
