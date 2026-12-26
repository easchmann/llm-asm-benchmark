.globl mm2
.text

mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Save arguments
    movq %rdi, %rbx              # ni
    movq %rsi, %r12              # nj
    movq %rdx, %r13              # nk
    movq %rcx, %r14              # nl
    movq %r8, %r15               # tmp

    vmovsd %xmm0, 0(%rsp)        # alpha
    vmovsd %xmm1, 8(%rsp)        # beta
    movq %r9, 16(%rsp)           # A

    movq 16(%rbp), %rax          # B
    movq %rax, 24(%rsp)
    movq 24(%rbp), %rax          # C
    movq %rax, 32(%rsp)
    movq 32(%rbp), %rax          # D
    movq %rax, 40(%rsp)

    # Zero tmp (ni x nj)
    movq %r15, %rdi
    xorl %esi, %esi              # i = 0
.zero_i:
    cmpq %rbx, %rsi
    jge .zero_done
    xorl %edx, %edx              # j = 0
.zero_j_vec:
    cmpq %r12, %rdx
    jge .zero_j_tail
    leaq 3(%rdx), %rax
    cmpq %r12, %rax
    jge .zero_j_tail

    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rdx,8)
    addq $4, %rdx
    jmp .zero_j_vec

.zero_j_tail:
    cmpq %r12, %rdx
    jge .zero_i_next
    movq $0, (%rdi,%rdx,8)
    incq %rdx
    jmp .zero_j_tail

.zero_i_next:
    movq %r12, %rax
    salq $3, %rax
    addq %rax, %rdi
    incq %rsi
    jmp .zero_i
.zero_done:

    # tmp = alpha * A * B
    movq %r15, %r8               # tmp row pointer
    movq 16(%rsp), %r9           # A row pointer
    xorl %esi, %esi              # i = 0

.L1_i:
    cmpq %rbx, %rsi
    jge .L1_done

    xorl %r10d, %r10d            # k = 0
.L1_k:
    cmpq %r13, %r10
    jge .L1_i_next

    # scalar = alpha * A[i][k]
    vmovsd 0(%rsp), %xmm0
    vmulsd (%r9,%r10,8), %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm10

    # B row = B + k*nj
    movq 24(%rsp), %rax
    movq %r10, %rcx
    imulq %r12, %rcx
    leaq (%rax,%rcx,8), %r11

    xorl %ecx, %ecx              # j = 0
.L1_j_vec:
    cmpq %r12, %rcx
    jge .L1_j_tail
    leaq 3(%rcx), %rax
    cmpq %r12, %rax
    jge .L1_j_tail

    vmovupd (%r11,%rcx,8), %ymm1
    vmulpd %ymm10, %ymm1, %ymm1
    vmovupd (%r8,%rcx,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rcx,8)

    addq $4, %rcx
    jmp .L1_j_vec

.L1_j_tail:
    cmpq %r12, %rcx
    jge .L1_k_next

    vmovsd (%r11,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r8,%rcx,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r8,%rcx,8)

    incq %rcx
    jmp .L1_j_tail

.L1_k_next:
    incq %r10
    jmp .L1_k

.L1_i_next:
    movq %r12, %rax
    salq $3, %rax
    addq %rax, %r8               # tmp row += nj*8
    movq %r13, %rax
    salq $3, %rax
    addq %rax, %r9               # A row += nk*8
    incq %rsi
    jmp .L1_i
.L1_done:

    # D = tmp * C + beta * D
    movq %r15, %r8               # tmp row pointer
    movq 40(%rsp), %r9           # D row pointer
    xorl %esi, %esi              # i = 0

.L2_i:
    cmpq %rbx, %rsi
    jge .L2_done

    xorl %r10d, %r10d            # l = 0
.L2_l_vec:
    cmpq %r14, %r10
    jge .L2_i_next
    leaq 3(%r10), %rax
    cmpq %r14, %rax
    jge .L2_tail

    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0
    xorl %r11d, %r11d            # j = 0
    movq 32(%rsp), %rdi          # C base

.L2_j_vec:
    cmpq %r12, %r11
    jge .L2_j_done

    vmovsd (%r8,%r11,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    movq %r11, %rcx
    imulq %r14, %rcx
    addq %r10, %rcx
    vmovupd (%rdi,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    incq %r11
    jmp .L2_j_vec

.L2_j_done:
    vmovupd (%r9,%r10,8), %ymm3
    vbroadcastsd 8(%rsp), %ymm4
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r9,%r10,8)

    addq $4, %r10
    jmp .L2_l_vec

.L2_tail:
    cmpq %r14, %r10
    jge .L2_i_next

    vxorpd %xmm0, %xmm0, %xmm0   # sum = 0
    xorl %r11d, %r11d            # j = 0
    movq 32(%rsp), %rdi

.L2_j_scalar:
    cmpq %r12, %r11
    jge .L2_j_scalar_done

    vmovsd (%r8,%r11,8), %xmm1
    movq %r11, %rcx
    imulq %r14, %rcx
    addq %r10, %rcx
    vmovsd (%rdi,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    incq %r11
    jmp .L2_j_scalar

.L2_j_scalar_done:
    vmovsd (%r9,%r10,8), %xmm3
    vmulsd 8(%rsp), %xmm3, %xmm3
    vaddsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r9,%r10,8)

    incq %r10
    jmp .L2_tail

.L2_i_next:
    movq %r12, %rax
    salq $3, %rax
    addq %rax, %r8               # tmp row += nj*8
    movq %r14, %rax
    salq $3, %rax
    addq %rax, %r9               # D row += nl*8
    incq %rsi
    jmp .L2_i
.L2_done:

    vzeroupper
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .note.GNU-stack,"",@progbits
