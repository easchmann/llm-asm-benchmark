    .text
    .globl mm3
    .type mm3, @function

mm3:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack offsets after pushes:
    #   A at 56(%rsp), B at 64, F at 72, C at 80, D at 88, G at 96
    # Store all arguments in locals on stack for easy access
    subq $96, %rsp

    # Store sizes
    movq %rdi, 0(%rsp)      # ni
    movq %rsi, 8(%rsp)      # nj
    movq %rdx, 16(%rsp)     # nk
    movq %rcx, 24(%rsp)     # nl
    movq %r8, 32(%rsp)      # nm
    movq %r9, 40(%rsp)      # E

    # Load and store pointers
    movq 152(%rsp), %rax    # A (original 56 + 96 sub)
    movq %rax, 48(%rsp)
    movq 160(%rsp), %rax    # B
    movq %rax, 56(%rsp)
    movq 168(%rsp), %rax    # F
    movq %rax, 64(%rsp)
    movq 176(%rsp), %rax    # C
    movq %rax, 72(%rsp)
    movq 184(%rsp), %rax    # D
    movq %rax, 80(%rsp)
    movq 192(%rsp), %rax    # G
    movq %rax, 88(%rsp)

    # ---------- Step 1: E = A*B (ni x nj) = (ni x nk)*(nk x nj) ----------
    movq 0(%rsp), %rbx      # p = ni
    movq 8(%rsp), %rbp      # q = nj
    movq 16(%rsp), %r12     # r = nk
    movq 40(%rsp), %r13     # X = E
    movq 48(%rsp), %r14     # Y = A
    movq 56(%rsp), %r15     # Z = B

    # Actual gemm inline
    xorl %r8d, %r8d         # i = 0
.Lrow1:
    cmpq %rbx, %r8
    jge .Ldone1
    # row offset = i * q
    movq %r8, %rax
    imulq %rbp, %rax
    leaq (%r13,%rax,8), %r9 # X_row = &X[i][0]
    # zero row
    xorl %r10d, %r10d       # j = 0
    movq %rbp, %rdi
    andq $-4, %rdi          # veclen = q & ~3
.Lzero_vec1:
    cmpq %rdi, %r10
    jge .Lzero_tail1
    vxorps %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%r10,8)
    addq $4, %r10
    jmp .Lzero_vec1
.Lzero_tail1:
    cmpq %rbp, %r10
    jge .Lzero_done1
    vxorps %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%r10,8)
    incq %r10
    jmp .Lzero_tail1
.Lzero_done1:

    # k loop
    xorl %edx, %edx         # k = 0
.Lk1:
    cmpq %r12, %rdx
    jge .Lnext_row1
    # Y_row = i * r + k
    movq %r8, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    vbroadcastsd (%r14,%rax,8), %ymm0

    # vector part
    xorl %ecx, %ecx         # j = 0
.Lj_vec1:
    cmpq %rdi, %rcx
    jge .Lj_tail1
    # Z[k][j] = k * q + j
    movq %rdx, %rax
    imulq %rbp, %rax
    addq %rcx, %rax
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r9,%rcx,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r9,%rcx,8)
    addq $4, %rcx
    jmp .Lj_vec1
.Lj_tail1:
    cmpq %rbp, %rcx
    jge .Lk_done1
    # Scalar
    movq %rdx, %rax
    imulq %rbp, %rax
    addq %rcx, %rax
    vmovsd (%r15,%rax,8), %xmm1
    vmulpd %xmm0, %xmm1, %xmm1
    vmovsd (%r9,%rcx,8), %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r9,%rcx,8)
    incq %rcx
    jmp .Lj_tail1
.Lk_done1:
    incq %rdx
    jmp .Lk1
.Lnext_row1:
    incq %r8
    jmp .Lrow1
.Ldone1:

    # ---------- Step 2: F = C*D (nj x nl) = (nj x nm)*(nm x nl) ----------
    movq 8(%rsp), %rbx      # p = nj
    movq 24(%rsp), %rbp     # q = nl
    movq 32(%rsp), %r12     # r = nm
    movq 64(%rsp), %r13     # X = F
    movq 72(%rsp), %r14     # Y = C
    movq 80(%rsp), %r15     # Z = D

    xorl %r8d, %r8d         # i = 0
.Lrow2:
    cmpq %rbx, %r8
    jge .Ldone2
    movq %r8, %rax
    imulq %rbp, %rax
    leaq (%r13,%rax,8), %r9
    xorl %r10d, %r10d
    movq %rbp, %rdi
    andq $-4, %rdi
.Lzero_vec2:
    cmpq %rdi, %r10
    jge .Lzero_tail2
    vxorps %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%r10,8)
    addq $4, %r10
    jmp .Lzero_vec2
.Lzero_tail2:
    cmpq %rbp, %r10
    jge .Lzero_done2
    vxorps %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%r10,8)
    incq %r10
    jmp .Lzero_tail2
.Lzero_done2:

    xorl %edx, %edx
.Lk2:
    cmpq %r12, %rdx
    jge .Lnext_row2
    movq %r8, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    vbroadcastsd (%r14,%rax,8), %ymm0

    xorl %ecx, %ecx
.Lj_vec2:
    cmpq %rdi, %rcx
    jge .Lj_tail2
    movq %rdx, %rax
    imulq %rbp, %rax
    addq %rcx, %rax
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r9,%rcx,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r9,%rcx,8)
    addq $4, %rcx
    jmp .Lj_vec2
.Lj_tail2:
    cmpq %rbp, %rcx
    jge .Lk_done2
    movq %rdx, %rax
    imulq %rbp, %rax
    addq %rcx, %rax
    vmovsd (%r15,%rax,8), %xmm1
    vmulpd %xmm0, %xmm1, %xmm1
    vmovsd (%r9,%rcx,8), %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r9,%rcx,8)
    incq %rcx
    jmp .Lj_tail2
.Lk_done2:
    incq %rdx
    jmp .Lk2
.Lnext_row2:
    incq %r8
    jmp .Lrow2
.Ldone2:

    # ---------- Step 3: G = E*F (ni x nl) = (ni x nj)*(nj x nl) ----------
    movq 0(%rsp), %rbx      # p = ni
    movq 24(%rsp), %rbp     # q = nl
    movq 8(%rsp), %r12      # r = nj
    movq 88(%rsp), %r13     # X = G
    movq 40(%rsp), %r14     # Y = E
    movq 64(%rsp), %r15     # Z = F

    xorl %r8d, %r8d         # i = 0
.Lrow3:
    cmpq %rbx, %r8
    jge .Ldone3
    movq %r8, %rax
    imulq %rbp, %rax
    leaq (%r13,%rax,8), %r9
    xorl %r10d, %r10d
    movq %rbp, %rdi
    andq $-4, %rdi
.Lzero_vec3:
    cmpq %rdi, %r10
    jge .Lzero_tail3
    vxorps %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%r10,8)
    addq $4, %r10
    jmp .Lzero_vec3
.Lzero_tail3:
    cmpq %rbp, %r10
    jge .Lzero_done3
    vxorps %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%r10,8)
    incq %r10
    jmp .Lzero_tail3
.Lzero_done3:

    xorl %edx, %edx
.Lk3:
    cmpq %r12, %rdx
    jge .Lnext_row3
    movq %r8, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    vbroadcastsd (%r14,%rax,8), %ymm0

    xorl %ecx, %ecx
.Lj_vec3:
    cmpq %rdi, %rcx
    jge .Lj_tail3
    movq %rdx, %rax
    imulq %rbp, %rax
    addq %rcx, %rax
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r9,%rcx,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r9,%rcx,8)
    addq $4, %rcx
    jmp .Lj_vec3
.Lj_tail3:
    cmpq %rbp, %rcx
    jge .Lk_done3
    movq %rdx, %rax
    imulq %rbp, %rax
    addq %rcx, %rax
    vmovsd (%r15,%rax,8), %xmm1
    vmulpd %xmm0, %xmm1, %xmm1
    vmovsd (%r9,%rcx,8), %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r9,%rcx,8)
    incq %rcx
    jmp .Lj_tail3
.Lk_done3:
    incq %rdx
    jmp .Lk3
.Lnext_row3:
    incq %r8
    jmp .Lrow3
.Ldone3:

    vzeroupper
    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
