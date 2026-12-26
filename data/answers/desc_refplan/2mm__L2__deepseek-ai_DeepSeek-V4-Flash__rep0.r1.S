.globl mm2
.text

# void mm2(
#   long ni,        rdi
#   long nj,        rsi
#   long nk,        rdx
#   long nl,        rcx
#   double alpha,   xmm0
#   double beta,    xmm1
#   double *tmp,    r8
#   const double *A, r9
#   const double *B,  stack [+8]
#   const double *C,  stack [+16]
#   double *D,        stack [+24]
# )
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load B, C, D from stack after the 6 pushes (48 bytes added)
    movq 56(%rsp), %r10   # B
    movq 64(%rsp), %r11   # C
    movq 72(%rsp), %r12   # D

    # Phase 1: tmp = alpha * A * B
    # rbx = i, rbp = k, r13 = tmp row, r14 = A row, r15 = B row
    xorl %ebx, %ebx       # i = 0
.L1_i_loop:
    cmpq %rdi, %rbx
    jge .L1_done

    # tmp row pointer = tmp + i*nj*8
    movq %rsi, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq %r8, %rax
    movq %rax, %r13

    # A row pointer = A + i*nk*8
    movq %rdx, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq %r9, %rax
    movq %rax, %r14

    # Zero the tmp row (nj elements)
    xorl %ecx, %ecx       # j = 0
    movq %rsi, %r15
    andq $-4, %r15        # vector count = nj & ~3
.L1_zero_vec:
    cmpq %r15, %rcx
    jge .L1_zero_scalar
    vmovupd %ymm0, (%r13,%rcx,8)
    addq $4, %rcx
    jmp .L1_zero_vec
.L1_zero_scalar:
    cmpq %rsi, %rcx
    jge .L1_zero_done
    movq $0, (%r13,%rcx,8)
    incq %rcx
    jmp .L1_zero_scalar
.L1_zero_done:

    # k loop: k = 0 to nk-1
    xorl %ebp, %ebp       # k = 0
.L1_k_loop:
    cmpq %rdx, %rbp
    jge .L1_next_i

    # s = alpha * A[i][k]
    movq (%r14,%rbp,8), %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vbroadcastsd %xmm4, %ymm3   # ymm3 = broadcast(s)

    # B row pointer = B + k*nj*8
    movq %rsi, %rax
    imulq %rbp, %rax
    shlq $3, %rax
    addq %r10, %rax
    movq %rax, %r15

    # j vector loop: j = 0 to (nj & ~3)-1
    xorl %ecx, %ecx       # j = 0
    movq %rsi, %r9
    andq $-4, %r9
.L1_j_vec:
    cmpq %r9, %rcx
    jge .L1_j_scalar
    vmovupd (%r15,%rcx,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd (%r13,%rcx,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rcx,8)
    addq $4, %rcx
    jmp .L1_j_vec
.L1_j_scalar:
    # scalar tail
    cmpq %rsi, %rcx
    jge .L1_j_done
    movq (%r15,%rcx,8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm4
    movq (%r13,%rcx,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    movq %xmm5, (%r13,%rcx,8)
    incq %rcx
    jmp .L1_j_scalar
.L1_j_done:

    incq %rbp
    jmp .L1_k_loop

.L1_next_i:
    incq %rbx
    jmp .L1_i_loop
.L1_done:

    # Phase 2: D = beta * D + tmp * C
    # rbx = i, rbp = j, r13 = tmp row, r14 = D row, r15 = C row
    vbroadcastsd %xmm1, %ymm3   # beta broadcast (for scaling below)
    xorl %ebx, %ebx       # i = 0
.L2_i_loop:
    cmpq %rdi, %rbx
    jge .L2_done

    # D row pointer = D + i*nl*8
    movq %rcx, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq %r12, %rax
    movq %rax, %r14

    # tmp row pointer = tmp + i*nj*8
    movq %rsi, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq %r8, %rax
    movq %rax, %r13

    # Scale D row by beta (vector + scalar)
    xorl %eax, %eax       # l = 0
    movq %rcx, %r15
    andq $-4, %r15        # nl & ~3
.L2_scale_vec:
    cmpq %r15, %rax
    jge .L2_scale_scalar
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp .L2_scale_vec
.L2_scale_scalar:
    cmpq %rcx, %rax
    jge .L2_scale_done
    movq (%r14,%rax,8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm4
    movq %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .L2_scale_scalar
.L2_scale_done:

    # j loop: j = 0 to nj-1
    xorl %ebp, %ebp       # j = 0
.L2_j_loop:
    cmpq %rsi, %rbp
    jge .L2_next_i

    # scalar tmp[i][j] -> broadcast
    movq (%r13,%rbp,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # C row pointer = C + j*nl*8
    movq %rcx, %rax
    imulq %rbp, %rax
    shlq $3, %rax
    addq %r11, %rax
    movq %rax, %r15

    # l vector loop: l = 0 to (nl & ~3)-1
    xorl %eax, %eax       # l = 0
    movq %rcx, %r9
    andq $-4, %r9
.L2_l_vec:
    cmpq %r9, %rax
    jge .L2_l_scalar
    vmovupd (%r15,%rax,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vmovupd (%r14,%rax,8), %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r14,%rax,8)
    addq $4, %rax
    jmp .L2_l_vec
.L2_l_scalar:
    # scalar tail
    cmpq %rcx, %rax
    jge .L2_l_done
    movq (%r15,%rax,8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm5
    movq (%r14,%rax,8), %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    movq %xmm6, (%r14,%rax,8)
    incq %rax
    jmp .L2_l_scalar
.L2_l_done:

    incq %rbp
    jmp .L2_j_loop

.L2_next_i:
    incq %rbx
    jmp .L2_i_loop
.L2_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
