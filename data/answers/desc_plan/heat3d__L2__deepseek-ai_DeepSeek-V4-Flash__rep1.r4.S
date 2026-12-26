    .text
    .globl heat3d
    .type heat3d, @function

# heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # save original arguments in callee‑saved regs
    movq %rdi, %r8          # r8 = tsteps
    movq %rsi, %r12         # r12 = n
    movq %rdx, %r13         # r13 = A
    movq %rcx, %r14         # r14 = B

    # constants
    movq %r12, %rbx
    imulq %r12, %rbx        # rbx = n*n (plane size in elements)
    movq %rbx, %rax
    shlq $3, %rax
    movq %rax, %r15         # r15 = n*n*8 (byte offset for i dimension)
    movq %r12, %rax
    shlq $3, %rax
    movq %rax, %r11         # r11 = n*8 (byte offset for j dimension)

    movsd .Lc125(%rip), %xmm15   # 0.125

    # main step loop
step_loop:
    testq %r8, %r8
    jz .Ldone

    # Phase 1: B = A + 0.125*(stencil)
    # use rsi = i, rcx = j, rdx = k, r9 = temporary
    movq $1, %rsi
    movq %r12, %rax
    subq $2, %rax
    movq %rax, %r10         # r10 = n-2

.L1_i:
    cmpq %r10, %rsi
    jg .L1_done

    movq $1, %rcx
.L1_j:
    cmpq %r10, %rcx
    jg .L1_next_i

    # base offset for (i,j,1) in bytes
    movq %rsi, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    imulq %r12, %rax
    addq $1, %rax
    shlq $3, %rax

    leaq (%r13,%rax), %rdx      # rdx = pointer to A[i][j][1]
    leaq (%r14,%rax), %r9       # r9  = pointer to B[i][j][1]

    movq $1, %rax               # k = 1
.L1_k:
    cmpq %r10, %rax
    jg .L1_next_j

    # load center and six neighbors
    movsd (%rdx), %xmm0         # A[k]
    movsd -8(%rdx), %xmm1       # A[k-1]
    movsd 8(%rdx), %xmm2        # A[k+1]

    movq %rdx, %rbx
    subq %r15, %rbx
    movsd (%rbx), %xmm3         # A[i-1]
    movq %rdx, %rbx
    addq %r15, %rbx
    movsd (%rbx), %xmm4         # A[i+1]

    movq %rdx, %rbx
    subq %r11, %rbx
    movsd (%rbx), %xmm5         # A[j-1]
    movq %rdx, %rbx
    addq %r11, %rbx
    movsd (%rbx), %xmm6         # A[j+1]

    # laplacian = (k+1 + k-1 + i+1 + i-1 + j+1 + j-1) - 6*center
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm1, %xmm3
    addsd %xmm5, %xmm3          # sum of 6 neighbors

    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    addsd %xmm0, %xmm7          # 6*center

    subsd %xmm7, %xmm3          # laplacian

    # B[k] = A[k] + 0.125*laplacian
    mulsd %xmm15, %xmm3
    addsd %xmm0, %xmm3
    movsd %xmm3, (%r9)

    # advance
    addq $8, %rdx
    addq $8, %r9
    incq %rax
    jmp .L1_k

.L1_next_j:
    incq %rcx
    jmp .L1_j

.L1_next_i:
    incq %rsi
    jmp .L1_i

.L1_done:

    # Phase 2: A = B + 0.125*(stencil), swap source/dest
    movq %r13, %r9          # save A
    movq %r14, %r13         # source = B
    movq %r9, %r14          # dest   = A

    movq $1, %rsi
    movq %r12, %rax
    subq $2, %rax
    movq %rax, %r10

.L2_i:
    cmpq %r10, %rsi
    jg .L2_done

    movq $1, %rcx
.L2_j:
    cmpq %r10, %rcx
    jg .L2_next_i

    movq %rsi, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    imulq %r12, %rax
    addq $1, %rax
    shlq $3, %rax

    leaq (%r13,%rax), %rdx
    leaq (%r14,%rax), %r9

    movq $1, %rax
.L2_k:
    cmpq %r10, %rax
    jg .L2_next_j

    movsd (%rdx), %xmm0
    movsd -8(%rdx), %xmm1
    movsd 8(%rdx), %xmm2

    movq %rdx, %rbx
    subq %r15, %rbx
    movsd (%rbx), %xmm3
    movq %rdx, %rbx
    addq %r15, %rbx
    movsd (%rbx), %xmm4

    movq %rdx, %rbx
    subq %r11, %rbx
    movsd (%rbx), %xmm5
    movq %rdx, %rbx
    addq %r11, %rbx
    movsd (%rbx), %xmm6

    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm1, %xmm3
    addsd %xmm5, %xmm3

    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    addsd %xmm0, %xmm7

    subsd %xmm7, %xmm3
    mulsd %xmm15, %xmm3
    addsd %xmm0, %xmm3
    movsd %xmm3, (%r9)

    addq $8, %rdx
    addq $8, %r9
    incq %rax
    jmp .L2_k

.L2_next_j:
    incq %rcx
    jmp .L2_j

.L2_next_i:
    incq %rsi
    jmp .L2_i

.L2_done:
    # swap back
    movq %r13, %rax
    movq %r14, %r13
    movq %rax, %r14

    decq %r8
    jmp step_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .section .rodata
.Lc125:
    .double 0.125
