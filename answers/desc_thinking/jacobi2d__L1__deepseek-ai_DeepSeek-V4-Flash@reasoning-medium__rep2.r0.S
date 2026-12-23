.section .rodata
.align 16
.LC0: .double 0.2, 0.2
.LC1: .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi2d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load constants
    movsd .LC1, %xmm14          # scalar 0.2
    movupd .LC0, %xmm15         # vector {0.2, 0.2}

    # Save argument registers in callee-saved regs
    movq %rdx, %r9              # r9 = A
    movq %rsi, %r10             # r10 = n
    movq %rcx, %r15             # r15 = B
    movq %rdi, %r11             # r11 = tsteps

    leaq -2(%r10), %r13         # r13 = n-2 (interior size)

.Ltstep_loop:
    testq %r11, %r11
    jz .Ldone

    # ---------- B update from A ----------
    movq $1, %r12               # i = 1
.LB_i_loop:
    cmpq %r13, %r12
    jg .LB_i_done

    movq %r12, %rax
    imulq %r10, %rax            # rax = i*n

    # p_cur = A + i*n + 1  (element j)
    leaq 8(%r9,%rax,8), %rdi
    # p_left = A + i*n + 0  (element j-1)
    leaq (%r9,%rax,8), %rsi
    # p_right = A + i*n + 2  (element j+1)
    leaq 16(%r9,%rax,8), %rdx

    # (i-1)*n
    leaq -1(%r12), %r14
    imulq %r10, %r14
    # p_up = A + (i-1)*n + 1
    leaq 8(%r9,%r14,8), %rcx

    # (i+1)*n
    leaq 1(%r12), %r14
    imulq %r10, %r14
    # p_down = A + (i+1)*n + 1
    leaq 8(%r9,%r14,8), %r8

    # p_B = B + i*n + 1
    leaq 8(%r15,%rax,8), %rbx

    # Pair count = (n-2) / 2
    movq %r13, %rax
    shrq $1, %rax
    testq %rax, %rax
    jz .LB_tail

.LB_pair_loop:
    movupd (%rdi), %xmm0        # A[i][j], A[i][j+1]
    movupd (%rsi), %xmm1        # A[i][j-1], A[i][j]
    movupd (%rdx), %xmm2        # A[i][j+1], A[i][j+2]
    movupd (%rcx), %xmm3        # A[i-1][j], A[i-1][j+1]
    movupd (%r8),  %xmm4        # A[i+1][j], A[i+1][j+1]

    addpd %xmm1, %xmm0
    addpd %xmm2, %xmm0
    addpd %xmm3, %xmm0
    addpd %xmm4, %xmm0
    mulpd %xmm15, %xmm0
    movupd %xmm0, (%rbx)

    addq $16, %rdi
    addq $16, %rsi
    addq $16, %rdx
    addq $16, %rcx
    addq $16, %r8
    addq $16, %rbx

    decq %rax
    jnz .LB_pair_loop

.LB_tail:
    testq $1, %r13              # odd number of interior cols?
    jz .LB_next_i

    # scalar for last interior element (j = n-2)
    movsd (%rdi), %xmm0
    addsd (%rsi), %xmm0
    addsd (%rdx), %xmm0
    addsd (%rcx), %xmm0
    addsd (%r8),  %xmm0
    mulsd %xmm14, %xmm0
    movsd %xmm0, (%rbx)

.LB_next_i:
    incq %r12
    jmp .LB_i_loop
.LB_i_done:

    # ---------- A update from B ----------
    movq $1, %r12               # i = 1
.LA_i_loop:
    cmpq %r13, %r12
    jg .LA_i_done

    movq %r12, %rax
    imulq %r10, %rax            # rax = i*n

    # p_cur = B + i*n + 1
    leaq 8(%r15,%rax,8), %rdi
    # p_left = B + i*n + 0
    leaq (%r15,%rax,8), %rsi
    # p_right = B + i*n + 2
    leaq 16(%r15,%rax,8), %rdx

    # (i-1)*n
    leaq -1(%r12), %r14
    imulq %r10, %r14
    # p_up = B + (i-1)*n + 1
    leaq 8(%r15,%r14,8), %rcx

    # (i+1)*n
    leaq 1(%r12), %r14
    imulq %r10, %r14
    # p_down = B + (i+1)*n + 1
    leaq 8(%r15,%r14,8), %r8

    # p_A = A + i*n + 1
    leaq 8(%r9,%rax,8), %rbx

    # Pair count = (n-2) / 2
    movq %r13, %rax
    shrq $1, %rax
    testq %rax, %rax
    jz .LA_tail

.LA_pair_loop:
    movupd (%rdi), %xmm0        # B[i][j], B[i][j+1]
    movupd (%rsi), %xmm1        # B[i][j-1], B[i][j]
    movupd (%rdx), %xmm2        # B[i][j+1], B[i][j+2]
    movupd (%rcx), %xmm3        # B[i-1][j], B[i-1][j+1]
    movupd (%r8),  %xmm4        # B[i+1][j], B[i+1][j+1]

    addpd %xmm1, %xmm0
    addpd %xmm2, %xmm0
    addpd %xmm3, %xmm0
    addpd %xmm4, %xmm0
    mulpd %xmm15, %xmm0
    movupd %xmm0, (%rbx)

    addq $16, %rdi
    addq $16, %rsi
    addq $16, %rdx
    addq $16, %rcx
    addq $16, %r8
    addq $16, %rbx

    decq %rax
    jnz .LA_pair_loop

.LA_tail:
    testq $1, %r13
    jz .LA_next_i

    movsd (%rdi), %xmm0
    addsd (%rsi), %xmm0
    addsd (%rdx), %xmm0
    addsd (%rcx), %xmm0
    addsd (%r8),  %xmm0
    mulsd %xmm14, %xmm0
    movsd %xmm0, (%rbx)

.LA_next_i:
    incq %r12
    jmp .LA_i_loop
.LA_i_done:

    decq %r11
    jmp .Ltstep_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size jacobi2d, .-jacobi2d
