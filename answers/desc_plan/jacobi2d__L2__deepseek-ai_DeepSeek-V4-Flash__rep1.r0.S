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
    movq %rsi, %rsi        # n (kept in rsi)
    movq %rdx, %r12        # A
    movq %rcx, %r13        # B

    # Precompute row stride in bytes: n * 8
    leaq (,%rsi,8), %rax   # rax = n*8
    movq %rax, %r15        # r15 = row_stride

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
    # swap back for next iteration? Actually after second half, source is B, dest A.
    # So we must swap back before next step.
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
# half_step: uses r12=src, r13=dst, rsi=n, r15=row_stride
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
    movq %rsi, %rax
    subq $1, %rax          # n-1  (last interior row index inclusive)
    movq %rax, %r14

row_loop:
    cmpq %r14, %rbp
    jg row_loop_done       # i > n-1 -> done

    # compute row offsets
    leaq -1(%rbp), %rcx    # i-1
    imulq %r15, %rcx       # (i-1)*row_stride
    leaq (%r12,%rcx), %r8  # src_row0 = A + (i-1)*stride

    leaq (%rbp), %rcx
    imulq %r15, %rcx       # i*stride
    leaq (%r12,%rcx), %r9  # src_row1 = A + i*stride

    leaq 1(%rbp), %rcx
    imulq %r15, %rcx       # (i+1)*stride
    leaq (%r12,%rcx), %r10 # src_row2 = A + (i+1)*stride

    leaq (%r13,%r15,%rbp), %r11  # dst_row = B + i*stride  (since r15*1? Actually need i*stride)
    # fix: dst_row = B + i*stride
    movq %rbp, %rcx
    imulq %r15, %rcx
    leaq (%r13,%rcx), %r11

    # inner column loop - vectorized (AVX2, 4 doubles at a time)
    movq $1, %rbx          # j = 1
    movq %rsi, %rax
    subq $1, %rax          # n-1 (last interior col)
    movq %rax, %rdi        # rdi = n-1

    # scalar path if n-2 < 4? We'll handle with generic loop:
    # Process j from 1 while j+3 <= n-2  => j <= n-5
    leaq -4(%rsi), %rax    # n-4
    cmpq %rax, %rbx
    jg vector_tail

vector_loop:
    # load 5 vectors: left, current, right from row1; up from row0; down from row2
    # j is in rbx, offset = j*8
    leaq 0(,%rbx,8), %rcx
    leaq -8(%r9,%rcx), %rax    # row1 + (j-1)*8
    vmovupd (%rax), %ymm0      # left  (j-1 .. j+2)
    vmovupd (%r9,%rcx), %ymm1  # current (j .. j+3)
    leaq 8(%r9,%rcx), %rax
    vmovupd (%rax), %ymm2      # right (j+1 .. j+4)
    vmovupd (%r8,%rcx), %ymm3  # up (i-1, j..j+3)
    vmovupd (%r10,%rcx), %ymm4 # down (i+1, j..j+3)

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0

    vbroadcastsd .Lc20(%rip), %ymm5
    vmulpd %ymm5, %ymm0, %ymm0

    vmovupd %ymm0, (%r11,%rcx)   # dst[j..j+3]

    addq $4, %rbx
    # check if j+3 <= n-2 => j <= n-5
    leaq -4(%rsi), %rax
    cmpq %rax, %rbx
    jle vector_loop

vector_tail:
    # scalar for remaining columns: j = rbx .. n-2
    cmpq %rsi, %rbx
    jge col_done            # j >= n

scalar_loop:
    # compute j-1,j+1 pointers
    leaq 0(,%rbx,8), %rcx
    movsd (%r9,%rcx), %xmm0      # A[i][j]
    leaq -8(%r9,%rcx), %rax
    addsd (%rax), %xmm0          # + A[i][j-1]
    leaq 8(%r9,%rcx), %rax
    addsd (%rax), %xmm0          # + A[i][j+1]
    addsd (%r8,%rcx), %xmm0      # + A[i-1][j]
    addsd (%r10,%rcx), %xmm0     # + A[i+1][j]
    movsd .Lc20(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r11,%rcx)     # dst[i][j]

    incq %rbx
    cmpq %rsi, %rbx
    jl scalar_loop
    cmpq %rdi, %rbx              # rdi = n-1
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
