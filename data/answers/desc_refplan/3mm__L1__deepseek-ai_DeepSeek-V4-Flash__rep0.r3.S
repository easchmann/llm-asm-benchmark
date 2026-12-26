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
1:
    cmpq %rbx, %rdi
    jge 1f
    # X row = E + i*nj
    movq %rdi, %rax
    imulq %rbp, %rax
    leaq (%r10,%rax,8), %rsi
    # zero row
    xorl %ecx, %ecx
2:
    cmpq %rbp, %rcx
    jge 2f
    movq $0, (%rsi,%rcx,8)
    incq %rcx
    jmp 2b
2:
    # k loop
    xorl %edx, %edx
3:
    cmpq %r12, %rdx
    jge 3f
    # broadcast A[i][k]
    movq %rdi, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    vbroadcastsd (%r11,%rax,8), %ymm0
    # vector part j = 0..q4-1 step 4
    xorl %ecx, %ecx
    movq %rbp, %r9
    andq $-4, %r9
4:
    cmpq %r9, %rcx
    jge 4f
    movq %rdx, %rax
    imulq %rbp, %rax
    addq %rcx, %rax
    vmovupd (%r8,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rsi,%rcx,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq $4, %rcx
    jmp 4b
4:
    # scalar tail
5:
    cmpq %rbp, %rcx
    jge 5f
    movq %rdx, %rax
    imulq %rbp, %rax
    addq %rcx, %rax
    movsd (%r8,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rsi,%rcx,8), %xmm1
    movsd %xmm1, (%rsi,%rcx,8)
    incq %rcx
    jmp 5b
5:
    incq %rdx
    jmp 3b
3:
    incq %rdi
    jmp 1b
1:

    # ----- Second product: F = C * D -----
    # p=nj(%rbp), r=nm(%r14), q=nl(%r13)
    # X=F(16(%rsp)), Y=C(24(%rsp)), Z=D(32(%rsp))
    movq 16(%rsp), %r10  # F base
    movq 24(%rsp), %r11  # C base
    movq 32(%rsp), %r8   # D base

    xorl %edi, %edi      # i = 0
6:
    cmpq %rbp, %rdi
    jge 6f
    movq %rdi, %rax
    imulq %r13, %rax
    leaq (%r10,%rax,8), %rsi
    xorl %ecx, %ecx
7:
    cmpq %r13, %rcx
    jge 7f
    movq $0, (%rsi,%rcx,8)
    incq %rcx
    jmp 7b
7:
    xorl %edx, %edx
8:
    cmpq %r14, %rdx
    jge 8f
    movq %rdi, %rax
    imulq %r14, %rax
    addq %rdx, %rax
    vbroadcastsd (%r11,%rax,8), %ymm0
    xorl %ecx, %ecx
    movq %r13, %r9
    andq $-4, %r9
9:
    cmpq %r9, %rcx
    jge 9f
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    vmovupd (%r8,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rsi,%rcx,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq $4, %rcx
    jmp 9b
9:
10:
    cmpq %r13, %rcx
    jge 10f
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd (%r8,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rsi,%rcx,8), %xmm1
    movsd %xmm1, (%rsi,%rcx,8)
    incq %rcx
    jmp 10b
10:
    incq %rdx
    jmp 8b
8:
    incq %rdi
    jmp 6b
6:

    # ----- Third product: G = E * F -----
    # p=ni(%rbx), r=nj(%rbp), q=nl(%r13)
    # X=G(40(%rsp)), Y=E(48(%rsp)), Z=F(16(%rsp))
    movq 40(%rsp), %r10  # G base
    movq 48(%rsp), %r11  # E base
    movq 16(%rsp), %r8   # F base

    xorl %edi, %edi      # i = 0
11:
    cmpq %rbx, %rdi
    jge 11f
    movq %rdi, %rax
    imulq %r13, %rax
    leaq (%r10,%rax,8), %rsi
    xorl %ecx, %ecx
12:
    cmpq %r13, %rcx
    jge 12f
    movq $0, (%rsi,%rcx,8)
    incq %rcx
    jmp 12b
12:
    xorl %edx, %edx
13:
    cmpq %rbp, %rdx
    jge 13f
    movq %rdi, %rax
    imulq %rbp, %rax
    addq %rdx, %rax
    vbroadcastsd (%r11,%rax,8), %ymm0
    xorl %ecx, %ecx
    movq %r13, %r9
    andq $-4, %r9
14:
    cmpq %r9, %rcx
    jge 14f
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    vmovupd (%r8,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rsi,%rcx,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq $4, %rcx
    jmp 14b
14:
15:
    cmpq %r13, %rcx
    jge 15f
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd (%r8,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rsi,%rcx,8), %xmm1
    movsd %xmm1, (%rsi,%rcx,8)
    incq %rcx
    jmp 15b
15:
    incq %rdx
    jmp 13b
13:
    incq %rdi
    jmp 11b
11:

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
