# gemver: rank-2 update of A, then x += beta * A^T * y + z, then w += alpha * A * x
#
# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Incoming (SysV AMD64):
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = u1
#   rcx = v1
#   r8  = u2
#   r9  = v2
#   [stack] w, x, y, z
#
# Dedicated register assignment used throughout the body:
#   r8  = n
#   r9  = u1
#   r10 = A
#   r11 = temp buffer base (n doubles on stack)
#   r12 = u2
#   r13 = v2
#   r14 = w
#   r15 = x
#   rbp = y
#   rbx = v1
#   rax = z
#   rdi = n - 4   (persistent bound used for the vectorized-loop cutoff)
#   rcx = outer loop index (i)
#   rdx = inner loop index (j)
#   rsi = scratch row pointer
#   ymm14 = alpha broadcast, ymm15 = beta broadcast (reserved)

    .text
    .globl gemver
    .type gemver, @function
gemver:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # stack args, offsets account for the 6 pushes above (48 bytes)
    movq 56(%rsp), %r14    # w
    movq 64(%rsp), %r15    # x
    movq 72(%rsp), %rbp    # y
    movq 80(%rsp), %rax    # z

    # move incoming register args into dedicated regs (careful about ordering)
    mov %r8, %r12          # u2
    mov %r9, %r13          # v2
    mov %rcx, %rbx         # v1
    mov %rdx, %r9          # u1
    mov %rsi, %r10         # A
    mov %rdi, %r8          # n

    vbroadcastsd %xmm0, %ymm14   # alpha broadcast
    vbroadcastsd %xmm1, %ymm15   # beta broadcast

    # allocate temp buffer of n doubles on the stack
    mov %r8, %r11
    shl $3, %r11
    sub %r11, %rsp
    mov %rsp, %r11         # r11 = temp buffer base

    # persistent vector-loop bound: n - 4
    mov %r8, %rdi
    sub $4, %rdi

    #####################################################################
    # Section 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    #####################################################################
    xor %rcx, %rcx
.Lr1_outer:
    cmp %r8, %rcx
    jge .Lr1_outer_done

    mov %rcx, %rsi
    imul %r8, %rsi
    shl $3, %rsi
    add %r10, %rsi          # row pointer = A + i*n*8

    vbroadcastsd (%r9,%rcx,8), %ymm0    # u1[i]
    vbroadcastsd (%r12,%rcx,8), %ymm1   # u2[i]

    xor %rdx, %rdx
.Lr1_inner_vec:
    cmp %rdi, %rdx
    jg .Lr1_inner_rem

    vmovupd (%rbx,%rdx,8), %ymm2
    vmovupd (%r13,%rdx,8), %ymm3
    vmulpd %ymm0, %ymm2, %ymm2
    vmulpd %ymm1, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd (%rsi,%rdx,8), %ymm4
    vaddpd %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi,%rdx,8)

    add $4, %rdx
    jmp .Lr1_inner_vec

.Lr1_inner_rem:
    cmp %r8, %rdx
    jge .Lr1_inner_done

    movsd (%rbx,%rdx,8), %xmm2
    movsd (%r13,%rdx,8), %xmm3
    mulsd %xmm0, %xmm2
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd (%rsi,%rdx,8), %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, (%rsi,%rdx,8)

    inc %rdx
    jmp .Lr1_inner_rem

.Lr1_inner_done:
    inc %rcx
    jmp .Lr1_outer
.Lr1_outer_done:

    #####################################################################
    # Section 2a: zero the temp buffer
    #####################################################################
    xor %rdx, %rdx
.Lz_vec:
    cmp %rdi, %rdx
    jg .Lz_rem

    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rdx,8)

    add $4, %rdx
    jmp .Lz_vec

.Lz_rem:
    cmp %r8, %rdx
    jge .Lz_done

    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r11,%rdx,8)

    inc %rdx
    jmp .Lz_rem
.Lz_done:

    #####################################################################
    # Section 2b: temp[j] += A[i][j] * y[i]   for all i
    #####################################################################
    xor %rcx, %rcx
.Lr2_outer:
    cmp %r8, %rcx
    jge .Lr2_outer_done

    mov %rcx, %rsi
    imul %r8, %rsi
    shl $3, %rsi
    add %r10, %rsi          # row pointer

    vbroadcastsd (%rbp,%rcx,8), %ymm0   # y[i]

    xor %rdx, %rdx
.Lr2_inner_vec:
    cmp %rdi, %rdx
    jg .Lr2_inner_rem

    vmovupd (%rsi,%rdx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r11,%rdx,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rdx,8)

    add $4, %rdx
    jmp .Lr2_inner_vec

.Lr2_inner_rem:
    cmp %r8, %rdx
    jge .Lr2_inner_done

    movsd (%rsi,%rdx,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%r11,%rdx,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r11,%rdx,8)

    inc %rdx
    jmp .Lr2_inner_rem

.Lr2_inner_done:
    inc %rcx
    jmp .Lr2_outer
.Lr2_outer_done:

    #####################################################################
    # Section 2c: x[j] = x[j] + beta*temp[j] + z[j]
    #####################################################################
    xor %rdx, %rdx
.Lc_vec:
    cmp %rdi, %rdx
    jg .Lc_rem

    vmovupd (%r11,%rdx,8), %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd (%r15,%rdx,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd (%rax,%rdx,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r15,%rdx,8)

    add $4, %rdx
    jmp .Lc_vec

.Lc_rem:
    cmp %r8, %rdx
    jge .Lc_done

    movsd (%r11,%rdx,8), %xmm0
    mulsd %xmm15, %xmm0
    movsd (%r15,%rdx,8), %xmm1
    addsd %xmm0, %xmm1
    movsd (%rax,%rdx,8), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r15,%rdx,8)

    inc %rdx
    jmp .Lc_rem
.Lc_done:

    #####################################################################
    # Section 3: w[i] += alpha * sum_j A[i][j] * x[j]
    #####################################################################
    xor %rcx, %rcx
.Lr3_outer:
    cmp %r8, %rcx
    jge .Lr3_outer_done

    mov %rcx, %rsi
    imul %r8, %rsi
    shl $3, %rsi
    add %r10, %rsi          # row pointer

    vxorpd %ymm0, %ymm0, %ymm0

    xor %rdx, %rdx
.Lr3_inner_vec:
    cmp %rdi, %rdx
    jg .Lr3_inner_rem

    vmovupd (%rsi,%rdx,8), %ymm1
    vmovupd (%r15,%rdx,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    add $4, %rdx
    jmp .Lr3_inner_vec

.Lr3_inner_rem:
    cmp %r8, %rdx
    jge .Lr3_reduce

    movsd (%rsi,%rdx,8), %xmm1
    movsd (%r15,%rdx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %rdx
    jmp .Lr3_inner_rem

.Lr3_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0 low = total dot product

    mulsd %xmm14, %xmm0             # alpha * dot
    movsd (%r14,%rcx,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r14,%rcx,8)

    inc %rcx
    jmp .Lr3_outer
.Lr3_outer_done:

    #####################################################################
    # epilogue: free temp buffer, restore callee-saved regs
    #####################################################################
    mov %r8, %rax
    shl $3, %rax
    add %rax, %rsp

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size gemver, . - gemver
