    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14          # tsteps
    movq %rsi, %r12          # n
    movq %rdx, %r15          # A
    movq %rcx, %rbx          # B

    # n^2
    movq %r12, %rax
    imulq %r12, %rax
    movq %rax, %r13

    # n-1
    movq %r12, %r11
    subq $1, %r11

    # constants
    movsd .LC0(%rip), %xmm8  # 0.125
    movsd .LC1(%rip), %xmm9  # 0.25

    # offsets in bytes
    imulq $8, %r13, %rcx     # N2*8
    imulq $8, %r12, %rdx     # n*8

.Lt_loop:
    testq %r14, %r14
    jz .Lend_t_loop

    # ---------- B = stencil(A) ----------
    movq $1, %r8             # i = 1
.Li_loop1:
    cmpq %r11, %r8
    jge .Lend_i_loop1

    movq $1, %r9             # j = 1
.Lj_loop1:
    cmpq %r11, %r9
    jge .Lend_j_loop1

    # base = i*N2 + j*n
    movq %r8, %rax
    imulq %r13, %rax
    movq %r9, %rdi
    imulq %r12, %rdi
    addq %rdi, %rax          # base in rax

    # A_cur = A + (base+1)*8, B_cur = B + (base+1)*8
    leaq 8(%r15,%rax,8), %r10
    leaq 8(%rbx,%rax,8), %rsi

    movq $1, %rdi            # k = 1
.Lk_loop1:
    cmpq %r11, %rdi
    jge .Lend_k_loop1

    # cur
    movsd (%r10), %xmm0

    # A[i+1] = cur + N2*8
    movq %r10, %rax
    addq %rcx, %rax
    movsd (%rax), %xmm1      # next_i

    # A[i-1] = cur - N2*8
    movq %r10, %rax
    subq %rcx, %rax
    movsd (%rax), %xmm2      # prev_i

    # A[j+1] = cur + n*8
    movq %r10, %rax
    addq %rdx, %rax
    movsd (%rax), %xmm3      # next_j

    # A[j-1] = cur - n*8
    movq %r10, %rax
    subq %rdx, %rax
    movsd (%rax), %xmm4      # prev_j

    # A[k+1] = cur + 8
    movq %r10, %rax
    addq $8, %rax
    movsd (%rax), %xmm5      # next_k

    # A[k-1] = cur - 8
    movq %r10, %rax
    subq $8, %rax
    movsd (%rax), %xmm6      # prev_k

    # sum = next_i + prev_i + next_j + prev_j + next_k + prev_k
    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    addsd %xmm5, %xmm6
    addsd %xmm6, %xmm2

    # 0.125 * sum
    mulsd %xmm8, %xmm2
    # 0.25 * cur
    mulsd %xmm9, %xmm0
    # result
    addsd %xmm0, %xmm2

    movsd %xmm2, (%rsi)

    # advance pointers
    addq $8, %r10
    addq $8, %rsi
    incq %rdi
    jmp .Lk_loop1
.Lend_k_loop1:

    incq %r9
    jmp .Lj_loop1
.Lend_j_loop1:

    incq %r8
    jmp .Li_loop1
.Lend_i_loop1:

    # ---------- A = stencil(B) ----------
    movq $1, %r8             # i = 1
.Li_loop2:
    cmpq %r11, %r8
    jge .Lend_i_loop2

    movq $1, %r9             # j = 1
.Lj_loop2:
    cmpq %r11, %r9
    jge .Lend_j_loop2

    # base = i*N2 + j*n
    movq %r8, %rax
    imulq %r13, %rax
    movq %r9, %rdi
    imulq %r12, %rdi
    addq %rdi, %rax          # base in rax

    # A_cur (reading from B) = B + (base+1)*8, B_cur (writing to A) = A + (base+1)*8
    leaq 8(%rbx,%rax,8), %r10
    leaq 8(%r15,%rax,8), %rsi

    movq $1, %rdi            # k = 1
.Lk_loop2:
    cmpq %r11, %rdi
    jge .Lend_k_loop2

    # cur (from B)
    movsd (%r10), %xmm0

    # B[i+1]
    movq %r10, %rax
    addq %rcx, %rax
    movsd (%rax), %xmm1

    # B[i-1]
    movq %r10, %rax
    subq %rcx, %rax
    movsd (%rax), %xmm2

    # B[j+1]
    movq %r10, %rax
    addq %rdx, %rax
    movsd (%rax), %xmm3

    # B[j-1]
    movq %r10, %rax
    subq %rdx, %rax
    movsd (%rax), %xmm4

    # B[k+1]
    movq %r10, %rax
    addq $8, %rax
    movsd (%rax), %xmm5

    # B[k-1]
    movq %r10, %rax
    subq $8, %rax
    movsd (%rax), %xmm6

    # sum
    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    addsd %xmm5, %xmm6
    addsd %xmm6, %xmm2

    mulsd %xmm8, %xmm2
    mulsd %xmm9, %xmm0
    addsd %xmm0, %xmm2

    movsd %xmm2, (%rsi)

    addq $8, %r10
    addq $8, %rsi
    incq %rdi
    jmp .Lk_loop2
.Lend_k_loop2:

    incq %r9
    jmp .Lj_loop2
.Lend_j_loop2:

    incq %r8
    jmp .Li_loop2
.Lend_i_loop2:

    decq %r14               # tsteps--
    jmp .Lt_loop
.Lend_t_loop:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .section .rodata
.LC0:
    .double 0.125
.LC1:
    .double 0.25
    .size heat3d, .-heat3d
