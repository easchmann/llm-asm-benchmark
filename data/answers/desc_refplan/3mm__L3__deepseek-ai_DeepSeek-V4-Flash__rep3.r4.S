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
    movq %r15, %r12          # B start
    # Precompute row strides
    imulq $8, %rsi, %rax     # 8*nj for E stride
    movq %rax, %r10          # save E stride
    imulq $8, %rdx, %rax     # 8*nk for A stride
    movq %rax, %r11          # save A stride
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
    jge L_E_j_done
    # compute r10 = nj & -4 (use another register for this)
    movl %esi, %ebp
    andl $-4, %ebp
    # vector part for j < r10
    cmpq %rbp, %rax
    jge L_E_scalar
L_E_vec4:
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm1, %ymm2, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq $4, %rax
    cmpq %rbp, %rax
    jl L_E_vec4
L_E_scalar:
    cmpq %rsi, %rax
    jge L_E_j_done
L_E_scalar1:
    movsd (%r15,%rax,8), %xmm1      # Z[k][j]
    mulsd %xmm0, %xmm1              # A[i][k] * Z[k][j]
    movsd (%r13,%rax,8), %xmm2      # current accumulator
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r13,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl L_E_scalar1
L_E_j_done:
    # next k
    incq %rbp
    jmp L_E_k
L_E_next_i:
    # next i
    decq %rbx
    addq %r11, %r14          # A row += 8*nk
    addq %r10, %r13          # E row += 8*nj
    jmp L_E_row
L_E_done:

    # ---- product F = C * D ----
    movq %rsi, %rbx          # i = 0 .. nj-1
    movq 72(%rsp), %r13      # F
    movq 80(%rsp), %r14      # C
    movq 88(%rsp), %r15      # D
    movq %r15, %r12          # D start
    # Precompute row strides
    imulq $8, %rcx, %rax     # 8*nl for F stride
    movq %rax, %r10          # save F stride
    imulq $8, %r8, %rax      # 8*nm for C stride
    movq %rax, %r11          # save C stride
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
    jge L_F_j_done
    movl %ecx, %ebp
    andl $-4, %ebp
    cmpq %rbp, %rax
    jge L_F_scalar
L_F_vec4:
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm1, %ymm2, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq $4, %rax
    cmpq %rbp, %rax
    jl L_F_vec4
L_F_scalar:
    cmpq %rcx, %rax
    jge L_F_j_done
L_F_scalar1:
    movsd (%r15,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%r13,%rax,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r13,%rax,8)
    incq %rax
    cmpq %rcx, %rax
    jl L_F_scalar1
L_F_j_done:
    incq %rbp
    jmp L_F_k
L_F_next_i:
    decq %rbx
    addq %r11, %r14          # C row += 8*nm
    addq %r10, %r13          # F row += 8*nl
    jmp L_F_row
L_F_done:

    # ---- product G = E * F ----
    movq %rdi, %rbx          # i = 0 .. ni-1
    movq 96(%rsp), %r13      # G
    movq %r9, %r14           # E
    movq 72(%rsp), %r15      # F
    movq %r15, %r12
    # Precompute row strides
    imulq $8, %rcx, %rax     # 8*nl for G stride
    movq %rax, %r10          # save G stride
    imulq $8, %rsi, %rax     # 8*nj for E stride (already have it, but recompute)
    movq %rax, %r11          # save E stride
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
    jge L_G_j_done
    movl %ecx, %ebp
    andl $-4, %ebp
    cmpq %rbp, %rax
    jge L_G_scalar
L_G_vec4:
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm1, %ymm2, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq $4, %rax
    cmpq %rbp, %rax
    jl L_G_vec4
L_G_scalar:
    cmpq %rcx, %rax
    jge L_G_j_done
L_G_scalar1:
    movsd (%r15,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%r13,%rax,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r13,%rax,8)
    incq %rax
    cmpq %rcx, %rax
    jl L_G_scalar1
L_G_j_done:
    incq %rbp
    jmp L_G_k
L_G_next_i:
    decq %rbx
    addq %r11, %r14          # E row += 8*nj
    addq %r10, %r13          # G row += 8*nl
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
