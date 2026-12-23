/* call-id: 850480 */
.text
.globl trmm
trmm:
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r12          # m
    movq %rsi, %r13          # n
    movq %rdx, %r15          # A
    movq %rcx, %r14          # B

    # -----------------------------------------------------------------
    # Scale B by alpha: B[i][j] *= alpha for all i,j
    # -----------------------------------------------------------------
    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha replicated 4 times
    xorl %r11d, %r11d           # i = 0
.Lscale_row:
    cmpq %r12, %r11
    jge .Lscale_done
    # compute row pointer = B + i*n*8
    movq %r11, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%r14,%rax), %r8       # r8 = &B[i][0]
    movq %r13, %rcx             # remaining = n
    xorl %r9d, %r9d             # j = 0
.Lscale_vec:
    cmpq $4, %rcx
    jl .Lscale_tail
    vmovupd (%r8,%r9,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r9,8)
    addq $4, %r9
    subq $4, %rcx
    jmp .Lscale_vec
.Lscale_tail:
    testq %rcx, %rcx
    jz .Lscale_row_next
.Lscale_tail_loop:
    movsd (%r8,%r9,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r8,%r9,8)
    incq %r9
    decq %rcx
    jnz .Lscale_tail_loop
.Lscale_row_next:
    incq %r11
    jmp .Lscale_row
.Lscale_done:

    # -----------------------------------------------------------------
    # Triangular update: B = A^T * B (A unit lower triangular)
    # For each k (1..m-1), for each i (0..k-1):
    #   a = A[k][i]
    #   B[i][:] += a * B[k][:]
    # -----------------------------------------------------------------
    movq $1, %r8                # k = 1
.Lk_loop:
    cmpq %r12, %r8
    jge .Ldone                  # if k >= m, exit

    # source row pointer Bk = B + k*n*8
    movq %r8, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%r14,%rax), %r10      # r10 = &B[k][0]

    xorl %r9d, %r9d             # i = 0
.Li_loop:
    cmpq %r8, %r9
    jge .Lk_loop_next           # if i >= k, next k

    # dest row pointer Bi = B + i*n*8
    movq %r9, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%r14,%rax), %r11      # r11 = &B[i][0]

    # a = A[k*m + i]  (row-major, m columns)
    movq %r8, %rax
    imulq %r12, %rax
    addq %r9, %rax
    leaq (%r15,%rax,8), %rsi    # &A[k][i]
    vmovsd (%rsi), %xmm1        # a
    vbroadcastsd %xmm1, %ymm1   # ymm1 = a replicated

    # daxpy: B[i][j] += a * B[k][j] for j=0..n-1
    movq %r13, %rdx             # remaining = n
    xorl %ecx, %ecx             # j = 0
.Ldaxpy_vec:
    cmpq $4, %rdx
    jl .Ldaxpy_tail
    vmovupd (%r10,%rcx,8), %ymm2    # load B[k][j]
    vmulpd %ymm1, %ymm2, %ymm2      # a * B[k][j]
    vmovupd (%r11,%rcx,8), %ymm3    # load B[i][j]
    vaddpd %ymm2, %ymm3, %ymm3      # B[i][j] + a*B[k][j]
    vmovupd %ymm3, (%r11,%rcx,8)    # store
    addq $4, %rcx
    subq $4, %rdx
    jmp .Ldaxpy_vec
.Ldaxpy_tail:
    testq %rdx, %rdx
    jz .Li_loop_next
.Ldaxpy_tail_loop:
    movsd (%r10,%rcx,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r11,%rcx,8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r11,%rcx,8)
    incq %rcx
    decq %rdx
    jnz .Ldaxpy_tail_loop

.Li_loop_next:
    incq %r9
    jmp .Li_loop

.Lk_loop_next:
    incq %r8
    jmp .Lk_loop

.Ldone:
    # restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
