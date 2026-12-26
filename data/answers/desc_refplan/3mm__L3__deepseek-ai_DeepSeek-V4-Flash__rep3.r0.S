.globl mm3
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # ---- product E = A * B ----
    movq %rdi, %rbx          # i = 0 .. ni-1
    movq %r9, %r13           # E row pointer
    movq 56(%rsp), %r14      # A
    movq 64(%rsp), %r15      # B
    movq %r15, %r12          # B start (for next row)
L_E_row:
    testq %rbx, %rbx
    jz L_E_done
    # zero E[i][0..nj)
    xorl %eax, %eax
L_E_zero:
    cmpq %rsi, %rax
    jge L_E_zero_end
    movq $0, (%r13,%rax,8)
    incq %rax
    jmp L_E_zero
L_E_zero_end:
    # compute k = 0 .. nk-1
    xorl %ebp, %ebp
L_E_k:
    cmpq %rdx, %rbp
    jge L_E_next_i
    # broadcast A[i][k]
    vbroadcastsd (%r14,%rbp,8), %ymm0
    movq %r12, %r15         # row Z = B[k]
    xorl %eax, %eax
L_E_j:
    cmpq %rsi, %rax
    jge L_E_k_done
    # check vector part
    cmpq %rsi, %rax
    jae L_E_scalar
    movl %esi, %r10d
    andl $-4, %r10d
    cmpq %r10, %rax
    jge L_E_scalar
L_E_vec4:
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm1, %ymm2, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq $4, %rax
    cmpq %r10, %rax
    jl L_E_vec4
L_E_scalar:
    cmpq %rsi, %rax
    jge L_E_j_done
L_E_scalar1:
    movq (%r13,%rax,8), %xmm1
    movq (%r15,%rax,8), %xmm2
    vcvtsi2sdq %rax, %xmm3, %xmm3   # unused, keep align
    vaddsd (%r13,%rax,8), %xmm2, %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r13,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl L_E_scalar1
L_E_j_done:
    # next k
    incq %rbp
    addq $8, %r15            # advance B row  (Z row pointer)
    jmp L_E_k
L_E_k_done:
    # next i
    decq %rbx
    addq $8,%r14             # A row
    addq $8,%r13             # E row
    movq %r12, %r15
    jmp L_E_row
L_E_done:

    # ---- product F = C * D ----
    movq %rsi, %rbx          # i = 0 .. nj-1
    movq 72(%rsp), %r13      # F
    movq 80(%rsp), %r14      # C
    movq 88(%rsp), %r15      # D
    movq %r15, %r12          # D start
L_F_row:
    testq %rbx, %rbx
    jz L_F_done
    xorl %eax, %eax
L_F_zero:
    cmpq %rcx, %rax
    jge L_F_zero_end
    movq $0, (%r13,%rax,8)
    incq %rax
    jmp L_F_zero
L_F_zero_end:
    xorl %ebp, %ebp
L_F_k:
    cmpq %r8, %rbp
    jge L_F_next_i
    vbroadcastsd (%r14,%rbp,8), %ymm0
    movq %r12, %r15
    xorl %eax, %eax
L_F_j:
    cmpq %rcx, %rax
    jge L_F_k_done
    movl %ecx, %r10d
    andl $-4, %r10d
    cmpq %r10, %rax
    jge L_F_scalar
L_F_vec4:
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm1, %ymm2, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq $4, %rax
    cmpq %r10, %rax
    jl L_F_vec4
L_F_scalar:
    cmpq %rcx, %rax
    jge L_F_j_done
L_F_scalar1:
    movsd (%r13,%rax,8), %xmm1
    movsd (%r15,%rax,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r13,%rax,8)
    incq %rax
    cmpq %rcx, %rax
    jl L_F_scalar1
L_F_j_done:
    incq %rbp
    addq $8,%r15
    jmp L_F_k
L_F_k_done:
    decq %rbx
    addq $8,%r14
    addq $8,%r13
    movq %r12, %r15
    jmp L_F_row
L_F_done:

    # ---- product G = E * F ----
    movq %rdi, %rbx          # i = 0 .. ni-1
    movq 96(%rsp), %r13      # G
    movq %r9, %r14           # E
    movq 72(%rsp), %r15      # F
    movq %r15, %r12
L_G_row:
    testq %rbx, %rbx
    jz L_G_done
    xorl %eax, %eax
L_G_zero:
    cmpq %rcx, %rax
    jge L_G_zero_end
    movq $0, (%r13,%rax,8)
    incq %rax
    jmp L_G_zero
L_G_zero_end:
    xorl %ebp, %ebp
L_G_k:
    cmpq %rsi, %rbp
    jge L_G_next_i
    vbroadcastsd (%r14,%rbp,8), %ymm0
    movq %r12, %r15
    xorl %eax, %eax
L_G_j:
    cmpq %rcx, %rax
    jge L_G_k_done
    movl %ecx, %r10d
    andl $-4, %r10d
    cmpq %r10, %rax
    jge L_G_scalar
L_G_vec4:
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm1, %ymm2, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq $4, %rax
    cmpq %r10, %rax
    jl L_G_vec4
L_G_scalar:
    cmpq %rcx, %rax
    jge L_G_j_done
L_G_scalar1:
    movsd (%r13,%rax,8), %xmm1
    movsd (%r15,%rax,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r13,%rax,8)
    incq %rax
    cmpq %rcx, %rax
    jl L_G_scalar1
L_G_j_done:
    incq %rbp
    addq $8,%r15
    jmp L_G_k
L_G_k_done:
    decq %rbx
    addq $8,%r14
    addq $8,%r13
    movq %r12, %r15
    jmp L_G_row
L_G_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
