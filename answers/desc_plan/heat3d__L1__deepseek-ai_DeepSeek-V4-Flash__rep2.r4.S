    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %r15        # tsteps
    movq  %rsi, %r12        # n
    movq  %rdx, %r13        # A
    movq  %rcx, %r14        # B

    # Compute constants
    leaq  -2(%r12), %r9     # n-2 (loop bound)
    movq  %r12, %rax
    imulq %rax, %rax        # n^2
    leaq  (,%rax,8), %rbp   # rbp = n*n*8 (stride_i in bytes)
    leaq  (,%r12,8), %r10   # r10 = n*8 (stride_j in bytes)

    # Outer tsteps loop
.L_tsteps_loop:
    testq %r15, %r15
    jz    .L_done

    # ---------- Phase 1: B = update(A) ----------
    movq  %r13, %rsi        # src = A
    movq  %r14, %rdi        # dst = B

    # i loop
    xorq  %rax, %rax        # i counter = 0 (will become offset)
.L1_i_loop:
    movq  %rax, %rcx        # i_offset = i * stride_i
    cmpq  %rbp, %rcx        # check if i >= (n-2)*stride_i
    jge   .L1_i_end

    leaq  (%rsi,%rcx), %r8  # src_plane_base = src + i*stride_i
    leaq  (%rdi,%rcx), %r11 # dst_plane_base = dst + i*stride_i

    # j loop
    xorq  %rbx, %rbx        # j_offset = 0
.L1_j_loop:
    cmpq  %r10, %rbx        # check if j >= (n-2)*stride_j
    jge   .L1_j_end

    leaq  (%r8,%rbx), %rsi  # src_row = src_plane_base + j*stride_j
    leaq  (%r11,%rbx), %rdi # dst_row = dst_plane_base + j*stride_j

    # k loop
    xorq  %rcx, %rcx        # k = 0
.L1_k_loop:
    cmpq  %r9, %rcx         # k < n-2?
    jge   .L1_k_end

    # load center src[i][j][k]
    movsd (%rsi,%rcx,8), %xmm0

    # src[i-1][j][k] = src_row - rbp + k*8
    movq  %rsi, %r13
    subq  %rbp, %r13
    movsd (%r13,%rcx,8), %xmm1

    # src[i+1][j][k] = src_row + rbp + k*8
    movq  %rsi, %r13
    addq  %rbp, %r13
    movsd (%r13,%rcx,8), %xmm2

    # src[i][j-1][k] = src_row - r10 + k*8
    movq  %rsi, %r13
    subq  %r10, %r13
    movsd (%r13,%rcx,8), %xmm3

    # src[i][j+1][k] = src_row + r10 + k*8
    movq  %rsi, %r13
    addq  %r10, %r13
    movsd (%r13,%rcx,8), %xmm4

    # src[i][j][k-1] = src_row + (k-1)*8
    leaq  -8(%rsi,%rcx,8), %r13
    movsd (%r13), %xmm5

    # src[i][j][k+1] = src_row + (k+1)*8
    leaq  8(%rsi,%rcx,8), %r13
    movsd (%r13), %xmm6

    # Constant 0.125
    movsd .L_0125(%rip), %xmm7

    # Compute term_i = (xmm1 + xmm2 - 2*xmm0)
    vaddsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm0, %xmm0, %xmm2   # 2*C
    vsubsd %xmm2, %xmm1, %xmm1

    # term_j = (xmm3 + xmm4 - 2*xmm0)
    vaddsd %xmm3, %xmm4, %xmm3
    vsubsd %xmm2, %xmm3, %xmm3

    # term_k = (xmm5 + xmm6 - 2*xmm0)
    vaddsd %xmm5, %xmm6, %xmm5
    vsubsd %xmm2, %xmm5, %xmm5

    # sum all terms
    vaddsd %xmm1, %xmm3, %xmm1
    vaddsd %xmm5, %xmm1, %xmm1

    # multiply by 0.125
    vmulsd %xmm7, %xmm1, %xmm1

    # add original C
    vaddsd %xmm0, %xmm1, %xmm1

    # store result to dst
    movsd %xmm1, (%rdi,%rcx,8)

    incq  %rcx
    jmp   .L1_k_loop

.L1_k_end:
    addq  %r10, %rbx        # j_offset += stride_j
    jmp   .L1_j_loop

.L1_j_end:
    addq  %rbp, %rax        # i_offset += stride_i
    jmp   .L1_i_loop

.L1_i_end:

    # ---------- Phase 2: A = update(B) ----------
    movq  %r14, %rsi        # src = B
    movq  %r13, %rdi        # dst = A

    # i loop
    xorq  %rax, %rax        # i counter = 0
.L2_i_loop:
    cmpq  %rbp, %rax        # i_offset >= (n-2)*stride_i?
    jge   .L2_i_end

    leaq  (%rsi,%rax), %r8  # src_plane_base
    leaq  (%rdi,%rax), %r11 # dst_plane_base

    # j loop
    xorq  %rbx, %rbx        # j_offset = 0
.L2_j_loop:
    cmpq  %r10, %rbx
    jge   .L2_j_end

    leaq  (%r8,%rbx), %rsi  # src_row
    leaq  (%r11,%rbx), %rdi # dst_row

    # k loop
    xorq  %rcx, %rcx        # k = 0
.L2_k_loop:
    cmpq  %r9, %rcx
    jge   .L2_k_end

    # load center src[i][j][k]
    movsd (%rsi,%rcx,8), %xmm0

    # src[i-1][j][k]
    movq  %rsi, %r13
    subq  %rbp, %r13
    movsd (%r13,%rcx,8), %xmm1

    # src[i+1][j][k]
    movq  %rsi, %r13
    addq  %rbp, %r13
    movsd (%r13,%rcx,8), %xmm2

    # src[i][j-1][k]
    movq  %rsi, %r13
    subq  %r10, %r13
    movsd (%r13,%rcx,8), %xmm3

    # src[i][j+1][k]
    movq  %rsi, %r13
    addq  %r10, %r13
    movsd (%r13,%rcx,8), %xmm4

    # src[i][j][k-1]
    leaq  -8(%rsi,%rcx,8), %r13
    movsd (%r13), %xmm5

    # src[i][j][k+1]
    leaq  8(%rsi,%rcx,8), %r13
    movsd (%r13), %xmm6

    # Constant 0.125
    movsd .L_0125(%rip), %xmm7

    # Compute term_i
    vaddsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm0, %xmm0, %xmm2   # 2*C
    vsubsd %xmm2, %xmm1, %xmm1

    # term_j
    vaddsd %xmm3, %xmm4, %xmm3
    vsubsd %xmm2, %xmm3, %xmm3

    # term_k
    vaddsd %xmm5, %xmm6, %xmm5
    vsubsd %xmm2, %xmm5, %xmm5

    # sum all terms
    vaddsd %xmm1, %xmm3, %xmm1
    vaddsd %xmm5, %xmm1, %xmm1

    # multiply by 0.125
    vmulsd %xmm7, %xmm1, %xmm1

    # add original C
    vaddsd %xmm0, %xmm1, %xmm1

    # store result
    movsd %xmm1, (%rdi,%rcx,8)

    incq  %rcx
    jmp   .L2_k_loop

.L2_k_end:
    addq  %r10, %rbx
    jmp   .L2_j_loop

.L2_j_end:
    addq  %rbp, %rax
    jmp   .L2_i_loop

.L2_i_end:

    # decrement tsteps
    decq  %r15
    jmp   .L_tsteps_loop

.L_done:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

    .section .rodata
.L_0125:
    .double 0.125

    .text
    .size heat3d, .-heat3d
