    .text
    .globl mm3
mm3:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Save sizes in callee-saved registers
    movq %rdi, %rbx      # ni
    movq %rsi, %rbp      # nj
    movq %rdx, %r12      # nk
    movq %rcx, %r13      # nl
    movq %r8,  %r14      # nm

    # Save pointers on stack (using the 8-byte slot we allocated)
    movq 56(%rsp), %r15  # A
    movq %r15, 0(%rsp)
    movq 64(%rsp), %r15  # B
    movq %r15, 8(%rsp)
    movq 72(%rsp), %r15  # F
    movq %r15, 16(%rsp)
    movq 80(%rsp), %r15  # C
    movq %r15, 24(%rsp)
    movq 88(%rsp), %r15  # D
    movq %r15, 32(%rsp)
    movq 96(%rsp), %r15  # G
    movq %r15, 40(%rsp)
    movq %r9, 48(%rsp)   # E

    # ----- First product: E = A * B -----
    # p=ni(%rbx), r=nk(%r12), q=nj(%rbp)
    # X=E(48(%rsp)), Y=A(0(%rsp)), Z=B(8(%rsp))
    movq 48(%rsp), %r10  # E base
    movq 0(%rsp), %r11   # A base
    movq 8(%rsp), %r8    # B base

    xorl %edi, %edi      # i = 0
1_outer:
    cmpq %rbx, %rdi
    jge 1_done
    # X row = E + i*nj
    movq %rdi, %rax
    imulq %rbp, %rax
    leaq (%r10,%rax,8), %rsi
    # zero row
    xorl %ecx, %ecx
1_zero:
    cmpq %rbp, %rcx
    jge 1_zero_done
    movq $0, (%rsi,%rcx,8)
    incq %rcx
    jmp 1_zero
1_zero_done:
    # k loop
    xorl %edx, %edx
1_k:
    cmpq %r12, %rdx
    jge 1_k_done
    # broadcast A[i][k]
    movq %rdi, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    vbroadcastsd (%r11,%rax,8), %ymm0
    # vector part j = 0..q4-1 step 4
    xorl %ecx, %ecx
    movq %rbp, %r9
    andq $-4, %r9
1_j_vec:
    cmpq %r9, %rcx
    jge 1_j_vec_done
    movq %rdx, %rax
    imulq %rbp, %rax
    addq %rcx, %rax
    vmovupd (%r8,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rsi,%rcx,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq $4, %rcx
    jmp 1_j_vec
1_j_vec_done:
    # scalar tail
1_j_scalar:
    cmpq %rbp, %rcx
    jge 1_j_scalar_done
    movq %rdx, %rax
    imulq %rbp, %rax
    addq %rcx, %rax
    movsd (%r8,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rsi,%rcx,8), %xmm1
    movsd %xmm1, (%rsi,%rcx,8)
    incq %rcx
    jmp 1_j_scalar
1_j_scalar_done:
    incq %rdx
    jmp 1_k
1_k_done:
    incq %rdi
    jmp 1_outer
1_done:

    # ----- Second product: F = C * D -----
    # p=nj(%rbp), r=nm(%r14), q=nl(%r13)
    # X=F(16(%rsp)), Y=C(24(%rsp)), Z=D(32(%rsp))
    movq 16(%rsp), %r10  # F base
    movq 24(%rsp), %r11  # C base
    movq 32(%rsp), %r8   # D base

    xorl %edi, %edi      # i = 0
2_outer:
    cmpq %rbp, %rdi
    jge 2_done
    movq %rdi, %rax
    imulq %r13, %rax
    leaq (%r10,%rax,8), %rsi
    xorl %ecx, %ecx
2_zero:
    cmpq %r13, %rcx
    jge 2_zero_done
    movq $0, (%rsi,%rcx,8)
    incq %rcx
    jmp 2_zero
2_zero_done:
    xorl %edx, %edx
2_k:
    cmpq %r14, %rdx
    jge 2_k_done
    movq %rdi, %rax
    imulq %r14, %rax
    addq %rdx, %rax
    vbroadcastsd (%r11,%rax,8), %ymm0
    xorl %ecx, %ecx
    movq %r13, %r9
    andq $-4, %r9
2_j_vec:
    cmpq %r9, %rcx
    jge 2_j_vec_done
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    vmovupd (%r8,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rsi,%rcx,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq $4, %rcx
    jmp 2_j_vec
2_j_vec_done:
2_j_scalar:
    cmpq %r13, %rcx
    jge 2_j_scalar_done
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd (%r8,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rsi,%rcx,8), %xmm1
    movsd %xmm1, (%rsi,%rcx,8)
    incq %rcx
    jmp 2_j_scalar
2_j_scalar_done:
    incq %rdx
    jmp 2_k
2_k_done:
    incq %rdi
    jmp 2_outer
2_done:

    # ----- Third product: G = E * F -----
    # p=ni(%rbx), r=nj(%rbp), q=nl(%r13)
    # X=G(40(%rsp)), Y=E(48(%rsp)), Z=F(16(%rsp))
    movq 40(%rsp), %r10  # G base
    movq 48(%rsp), %r11  # E base
    movq 16(%rsp), %r8   # F base

    xorl %edi, %edi      # i = 0
3_outer:
    cmpq %rbx, %rdi
    jge 3_done
    movq %rdi, %rax
    imulq %r13, %rax
    leaq (%r10,%rax,8), %rsi
    xorl %ecx, %ecx
3_zero:
    cmpq %r13, %rcx
    jge 3_zero_done
    movq $0, (%rsi,%rcx,8)
    incq %rcx
    jmp 3_zero
3_zero_done:
    xorl %edx, %edx
3_k:
    cmpq %rbp, %rdx
    jge 3_k_done
    movq %rdi, %rax
    imulq %rbp, %rax
    addq %rdx, %rax
    vbroadcastsd (%r11,%rax,8), %ymm0
    xorl %ecx, %ecx
    movq %r13, %r9
    andq $-4, %r9
3_j_vec:
    cmpq %r9, %rcx
    jge 3_j_vec_done
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    vmovupd (%r8,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rsi,%rcx,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq $4, %rcx
    jmp 3_j_vec
3_j_vec_done:
3_j_scalar:
    cmpq %r13, %rcx
    jge 3_j_scalar_done
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd (%r8,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rsi,%rcx,8), %xmm1
    movsd %xmm1, (%rsi,%rcx,8)
    incq %rcx
    jmp 3_j_scalar
3_j_scalar_done:
    incq %rdx
    jmp 3_k
3_k_done:
    incq %rdi
    jmp 3_outer
3_done:

    # Restore stack and return
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret
