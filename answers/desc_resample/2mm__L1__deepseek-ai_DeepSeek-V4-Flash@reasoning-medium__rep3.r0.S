.text
.globl mm2
.type mm2, @function

mm2:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $80, %rsp

    # Save original arguments (not required for callee-saved, but stored for clarity)
    movq %rdi, -8(%rbp)   # ni
    movq %rsi, -16(%rbp)  # nj
    movq %rdx, -24(%rbp)  # nk
    movq %rcx, -32(%rbp)  # nl
    movq %r8, -40(%rbp)   # tmp
    movq %r9, -48(%rbp)   # A
    movq 16(%rbp), %rax
    movq %rax, -56(%rbp)  # B
    movq 24(%rbp), %rax
    movq %rax, -64(%rbp)  # C
    movq 32(%rbp), %rax
    movq %rax, -72(%rbp)  # D

    # Preserve alpha and beta in xmm14, xmm15
    movsd %xmm0, %xmm14
    movsd %xmm1, %xmm15

    # Load dimensions and the tmp/A/B pointers
    movq -8(%rbp), %rbx   # ni
    movq -16(%rbp), %r12  # nj
    movq -24(%rbp), %r13  # nk
    movq -32(%rbp), %r14  # nl
    movq -40(%rbp), %r15  # tmp
    movq -48(%rbp), %r8   # A
    movq -56(%rbp), %r9   # B

    # ==================== First phase: tmp = alpha * (A * B) ====================
    xorq %rdi, %rdi             # i = 0
.Ltmp_i:
    cmpq %rbx, %rdi
    jge .Ltmp_done

    xorq %rsi, %rsi             # j = 0
.Ltmp_j:
    cmpq %r12, %rsi
    jge .Ltmp_next_i

    xorpd %xmm0, %xmm0          # sum = 0.0
    xorq %rdx, %rdx             # k = 0
.Ltmp_k:
    cmpq %r13, %rdx
    jge .Ltmp_k_done

    # Address of A[i*nk + k]
    movq %rdi, %rax
    imulq %r13, %rax
    addq %rdx, %rax
    leaq (%r8,%rax,8), %rcx

    # Address of B[k*nj + j]
    movq %rdx, %rax
    imulq %r12, %rax
    addq %rsi, %rax
    leaq (%r9,%rax,8), %r10

    movsd (%rcx), %xmm1
    movsd (%r10), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rdx
    jmp .Ltmp_k

.Ltmp_k_done:
    # Address of tmp[i*nj + j]
    movq %rdi, %rax
    imulq %r12, %rax
    addq %rsi, %rax
    leaq (%r15,%rax,8), %rcx

    # tmp[i][j] = alpha * sum
    movsd %xmm14, %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rcx)

    incq %rsi
    jmp .Ltmp_j

.Ltmp_next_i:
    incq %rdi
    jmp .Ltmp_i

.Ltmp_done:

    # ==================== Second phase: D = beta*D + (tmp * C) ====================
    movq -64(%rbp), %r10        # C
    movq -72(%rbp), %r11        # D

    xorq %rdi, %rdi             # i = 0
.LD_i:
    cmpq %rbx, %rdi
    jge .Ldone

    xorq %rsi, %rsi             # j = 0
.LD_j:
    cmpq %r14, %rsi
    jge .LD_next_i

    xorpd %xmm0, %xmm0          # sum = 0.0
    xorq %rdx, %rdx             # k = 0
.LD_k:
    cmpq %r12, %rdx
    jge .LD_k_done

    # Address of tmp[i*nj + k]
    movq %rdi, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    leaq (%r15,%rax,8), %rcx

    # Address of C[k*nl + j]
    movq %rdx, %rax
    imulq %r14, %rax
    addq %rsi, %rax
    leaq (%r10,%rax,8), %r9

    movsd (%rcx), %xmm1
    movsd (%r9), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rdx
    jmp .LD_k

.LD_k_done:
    # Address of D[i*nl + j]
    movq %rdi, %rax
    imulq %r14, %rax
    addq %rsi, %rax
    leaq (%r11,%rax,8), %rcx

    # D[i][j] = beta * D[i][j] + sum
    movsd (%rcx), %xmm1
    mulsd %xmm15, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rcx)

    incq %rsi
    jmp .LD_j

.LD_next_i:
    incq %rdi
    jmp .LD_i

.Ldone:
    # Epilogue
    addq $80, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
