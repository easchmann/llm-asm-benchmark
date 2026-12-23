.globl jacobi2d
# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V AMD64 calling convention

.text
jacobi2d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # align stack

    movq %rdi, %r14        # tsteps
    movq %rsi, %r15        # n
    movq %rdx, %r12        # A
    movq %rcx, %r13        # B

    # Precompute row stride in bytes: n * 8
    leaq (,%r15,8), %rax   # rax = n*8
    movq %rax, %rbx        # rbx = row_stride

    # Outer loop over tsteps
step_loop:
    testq %r14, %r14
    jz done

    # First half-step: A -> B
    # r12 = A (source), r13 = B (dest)
    call half_step

    # Second half-step: B -> A
    # swap source/dest
    movq %r12, %rcx        # temp
    movq %r13, %r12
    movq %rcx, %r13
    call half_step
    # swap back for next iteration
    movq %r12, %rcx
    movq %r13, %r12
    movq %rcx, %r13

    decq %r14
    jmp step_loop

done:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# --------------------------
# half_step: uses r12=src, r13=dst, r15=n, rbx=row_stride
# computes one Jacobi update from src to dst
# --------------------------
half_step:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq $1, %rbp          # i = 1
    movq %r15, %rax
    subq $1, %rax          # n-1
    movq %rax, %r14        # last interior row index

row_loop:
    cmpq %r14, %rbp
    jg row_loop_done       # i > n-1 -> done

    # compute row offsets
    leaq -1(%rbp), %rcx    # i-1
    imulq %rbx, %rcx       # (i-1)*row_stride
    leaq (%r12,%rcx), %r8  # src_row0

    movq %rbp, %rcx
    imulq %rbx, %rcx       # i*row_stride
    leaq (%r12,%rcx), %r9  # src_row1

    leaq 1(%rbp), %rcx
    imulq %rbx, %rcx       # (i+1)*row_stride
    leaq (%r12,%rcx), %r10 # src_row2

    movq %rbp, %rcx
    imulq %rbx, %rcx       # i*row_stride
    leaq (%r13,%rcx), %r11 # dst_row

    # inner column loop - vectorized (AVX2, 4 doubles at a time)
    movq $1, %rdi          # j = 1
    leaq -4(%r15), %rax    # n-4

vector_loop:
    cmpq %rax, %rdi
    jg vector_tail

    # load 5 vectors for columns j..j+3
    leaq 0(,%rdi,8), %rcx
    leaq -8(%r9,%rcx), %rsi    # row1 + (j-1)*8
    vmovupd (%rsi), %ymm0      # left  (j-1 .. j+2)
    vmovupd (%r9,%rcx), %ymm1  # current (j .. j+3)
    leaq 8(%r9,%rcx), %rsi
    vmovupd (%rsi), %ymm2      # right (j+1 .. j+4)
    vmovupd (%r8,%rcx), %ymm3  # up (i-1, j..j+3)
    vmovupd (%r10,%rcx), %ymm4 # down (i+1, j..j+3)

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0

    vbroadcastsd .Lc20(%rip), %ymm5
    vmulpd %ymm5, %ymm0, %ymm0

    vmovupd %ymm0, (%r11,%rcx)   # dst[j..j+3]

    addq $4, %rdi
    jmp vector_loop

vector_tail:
    # scalar for remaining columns
    cmpq %r15, %rdi
    jge col_done

scalar_loop:
    leaq 0(,%rdi,8), %rcx
    movsd (%r9,%rcx), %xmm0      # src[i][j]
    leaq -8(%r9,%rcx), %rsi
    addsd (%rsi), %xmm0          # + src[i][j-1]
    leaq 8(%r9,%rcx), %rsi
    addsd (%rsi), %xmm0          # + src[i][j+1]
    addsd (%r8,%rcx), %xmm0      # + src[i-1][j]
    addsd (%r10,%rcx), %xmm0     # + src[i+1][j]
    movsd .Lc20(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r11,%rcx)     # dst[i][j]

    incq %rdi
    cmpq %r15, %rdi
    jl scalar_loop

col_done:
    incq %rbp
    jmp row_loop

row_loop_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.Lc20:
    .double 0.2
