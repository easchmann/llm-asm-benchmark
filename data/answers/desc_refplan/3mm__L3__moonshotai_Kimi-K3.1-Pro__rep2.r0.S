    .text
    .globl mm3
    .type mm3, @function
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* E = A * B: p = ni, r = nk, q = nj. */
    movq %rsi, %r10
    andq $-4, %r10
    movq %r9, %r13
    movq 56(%rsp), %r14
    movq 64(%rsp), %r12
    xorl %ebx, %ebx

.Lp1_i:
    cmpq %rdi, %rbx
    jge .Lp1_done

    vxorpd %ymm0, %ymm0, %ymm0
    xorl %eax, %eax
.Lp1_zero_vec:
    cmpq %r10, %rax
    jge .Lp1_zero_tail
    vmovups %ymm0, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lp1_zero_vec

.Lp1_zero_tail:
    cmpq %rsi, %rax
    jge .Lp1_k_init
    movq $0, (%r13,%rax,8)
    incq %rax
    jmp .Lp1_zero_tail

.Lp1_k_init:
    xorl %ebp, %ebp
    movq %r12, %r15

.Lp1_k:
    cmpq %rdx, %rbp
    jge .Lp1_next_i
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl %eax, %eax

.Lp1_vec:
    cmpq %r10, %rax
    jge .Lp1_tail
    vmovups (%r15,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovups (%r13,%rax,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovups %ymm2, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lp1_vec

.Lp1_tail:
    cmpq %rsi, %rax
    jge .Lp1_next_k
    vmovsd (%r15,%rax,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r13,%rax,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r13,%rax,8)
    incq %rax
    jmp .Lp1_tail

.Lp1_next_k:
    incq %rbp
    leaq (%r15,%rsi,8), %r15
    jmp .Lp1_k

.Lp1_next_i:
    incq %rbx
    leaq (%r13,%rsi,8), %r13
    leaq (%r14,%rdx,8), %r14
    jmp .Lp1_i

.Lp1_done:
    /* F = C * D: p = nj, r = nm, q = nl. */
    movq %rcx, %r10
    andq $-4, %r10
    movq 72(%rsp), %r13
    movq 80(%rsp), %r14
    movq 88(%rsp), %r12
    xorl %ebx, %ebx

.Lp2_i:
    cmpq %rsi, %rbx
    jge .Lp2_done

    vxorpd %ymm0, %ymm0, %ymm0
    xorl %eax, %eax
.Lp2_zero_vec:
    cmpq %r10, %rax
    jge .Lp2_zero_tail
    vmovups %ymm0, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lp2_zero_vec

.Lp2_zero_tail:
    cmpq %rcx, %rax
    jge .Lp2_k_init
    movq $0, (%r13,%rax,8)
    incq %rax
    jmp .Lp2_zero_tail

.Lp2_k_init:
    xorl %ebp, %ebp
    movq %r12, %r15

.Lp2_k:
    cmpq %r8, %rbp
    jge .Lp2_next_i
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl %eax, %eax

.Lp2_vec:
    cmpq %r10, %rax
    jge .Lp2_tail
    vmovups (%r15,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovups (%r13,%rax,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovups %ymm2, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lp2_vec

.Lp2_tail:
    cmpq %rcx, %rax
    jge .Lp2_next_k
    vmovsd (%r15,%rax,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r13,%rax,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r13,%rax,8)
    incq %rax
    jmp .Lp2_tail

.Lp2_next_k:
    incq %rbp
    leaq (%r15,%rcx,8), %r15
    jmp .Lp2_k

.Lp2_next_i:
    incq %rbx
    leaq (%r13,%rcx,8), %r13
    leaq (%r14,%r8,8), %r14
    jmp .Lp2_i

.Lp2_done:
    /* G = E * F: p = ni, r = nj, q = nl. */
    movq %rcx, %r10
    andq $-4, %r10
    movq 96(%rsp), %r13
    movq %r9, %r14
    movq 72(%rsp), %r12
    xorl %ebx, %ebx

.Lp3_i:
    cmpq %rdi, %rbx
    jge .Lp3_done

    vxorpd %ymm0, %ymm0, %ymm0
    xorl %eax, %eax
.Lp3_zero_vec:
    cmpq %r10, %rax
    jge .Lp3_zero_tail
    vmovups %ymm0, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lp3_zero_vec

.Lp3_zero_tail:
    cmpq %rcx, %rax
    jge .Lp3_k_init
    movq $0, (%r13,%rax,8)
    incq %rax
    jmp .Lp3_zero_tail

.Lp3_k_init:
    xorl %ebp, %ebp
    movq %r12, %r15

.Lp3_k:
    cmpq %rsi, %rbp
    jge .Lp3_next_i
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl %eax, %eax

.Lp3_vec:
    cmpq %r10, %rax
    jge .Lp3_tail
    vmovups (%r15,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovups (%r13,%rax,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovups %ymm2, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lp3_vec

.Lp3_tail:
    cmpq %rcx, %rax
    jge .Lp3_next_k
    vmovsd (%r15,%rax,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r13,%rax,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r13,%rax,8)
    incq %rax
    jmp .Lp3_tail

.Lp3_next_k:
    incq %rbp
    leaq (%r15,%rcx,8), %r15
    jmp .Lp3_k

.Lp3_next_i:
    incq %rbx
    leaq (%r13,%rcx,8), %r13
    leaq (%r14,%rsi,8), %r14
    jmp .Lp3_i

.Lp3_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
