.text
.globl mm2
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq 56(%rsp), %r10          # B
    movq 64(%rsp), %r11          # C
    movq 72(%rsp), %r12          # D

    vmovsd %xmm0, %xmm8          # alpha
    vmovsd %xmm1, %xmm9          # beta

    vbroadcastsd %xmm8, %ymm10

    # Phase 1: tmp = alpha*A*B
    xorl %ebx, %ebx              # i
    movq %r8, %r13               # tmp row pointer
    movq %r9, %r14               # A row pointer

    # nj & -4
    movq %rsi, %r9
    andq $-4, %r9

.Lp1_outer:
    cmpq %rdi, %rbx
    jge .Lp1_done

    # Zero tmp row
    xorl %eax, %eax
.Lp1_zero:
    cmpq %r9, %rax
    jge .Lp1_zero_tail
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lp1_zero
.Lp1_zero_tail:
    cmpq %rsi, %rax
    jge .Lp1_zero_done
    movq $0, (%r13,%rax,8)
    incq %rax
    jmp .Lp1_zero_tail
.Lp1_zero_done:

    # k loop
    xorl %ebp, %ebp              # k
    movq %r10, %r15              # B row pointer = B[k]
.Lp1_k:
    cmpq %rdx, %rbp
    jge .Lp1_next_i

    # s = alpha * A[i][k]
    vmovsd (%r14,%rbp,8), %xmm0
    vmulsd %xmm8, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm11

    # j vector
    xorl %eax, %eax
.Lp1_j_vec:
    cmpq %r9, %rax
    jge .Lp1_j_tail
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd %ymm11, %ymm1, %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lp1_j_vec
.Lp1_j_tail:
    cmpq %rsi, %rax
    jge .Lp1_k_next
    vmovsd (%r15,%rax,8), %xmm1
    vmulsd %xmm11, %xmm1, %xmm1
    vmovsd (%r13,%rax,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r13,%rax,8)
    incq %rax
    jmp .Lp1_j_tail

.Lp1_k_next:
    incq %rbp
    # advance B row: +8*nj bytes
    addq %rsi, %r15
    addq %rsi, %r15
    addq %rsi, %r15
    addq %rsi, %r15
    addq %rsi, %r15
    addq %rsi, %r15
    addq %rsi, %r15
    addq %rsi, %r15   # no, that's 8x nj; we want 8*nj bytes, i.e., 8*nj.
    # We'll multiply by 8: leaq (%r15,%rsi,8), %r15
    leaq (%r15,%rsi,8), %r15
    jmp .Lp1_k

.Lp1_next_i:
    # advance tmp row: +8*nj
    leaq (%r13,%rsi,8), %r13
    # advance A row: +8*nk
    leaq (%r14,%rdx,8), %r14
    incq %rbx
    jmp .Lp1_outer

.Lp1_done:

    # ---------- Phase 2 ----------
    # Broadcast beta
    vbroadcastsd %xmm9, %ymm12

    xorl %ebx, %ebx              # i
    movq %r8, %r13               # tmp row
    movq %r12, %r14              # D row

    # nl & -4
    movq %rcx, %r9
    andq $-4, %r9

.Lp2_outer:
    cmpq %rdi, %rbx
    jge .Lp2_done

    # scale D row by beta
    xorl %eax, %eax
.Lp2_scale_vec:
    cmpq %r9, %rax
    jge .Lp2_scale_tail
    vmovupd (%r14,%rax,8), %ymm0
    vmulpd %ymm12, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rax,8)
    addq $4, %rax
    jmp .Lp2_scale_vec
.Lp2_scale_tail:
    cmpq %rcx, %rax
    jge .Lp2_scale_done
    vmovsd (%r14,%rax,8), %xmm0
    vmulsd %xmm9, %xmm0, %xmm0
    vmovsd %xmm0, (%r14,%rax,8)
    incq %rax
    jmp .Lp2_scale_tail
.Lp2_scale_done:

    # j loop
    xorl %ebp, %ebp              # j
    movq %r11, %r15              # C row pointer
.Lp2_j:
    cmpq %rsi, %rbp
    jge .Lp2_next_i

    # broadcast tmp[i][j]
    vmovsd (%r13,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm13

    # l loop
    xorl %eax, %eax
.Lp2_l_vec:
    cmpq %r9, %rax
    jge .Lp2_l_tail
    vmovupd (%r15,%rax,8), %ymm0
    vmulpd %ymm13, %ymm0, %ymm0
    vmovupd (%r14,%rax,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%rax,8)
    addq $4, %rax
    jmp .Lp2_l_vec
.Lp2_l_tail:
    cmpq %rcx, %rax
    jge .Lp2_j_next
    vmovsd (%r15,%rax,8), %xmm0
    vmulsd %xmm13, %xmm0, %xmm0
    vmovsd (%r14,%rax,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r14,%rax,8)
    incq %rax
    jmp .Lp2_l_tail

.Lp2_j_next:
    incq %rbp
    # C row stride = 8*nl
    leaq (%r15,%rcx,8), %r15
    jmp .Lp2_j

.Lp2_next_i:
    # tmp row += 8*nj
    leaq (%r13,%rsi,8), %r13
    # D row += 8*nl
    leaq (%r14,%rcx,8), %r14
    incq %rbx
    jmp .Lp2_outer

.Lp2_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
