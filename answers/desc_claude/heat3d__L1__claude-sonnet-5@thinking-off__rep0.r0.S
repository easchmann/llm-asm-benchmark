# void heat3d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Repeated tsteps times:
#   B[interior] = stencil(A)
#   A[interior] = stencil(B)
#
# stencil(X)[i][j][k] = X[i][j][k]
#   + 0.125*(X[i+1][j][k] - 2*X[i][j][k] + X[i-1][j][k])
#   + 0.125*(X[i][j+1][k] - 2*X[i][j][k] + X[i][j-1][k])
#   + 0.125*(X[i][j][k+1] - 2*X[i][j][k] + X[i][j][k-1])
#
# This file implements heat3d_sweep(src, dst, n) which writes dst's
# interior from src, and heat3d which calls it 2*tsteps times alternating
# src/dst between A and B.

    .text
    .globl heat3d
    .type heat3d, @function

# ---------------------------------------------------------------------
# heat3d_sweep: one stencil sweep.
# Args (SysV): rdi = src, rsi = dst, rdx = n
# Clobbers many registers; callee-saved ones are preserved internally.
# ---------------------------------------------------------------------
    .type heat3d_sweep, @function
heat3d_sweep:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    # Keep stable copies:
    movq %rdi, %r14      # r14 = src base pointer
    movq %rsi, %r15      # r15 = dst base pointer
    movq %rdx, %r12      # r12 = n

    movq %r12, %rbx
    imulq %r12, %rbx     # rbx = n*n

    # loop bound: last valid index = n-2
    movq %r12, %rbp
    subq $2, %rbp         # rbp = n-2

    movq $1, %r8           # r8 = i, from 1 to n-2
.Li_loop:
    cmpq %rbp, %r8
    jg .Ldone_sweep

    movq $1, %r9            # r9 = j, from 1 to n-2
.Lj_loop:
    cmpq %rbp, %r9
    jg .Li_next

    # Compute row base element index: (i*n + j)*n
    movq %r8, %r10
    imulq %r12, %r10        # i*n
    addq %r9, %r10          # i*n + j
    imulq %r12, %r10        # (i*n+j)*n  = base index for k=0 in this row

    # Byte offset
    leaq (%r14,%r10,8), %r11   # r11 = &src[i][j][0]   (base pointer for k loop)
    leaq (%r15,%r10,8), %rdi   # rdi = &dst[i][j][0]

    # Precompute neighbor row pointers (all relative to r11, since n*n and n strides constant):
    #   src_ip1 = r11 + n*n*8
    #   src_im1 = r11 - n*n*8
    #   src_jp1 = r11 + n*8
    #   src_jm1 = r11 - n*8
    movq %rbx, %rsi          # rsi = n*n  (temp, will restore dst ptr differently - use separate reg)
    # We'll compute byte strides directly:
    leaq (%r11,%rbx,8), %rcx     # rcx = src_ip1 = &src[i+1][j][0]
    movq %rbx, %rax
    negq %rax
    leaq (%r11,%rax,8), %rsi     # rsi = src_im1 = &src[i-1][j][0]
    leaq (%r11,%r12,8), %rdx     # rdx = src_jp1 = &src[i][j+1][0]
    movq %r12, %rax
    negq %rax
    leaq (%r11,%rax,8), %rax     # rax = src_jm1 = &src[i][j-1][0]

    # Now registers in use for this j-row:
    #   r11 = src_center (&src[i][j][0])
    #   rdi = dst_center (&dst[i][j][0])
    #   rcx = src_ip1
    #   rsi = src_im1
    #   rdx = src_jp1
    #   rax = src_jm1
    #   r8 = i, r9 = j, r10 free now, r12 = n, rbx = n*n, rbp = n-2, r14,r15 = base ptrs
    # Free regs for k-loop: r10, r13

    movq $1, %r10            # r10 = k, from 1 to n-2

    # Precompute vector constants
    # We'll process k in scalar (simplicity/correctness over max throughput),
    # but use SSE2 scalar double ops.

.Lk_loop:
    cmpq %rbp, %r10
    jg .Lj_next

    # Load center value: src_center[k]
    movsd (%r11,%r10,8), %xmm0        # xmm0 = center
    movsd %xmm0, %xmm1                 # keep a copy of center for jm1/km computations
    movsd %xmm0, %xmm7                 # accumulator starts as center (result)

    # term i: A[i+1] - 2*A[i] + A[i-1]
    movsd (%rcx,%r10,8), %xmm2         # ip1
    movsd (%rsi,%r10,8), %xmm3         # im1
    addsd %xmm3, %xmm2                 # ip1+im1
    movsd %xmm0, %xmm4
    addsd %xmm4, %xmm4                 # 2*center
    subsd %xmm4, %xmm2                 # (ip1+im1) - 2*center
    mulsd .Lc0125(%rip), %xmm2
    addsd %xmm2, %xmm7

    # term j: A[i][j+1] - 2*A[i][j] + A[i][j-1]
    movsd (%rdx,%r10,8), %xmm2         # jp1
    movsd (%rax,%r10,8), %xmm3         # jm1
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm4
    addsd %xmm4, %xmm4
    subsd %xmm4, %xmm2
    mulsd .Lc0125(%rip), %xmm2
    addsd %xmm2, %xmm7

    # term k: A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1]
    movsd 8(%r11,%r10,8), %xmm2        # k+1
    movsd -8(%r11,%r10,8), %xmm3       # k-1
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm4
    addsd %xmm4, %xmm4
    subsd %xmm4, %xmm2
    mulsd .Lc0125(%rip), %xmm2
    addsd %xmm2, %xmm7

    movsd %xmm7, (%rdi,%r10,8)

    incq %r10
    jmp .Lk_loop

.Lj_next:
    incq %r9
    jmp .Lj_loop

.Li_next:
    incq %r8
    jmp .Li_loop

.Ldone_sweep:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size heat3d_sweep, .-heat3d_sweep

# ---------------------------------------------------------------------
# heat3d: driver, alternates sweeps between A and B, tsteps times.
# ---------------------------------------------------------------------
heat3d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r12      # tsteps
    movq %rsi, %r13      # n
    movq %rdx, %r14       # A
    movq %rcx, %r15       # B

    testq %r12, %r12
    jle .Lh_done

.Lstep_loop:
    # B <- stencil(A)
    movq %r14, %rdi
    movq %r15, %rsi
    movq %r13, %rdx
    call heat3d_sweep

    # A <- stencil(B)
    movq %r15, %rdi
    movq %r14, %rsi
    movq %r13, %rdx
    call heat3d_sweep

    decq %r12
    jnz .Lstep_loop

.Lh_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.Lc0125:
    .quad 0x3FC0000000000000   # 0.125 in IEEE-754 double
