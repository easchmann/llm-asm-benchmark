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

    # Save parameters
    movq  %rdi, %r15        # tsteps
    movq  %rsi, %r12        # n
    movq  %rdx, %r13        # A
    movq  %rcx, %r14        # B

    # Compute constants
    leaq  -2(%r12), %r9     # n-2
    movq  %r12, %rax
    imulq %rax, %rax        # n^2
    leaq  (,%rax,8), %rbp   # rbp = n*n*8 (stride_i)
    leaq  (,%r12,8), %r10   # r10 = n*8 (stride_j)

    # Outer tsteps loop
.L_tsteps_loop:
    testq %r15, %r15
    jz    .L_done

    # Phase 1: B = update(A)
    movq  %r13, %rsi        # src = A
    movq  %r14, %rdi        # dst = B
    call  do_phase

    # Phase 2: A = update(B)
    movq  %r14, %rsi        # src = B
    movq  %r13, %rdi        # dst = A
    call  do_phase

    decq  %r15
    jmp   .L_tsteps_loop

.L_done:
    # Restore and return
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

#----------------------------------------------------------------------
# do_phase:
#   Inputs: rsi = src pointer, rdi = dst pointer
#   Uses:   r12 = n, r9 = n-2, rbp = stride_i, r10 = stride_j
#   Clobbers: rax, rcx, r8, r11, xmm0-xmm7
#   This routine must NOT clobber r12-r15, rbp, rbx
#----------------------------------------------------------------------
do_phase:
    # Save rbx and rbp because they are callee-saved and used here
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # (We already have rbp = stride_i, r12 = n, r9 = n-2, r10 = stride_j)
    # But r13 and r14 are also callee-saved, so we push them as well.

    # i loop
    movq  $1, %rax          # i = 1
    cmpq  %r9, %rax
    jg    .L_phase_done

.L_i_loop:
    # compute base offsets for plane i for src and dst
    movq  %rax, %rcx
    imulq %rbp, %rcx        # i * stride_i
    leaq  (%rsi,%rcx), %r8  # src_plane_base
    leaq  (%rdi,%rcx), %r11 # dst_plane_base

    # j loop
    movq  $1, %rbx          # j = 1
    cmpq  %r9, %rbx
    jg    .L_next_i

.L_j_loop:
    # compute row offset within plane
    movq  %rbx, %rcx
    imulq %r10, %rcx        # j * stride_j
    leaq  (%r8,%rcx), %rsi  # src_row = src_plane_base + j*stride_j
    leaq  (%r11,%rcx), %rdi # dst_row = dst_plane_base + j*stride_j

    # k loop (scalar)
    movq  $1, %rcx          # k = 1
    cmpq  %r9, %rcx
    jg    .L_next_j

.L_k_loop:
    # load center A[i][j][k]
    movsd (%rsi), %xmm0

    # A[i-1][j][k] = (rsi - rbp)
    movq  %rsi, %r13
    subq  %rbp, %r13
    movsd (%r13), %xmm1

    # A[i+1][j][k] = (rsi + rbp)
    movq  %rsi, %r13
    addq  %rbp, %r13
    movsd (%r13), %xmm2

    # A[i][j-1][k] = (rsi - r10)
    movq  %rsi, %r13
    subq  %r10, %r13
    movsd (%r13), %xmm3

    # A[i][j+1][k] = (rsi + r10)
    movq  %rsi, %r13
    addq  %r10, %r13
    movsd (%r13), %xmm4

    # A[i][j][k-1] = (rsi - 8)
    leaq  -8(%rsi), %r13
    movsd (%r13), %xmm5

    # A[i][j][k+1] = (rsi + 8)
    leaq  8(%rsi), %r13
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

    # store result to dst row at k
    movsd %xmm1, (%rdi)

    # increment pointers by 8 bytes (one double)
    addq  $8, %rsi
    addq  $8, %rdi

    # increment k
    incq  %rcx
    cmpq  %r9, %rcx
    jle   .L_k_loop

.L_next_j:
    incq  %rbx
    cmpq  %r9, %rbx
    jle   .L_j_loop

.L_next_i:
    incq  %rax
    cmpq  %r9, %rax
    jle   .L_i_loop

.L_phase_done:
    # restore callee-saved registers
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

    .section .rodata
.L_0125:
    .double 0.125
    .size heat3d, .-heat3d
