.globl mm2
.text

.macro ZERO_ROW_VEC ptr, rowlen, vecpart, scalj
    movq \rowlen, \scalj
    andq $-4, \vecpart
    xorps %ymm4, %ymm4
    testq \vecpart, \vecpart
    jz 2f
    xorl %eax, %eax
1:
    vmovupd %ymm4, (\ptr,\rax,8)
    addq $4, %rax
    cmpq \vecpart, %rax
    jb 1b
2:
    /* scalar tail */
    movq \rowlen, %rax
    andq $3, %rax
    testq %rax, %rax
    jz 4f
3:
    movsd %xmm4, (\ptr, %rax, 8)
    decq %rax
    jnz 3b
4:
.endm

.macro SCALE_ROW_VEC ptr, rowlen, beta_ymm, vecpart, scalj
    movq \rowlen, \scalj
    andq $-4, \vecpart
    testq \vecpart, \vecpart
    jz 2f
    xorl %eax, %eax
1:
    vmovupd (\ptr,\rax,8), %ymm4
    vmulpd \beta_ymm, %ymm4, %ymm4
    vmovupd %ymm4, (\ptr,\rax,8)
    addq $4, %rax
    cmpq \vecpart, %rax
    jb 1b
2:
    movq \rowlen, %rax
    andq $3, %rax
    testq %rax, %rax
    jz 4f
3:
    movsd (\ptr, %rax, 8), %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (\ptr, %rax, 8)
    decq %rax
    jnz 3b
4:
.endm

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq 56(%rsp), %r10   # B
    movq 64(%rsp), %r11   # C
    movq 72(%rsp), %r12   # D

    vbroadcastsd %xmm0, %ymm2

    # ---------- Phase 1: tmp = alpha * A * B ----------
    xorl %ebx, %ebx       # i = 0
L1_i_loop:
    cmpq %rbx, %rdi
    jbe L1_done

    leaq (%r8,%rbx,8), %r13   # tmp[i]
    leaq (%r9,%rbx,8), %r14   # A[i]

    # zero tmp row
    movq %rsi, %rax           # nj
    movq %rax, %rdx
    andq $-4, %rdx
    testq %rdx, %rdx
    jz L1_zero_scalar
    xorl %ecx, %ecx
L1_zero_vec:
    vxorps %ymm4, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rcx,8)
    addq $4, %rcx
    cmpq %rdx, %rcx
    jb L1_zero_vec
L1_zero_scalar:
    movq %rsi, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    jz L1_k_loop
L1_zero_scalar_loop:
    xorps %xmm4, %xmm4
    movsd %xmm4, (%r13,%rcx,8)
    decq %rcx
    jnz L1_zero_scalar_loop

L1_k_loop:
    cmpq %rdx, %rbp
    jae L1_next_i

    movq (%r14,%rbp,8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    vmulpd %ymm2, %ymm4, %ymm4

    leaq (%r10,%rbp,8), %r15   # row k of B

    # vector part
    movq %rsi, %rax
    andq $-4, %rax
    testq %rax, %rax
    jz L1_tail_scalar
    xorl %ecx, %ecx
L1_accum_vec:
    vmovupd (%r15,%rcx,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd (%r13,%rcx,8), %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rcx,8)
    addq $4, %rcx
    cmpq %rax, %rcx
    jb L1_accum_vec

L1_tail_scalar:
    movq %rsi, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    jz L1_next_k
L1_tail_scalar_loop:
    movsd (%r15,%rcx,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd (%r13,%rcx,8), %xmm5
    movsd %xmm5, (%r13,%rcx,8)
    decq %rcx
    jnz L1_tail_scalar_loop

L1_next_k:
    incq %rbp
    jmp L1_k_loop

L1_next_i:
    xorl %ebp, %ebp
    incq %rbx
    jmp L1_i_loop

L1_done:

    # ---------- Phase 2: D = beta*D + tmp*C ----------
    vbroadcastsd %xmm1, %ymm3
    xorl %ebx, %ebx       # i = 0

L2_i_loop:
    cmpq %rbx, %rdi
    jbe L2_done

    leaq (%r8,%rbx,8), %r13   # tmp[i]
    leaq (%r12,%rbx,8), %r14   # D[i]

    # scale D row by beta
    movq %rcx, %rax
    andq $-4, %rax
    testq %rax, %rax
    jz L2_scale_tail
    xorl %edx, %edx
L2_scale_vec:
    vmovupd (%r14,%rdx,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rdx,8)
    addq $4, %rdx
    cmpq %rax, %rdx
    jb L2_scale_vec
L2_scale_tail:
    movq %rcx, %rax
    andq $3, %rax
    testq %rax, %rax
    jz L2_j_loop
L2_scale_tail_loop:
    movsd (%r14,%rax,8), %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (%r14,%rax,8)
    decq %rax
    jnz L2_scale_tail_loop

L2_j_loop:
    cmpq %rsi, %rbp
    jae L2_next_i

    movq (%r13,%rbp,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    leaq (%r11,%rbp,8), %r15   # row j of C

    movq %rcx, %rax
    andq $-4, %rax
    testq %rax, %rax
    jz L2_tail_scalar
    xorl %edx, %edx
L2_acc_vec:
    vmovupd (%r15,%rdx,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd (%r14,%rdx,8), %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rdx,8)
    addq $4, %rdx
    cmpq %rax, %rdx
    jb L2_acc_vec

L2_tail_scalar:
    movq %rcx, %rax
    andq $3, %rax
    testq %rax, %rax
    jz L2_next_j
L2_tail_scalar_loop:
    movsd (%r15,%rax,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd (%r14,%rax,8), %xmm5
    movsd %xmm5, (%r14,%rax,8)
    decq %rax
    jnz L2_tail_scalar_loop

L2_next_j:
    incq %rbp
    jmp L2_j_loop

L2_next_i:
    xorl %ebp, %ebp
    incq %rbx
    jmp L2_i_loop

L2_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
