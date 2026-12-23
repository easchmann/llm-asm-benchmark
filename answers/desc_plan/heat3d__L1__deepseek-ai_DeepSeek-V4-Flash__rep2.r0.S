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
1:
    testq %r15, %r15
    jz    9f

    # Phase 1: B = update(A)
    movq  %r13, %rsi        # src = A
    movq  %r14, %rdi        # dst = B
    call  do_phase

    # Phase 2: A = update(B)
    movq  %r14, %rsi        # src = B
    movq  %r13, %rdi        # dst = A
    call  do_phase

    decq  %r15
    jmp   1b
9:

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
#   Clobbers: rax, rcx, r8, r11, xmm0-xmm7, maybe others
#----------------------------------------------------------------------
do_phase:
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

    # load A[i-1][j][k] (one stride_i back)
    movsd -0(%rbp,%rsi), %xmm1   # actually (rsi - rbp)
    # fix: use separate register
    leaq  -0(%rbp,%rsi), %r8
    movsd (%r8), %xmm1

    # load A[i+1][j][k] (one stride_i forward)
    leaq  0(%rbp,%rsi), %r8
    movsd (%r8), %xmm2

    # load A[i][j-1][k] (one stride_j back)
    leaq  -0(%r10,%rsi), %r8
    movsd (%r8), %xmm3

    # load A[i][j+1][k] (one stride_j forward)
    leaq  0(%r10,%rsi), %r8
    movsd (%r8), %xmm4

    # load A[i][j][k-1] (one element back)
    leaq  -8(%rsi), %r8
    movsd (%r8), %xmm5

    # load A[i][j][k+1] (one element forward)
    leaq  8(%rsi), %r8
    movsd (%r8), %xmm6

    # compute: x = C + 0.125*((prev_i - 2*C + next_i) + (prev_j - 2*C + next_j) + (prev_k - 2*C + next_k))
    # We'll compute step by step with scalar scalar instructions.
    # tmp = 0.125
    movsd .L_0125(%rip), %xmm7

    # term_i = ( (xmm1 - 2*xmm0) + xmm2 )
    vaddsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm0, %xmm0, %xmm2   # 2*C
    vsubsd %xmm2, %xmm1, %xmm1   # term_i part

    # term_j = ( (xmm3 - 2*xmm0) + xmm4 )
    vaddsd %xmm3, %xmm4, %xmm3
    vsubsd %xmm2, %xmm3, %xmm3   # term_j part

    # term_k = ( (xmm5 - 2*xmm0) + xmm6 )
    vaddsd %xmm5, %xmm6, %xmm5
    vsubsd %xmm2, %xmm5, %xmm5   # term_k part

    # sum terms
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
    ret

    .section .rodata
.L_0125:
    .double 0.125
    .size heat3d, .-heat3d
